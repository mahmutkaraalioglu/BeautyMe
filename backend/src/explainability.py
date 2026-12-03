"""SHAP explainability, Spearman rank stability, and Tanimoto Applicability Domain."""

from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import joblib
import numpy as np
import pandas as pd
import shap
from rdkit import Chem, DataStructs
from rdkit.Chem import rdFingerprintGenerator
from rdkit.DataStructs import ExplicitBitVect
from scipy.stats import spearmanr
from sklearn.metrics import balanced_accuracy_score, roc_auc_score

BACKEND_DIR = Path(__file__).resolve().parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from src.splitting import SEEDS, TARGET_COLS

PROCESSED_DIR = BACKEND_DIR / "data" / "processed"
TARGETS_PATH = PROCESSED_DIR / "tox21_clean_targets.csv"
FEATURES_PATH = PROCESSED_DIR / "tox21_features.parquet"
SPLITS_PATH = PROCESSED_DIR / "scaffold_splits.json"
MODELS_DIR = BACKEND_DIR / "models"

DESCRIPTOR_LABELS: Dict[str, str] = {
    "MolWt": "Molecular Weight (g/mol)",
    "MolLogP": "Lipophilicity (LogP)",
    "TPSA": "Topological Polar Surface Area",
    "NumHDonors": "Hydrogen Bond Donors",
    "NumHAcceptors": "Hydrogen Bond Acceptors",
    "NumRotatableBonds": "Rotatable Bonds",
}


def numpy_fp_to_bitvect(fp_arr: np.ndarray) -> ExplicitBitVect:
    """Convert a 1D binary numpy array into an RDKit ExplicitBitVect."""
    bv = ExplicitBitVect(len(fp_arr))
    on_bits = np.flatnonzero(fp_arr).tolist()
    if on_bits:
        bv.SetBitsFromList(on_bits)
    return bv


def smiles_to_bitvect(smiles: str, radius: int = 2, n_bits: int = 2048) -> Optional[ExplicitBitVect]:
    """Compute Morgan fingerprint ExplicitBitVect from SMILES."""
    mol = Chem.MolFromSmiles(smiles)
    if mol is None:
        return None
    gen = rdFingerprintGenerator.GetMorganGenerator(radius=radius, fpSize=n_bits)
    return gen.GetFingerprint(mol)


def describe_morgan_bit(smiles: Optional[str], bit_idx: int, value: float) -> str:
    """Return a human-readable substructure description for a Morgan fingerprint bit."""
    if value < 0.5 or not smiles:
        return f"Substructure Bit #{bit_idx} ({'Present' if value >= 0.5 else 'Absent'})"

    mol = Chem.MolFromSmiles(smiles)
    if mol is None:
        return f"Substructure Bit #{bit_idx} (Present)"

    ao = rdFingerprintGenerator.AdditionalOutput()
    ao.AllocateBitInfoMap()
    gen = rdFingerprintGenerator.GetMorganGenerator(radius=2, fpSize=2048)
    _ = gen.GetFingerprint(mol, additionalOutput=ao)
    bit_info = ao.GetBitInfoMap()

    if bit_idx not in bit_info or not bit_info[bit_idx]:
        return f"Substructure Bit #{bit_idx} (Present)"

    atom_idx, radius = bit_info[bit_idx][0]
    if radius == 0:
        atom = mol.GetAtomWithIdx(atom_idx)
        arom = "aromatic " if atom.GetIsAromatic() else ""
        return f"Atom Motif: {arom}{atom.GetSymbol()} (fp_{bit_idx})"

    env = Chem.FindAtomEnvironmentOfRadiusN(mol, radius, atom_idx)
    if not env:
        atom = mol.GetAtomWithIdx(atom_idx)
        return f"Atom Motif: {atom.GetSymbol()} (fp_{bit_idx})"

    submol = Chem.PathToSubmol(mol, env)
    frag_smiles = Chem.MolToSmiles(submol)
    return f"Substructure: {frag_smiles} (r={radius}, fp_{bit_idx})"


def get_feature_label(feature_name: str, value: float = 0.0, smiles: Optional[str] = None) -> str:
    """Map technical feature name to an interpretable label for UI/API."""
    if feature_name in DESCRIPTOR_LABELS:
        return DESCRIPTOR_LABELS[feature_name]
    if feature_name.startswith("fp_"):
        bit_idx = int(feature_name.split("_")[1])
        return describe_morgan_bit(smiles, bit_idx, value)
    return feature_name


def _create_explainer(model_name: str, model: Any, background_X: np.ndarray):
    """Build a probability-space SHAP explainer for the given model."""
    if model_name in ("XGBoost", "RandomForest"):
        return shap.TreeExplainer(
            model,
            data=background_X,
            feature_perturbation="interventional",
            model_output="probability",
        )
    # LogisticRegression or generic sklearn classifier in probability space
    return shap.Explainer(lambda x: model.predict_proba(x)[:, 1], background_X)


def _extract_positive_class_shap(
    shap_values: Any, expected_value: Any
) -> Tuple[np.ndarray, float]:
    """Normalize SHAP output across binary XGBoost, RF, and generic explainers."""
    if isinstance(shap_values, shap.Explanation):
        vals = np.asarray(shap_values.values)
        base = np.asarray(shap_values.base_values)
    else:
        vals = np.asarray(shap_values)
        base = np.asarray(expected_value)

    # RandomForest binary classifiers may return (n_samples, n_features, 2) or list of 2 arrays
    if isinstance(shap_values, list) and len(shap_values) == 2:
        vals = np.asarray(shap_values[1])
        base_val = float(np.asarray(expected_value)[1])
    elif vals.ndim == 3 and vals.shape[-1] == 2:
        vals = vals[:, :, 1]
        base_val = float(base.flat[1]) if base.size >= 2 else float(base.flat[0])
    else:
        base_val = float(base.flat[0]) if base.size >= 1 else 0.0

    return vals, base_val


def explain_local_prediction(
    bundle: Dict[str, Any],
    X_row_raw: pd.DataFrame,
    smiles: Optional[str] = None,
    top_k: int = 5,
    explainer: Optional[Any] = None,
) -> Dict[str, Any]:
    """Compute local probability-space SHAP attributions for a single molecule."""
    prep = bundle["preprocessor"]
    model = bundle["model"]
    model_name = bundle["model_name"]
    feature_names: List[str] = bundle["feature_names"]

    X_proc = prep.transform(X_row_raw)
    if explainer is None:
        explainer = _create_explainer(model_name, model, bundle["background_X"])

    if isinstance(explainer, shap.TreeExplainer):
        raw_shap = explainer.shap_values(X_proc, check_additivity=False)
        vals, base_val = _extract_positive_class_shap(raw_shap, explainer.expected_value)
    else:
        exp = explainer(X_proc)
        vals, base_val = _extract_positive_class_shap(exp, exp.base_values)

    row_shap = vals[0]
    top_indices = np.argsort(np.abs(row_shap))[::-1][:top_k]

    contributions = []
    for idx in top_indices:
        feat_name = feature_names[idx]
        raw_val = float(X_row_raw.iloc[0][feat_name])
        contributions.append(
            {
                "feature": feat_name,
                "feature_label": get_feature_label(feat_name, raw_val, smiles=smiles),
                "value": round(raw_val, 4),
                "shap_value": round(float(row_shap[idx]), 4),
            }
        )

    return {
        "base_value": round(base_val, 4),
        "shap_contributions": contributions,
    }


class ApplicabilityDomainChecker:
    """Evaluates structural similarity (Tanimoto) and prediction confidence."""

    def __init__(
        self,
        train_fps_path: Path = MODELS_DIR / "train_fingerprints.npz",
        low_threshold: float = 0.30,
        high_threshold: float = 0.50,
    ):
        data = np.load(train_fps_path, allow_pickle=False)
        fps_arr = data["fingerprints"]
        self.train_bitvects: List[ExplicitBitVect] = [
            numpy_fp_to_bitvect(row) for row in fps_arr
        ]
        self.low_threshold = low_threshold
        self.high_threshold = high_threshold

    def assess_smiles(self, smiles: str) -> Dict[str, Any]:
        """Compute max Tanimoto similarity against Tox21 training set."""
        query_bv = smiles_to_bitvect(smiles)
        if query_bv is None:
            return {
                "in_domain": False,
                "max_tanimoto_similarity": 0.0,
                "confidence_level": "Low",
                "warning_message": "Invalid molecular structure for Applicability Domain evaluation.",
            }

        sims = DataStructs.BulkTanimotoSimilarity(query_bv, self.train_bitvects)
        max_sim = float(max(sims)) if sims else 0.0

        if max_sim >= self.high_threshold:
            confidence = "High"
            in_domain = True
            warning = None
        elif max_sim >= self.low_threshold:
            confidence = "Moderate"
            in_domain = True
            warning = (
                f"Moderate structural similarity to Tox21 training set (Tanimoto={max_sim:.2f}). "
                "Interpret prediction with caution."
            )
        else:
            confidence = "Low"
            in_domain = False
            warning = (
                f"Out of Applicability Domain (max Tanimoto={max_sim:.2f} < {self.low_threshold:.2f}). "
                "Structure differs substantially from Tox21 training compounds."
            )

        return {
            "in_domain": in_domain,
            "max_tanimoto_similarity": round(max_sim, 4),
            "confidence_level": confidence,
            "warning_message": warning,
        }


def run_global_shap_and_ad_analysis(
    sample_size: int = 200,
) -> Tuple[Dict[str, Any], Dict[str, Any]]:
    """Compute Top-10 global SHAP rankings, split stability (Spearman), and AD calibration."""
    targets_df = pd.read_csv(TARGETS_PATH)
    X_full = pd.read_parquet(FEATURES_PATH)
    with open(SPLITS_PATH, "r", encoding="utf-8") as f:
        splits = json.load(f)

    ad_checker = ApplicabilityDomainChecker()
    global_top10: Dict[str, List[Dict[str, Any]]] = {}
    stability_report: Dict[str, Any] = {}
    ad_curves: Dict[str, List[Dict[str, Any]]] = {}

    ref_split = splits[str(SEEDS[0])]
    val_indices_all = np.array(ref_split["val"], dtype=np.int64)
    val_smiles_all = targets_df.iloc[val_indices_all]["clean_smiles"].tolist()
    val_max_sims = np.array(
        [ad_checker.assess_smiles(smi)["max_tanimoto_similarity"] for smi in val_smiles_all]
    )

    for target in TARGET_COLS:
        bundle_path = MODELS_DIR / f"{target}.joblib"
        if not bundle_path.exists():
            continue

        bundle = joblib.load(bundle_path)
        prep = bundle["preprocessor"]
        model = bundle["model"]
        model_name = bundle["model_name"]
        feature_names: List[str] = bundle["feature_names"]

        valid_mask = targets_df[target].notna().to_numpy()
        te_idx = np.array([i for i in ref_split["test"] if valid_mask[i]])
        va_idx_mask = np.array([i for i, idx in enumerate(val_indices_all) if valid_mask[idx]])
        va_idx = val_indices_all[va_idx_mask]

        # 1. Global SHAP Top-10 on test set
        X_te_proc = prep.transform(X_full.iloc[te_idx[:sample_size]])
        explainer = _create_explainer(model_name, model, bundle["background_X"])
        if isinstance(explainer, shap.TreeExplainer):
            raw_shap = explainer.shap_values(X_te_proc, check_additivity=False)
            vals, _ = _extract_positive_class_shap(raw_shap, explainer.expected_value)
        else:
            exp = explainer(X_te_proc)
            vals, _ = _extract_positive_class_shap(exp, exp.base_values)

        mean_abs_shap = np.mean(np.abs(vals), axis=0)
        top10_idx = np.argsort(mean_abs_shap)[::-1][:10]
        global_top10[target] = [
            {
                "feature": feature_names[i],
                "label": get_feature_label(feature_names[i], value=1.0),
                "mean_abs_shap": round(float(mean_abs_shap[i]), 5),
            }
            for i in top10_idx
        ]

        # 2. Rank stability across 2 test halves (and across seeds if needed)
        half = len(vals) // 2
        if half >= 10:
            imp_a = np.mean(np.abs(vals[:half]), axis=0)
            imp_b = np.mean(np.abs(vals[half:]), axis=0)
            rho, pval = spearmanr(imp_a, imp_b)
            stability_report[target] = {
                "model_name": model_name,
                "spearman_rho_split_halves": round(float(rho), 4),
                "p_value": float(pval),
                "meets_0_70_target": bool(rho >= 0.70),
            }

        # 3. AD coverage-accuracy curve on validation set
        X_va_proc = prep.transform(X_full.iloc[va_idx])
        y_va = targets_df.iloc[va_idx][target].to_numpy(dtype=int)
        va_prob = model.predict_proba(X_va_proc)[:, 1]
        va_sims = val_max_sims[va_idx_mask]

        curve = []
        for t_sim in [0.0, 0.20, 0.25, 0.30, 0.35, 0.40, 0.50]:
            mask = va_sims >= t_sim
            coverage = float(mask.mean())
            if mask.sum() >= 20 and len(np.unique(y_va[mask])) == 2:
                roc = float(roc_auc_score(y_va[mask], va_prob[mask]))
                bal_acc = float(
                    balanced_accuracy_score(
                        y_va[mask], (va_prob[mask] >= bundle["threshold"]).astype(int)
                    )
                )
            else:
                roc, bal_acc = None, None
            curve.append(
                {
                    "tanimoto_threshold": t_sim,
                    "coverage": round(coverage, 4),
                    "n_samples": int(mask.sum()),
                    "roc_auc": round(roc, 4) if roc is not None else None,
                    "balanced_accuracy": round(bal_acc, 4) if bal_acc is not None else None,
                }
            )
        ad_curves[target] = curve

    with open(MODELS_DIR / "global_shap_top10.json", "w", encoding="utf-8") as f:
        json.dump(global_top10, f, indent=2)
    with open(MODELS_DIR / "shap_stability_report.json", "w", encoding="utf-8") as f:
        json.dump(stability_report, f, indent=2)
    with open(MODELS_DIR / "ad_calibration.json", "w", encoding="utf-8") as f:
        json.dump(ad_curves, f, indent=2)

    print("Global SHAP Top-10, stability report, and AD calibration saved to models/.")
    return stability_report, ad_curves


if __name__ == "__main__":
    stability, _ = run_global_shap_and_ad_analysis()
    for t, info in stability.items():
        print(
            f"[{t:15s}] {info['model_name']:18s} | "
            f"Spearman rho={info['spearman_rho_split_halves']:.4f} "
            f"(>=0.70: {info['meets_0_70_target']})"
        )
