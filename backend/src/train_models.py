"""Train, benchmark, and export 12-endpoint Tox21 models with imbalance strategies."""

from __future__ import annotations

import argparse
import json
import sys
import time
from pathlib import Path
from typing import Any, Dict, List, Tuple

import joblib
import numpy as np
import pandas as pd
from imblearn.combine import SMOTEENN
from imblearn.over_sampling import SMOTE
from imblearn.under_sampling import EditedNearestNeighbours, RandomUnderSampler
from scipy.stats import wilcoxon
from sklearn.ensemble import RandomForestClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    average_precision_score,
    balanced_accuracy_score,
    f1_score,
    matthews_corrcoef,
    roc_auc_score,
)
from sklearn.neighbors import NearestNeighbors
from sklearn.preprocessing import StandardScaler
from xgboost import XGBClassifier

BACKEND_DIR = Path(__file__).resolve().parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from src.preprocessing import FeaturePreprocessor
from src.splitting import SEEDS, TARGET_COLS

PROCESSED_DIR = BACKEND_DIR / "data" / "processed"
TARGETS_PATH = PROCESSED_DIR / "tox21_clean_targets.csv"
FEATURES_PATH = PROCESSED_DIR / "tox21_features.parquet"
SPLITS_PATH = PROCESSED_DIR / "scaffold_splits.json"
MODELS_DIR = BACKEND_DIR / "models"

MODEL_NAMES: List[str] = ["LogisticRegression", "RandomForest", "XGBoost"]
IMBALANCE_STRATEGIES: List[str] = ["class_weight", "rus", "smote", "smoteenn"]


def build_classifier(
    model_name: str, strategy: str, y_train: np.ndarray, seed: int
) -> Any:
    """Instantiate classifier configured for the requested imbalance strategy."""
    use_class_weight = strategy == "class_weight"
    n_pos = max(int((y_train == 1).sum()), 1)
    n_neg = max(int((y_train == 0).sum()), 1)

    if model_name == "LogisticRegression":
        return LogisticRegression(
            C=1.0,
            max_iter=1000,
            class_weight="balanced" if use_class_weight else None,
            random_state=seed,
        )
    if model_name == "RandomForest":
        return RandomForestClassifier(
            n_estimators=250,
            min_samples_leaf=2,
            class_weight="balanced_subsample" if use_class_weight else None,
            n_jobs=-1,
            random_state=seed,
        )
    if model_name == "XGBoost":
        return XGBClassifier(
            n_estimators=250,
            max_depth=5,
            learning_rate=0.05,
            subsample=0.8,
            colsample_bytree=0.8,
            scale_pos_weight=(n_neg / n_pos) if use_class_weight else 1.0,
            eval_metric="logloss",
            tree_method="hist",
            n_jobs=-1,
            random_state=seed,
        )
    raise ValueError(f"Unknown model_name: {model_name}")


def resample_training_data(
    X_train: np.ndarray, y_train: np.ndarray, strategy: str, seed: int
) -> Tuple[np.ndarray, np.ndarray]:
    """Apply resampling strictly inside the training fold."""
    if strategy == "class_weight":
        return X_train, y_train
    if strategy == "rus":
        sampler = RandomUnderSampler(random_state=seed)
        return sampler.fit_resample(X_train, y_train)
    if strategy == "smote":
        k_neighbors = min(5, max(int((y_train == 1).sum()) - 1, 1))
        nn = NearestNeighbors(n_neighbors=k_neighbors + 1, n_jobs=-1)
        sampler = SMOTE(k_neighbors=nn, random_state=seed)
        return sampler.fit_resample(X_train, y_train)
    if strategy == "smoteenn":
        k_neighbors = min(5, max(int((y_train == 1).sum()) - 1, 1))
        nn = NearestNeighbors(n_neighbors=k_neighbors + 1, n_jobs=-1)
        smote = SMOTE(k_neighbors=nn, random_state=seed)
        enn = EditedNearestNeighbours(n_jobs=-1)
        sampler = SMOTEENN(smote=smote, enn=enn, random_state=seed)
        X_res, y_res = sampler.fit_resample(X_train, y_train)
        if len(np.unique(y_res)) < 2:
            return X_train, y_train
        return X_res, y_res
    raise ValueError(f"Unknown strategy: {strategy}")


def find_optimal_threshold(y_true: np.ndarray, y_prob: np.ndarray) -> float:
    """Tune classification threshold on validation set to maximize F1-score."""
    best_thresh = 0.5
    best_f1 = -1.0
    for thresh in np.linspace(0.10, 0.90, 33):
        preds = (y_prob >= thresh).astype(int)
        score = f1_score(y_true, preds, zero_division=0)
        if score > best_f1:
            best_f1 = score
            best_thresh = float(thresh)
    return best_thresh


def compute_metrics(
    y_true: np.ndarray, y_prob: np.ndarray, threshold: float
) -> Dict[str, float]:
    """Compute PR-AUC, ROC-AUC, Balanced Accuracy, and MCC."""
    y_pred = (y_prob >= threshold).astype(int)
    return {
        "pr_auc": float(average_precision_score(y_true, y_prob)),
        "roc_auc": float(roc_auc_score(y_true, y_prob)),
        "balanced_accuracy": float(balanced_accuracy_score(y_true, y_pred)),
        "mcc": float(matthews_corrcoef(y_true, y_pred)),
    }


def run_wilcoxon_comparisons(results_df: pd.DataFrame) -> Dict[str, Any]:
    """Run paired Wilcoxon signed-rank tests across model families."""
    # For each (target, seed, model), take the best strategy's Test PR-AUC & ROC-AUC
    # selected via Validation PR-AUC.
    idx_best = results_df.groupby(["target", "seed", "model"])["val_pr_auc"].idxmax()
    best_per_model = results_df.loc[idx_best]

    # Average across seeds per (target, model) -> 12 paired endpoints
    target_means = (
        best_per_model.groupby(["target", "model"])[["test_pr_auc", "test_roc_auc"]]
        .mean()
        .reset_index()
    )

    pairs = [
        ("XGBoost", "RandomForest"),
        ("XGBoost", "LogisticRegression"),
        ("RandomForest", "LogisticRegression"),
    ]
    comparisons: Dict[str, Any] = {}
    for m1, m2 in pairs:
        p1 = target_means[target_means["model"] == m1].set_index("target")
        p2 = target_means[target_means["model"] == m2].set_index("target")
        common = p1.index.intersection(p2.index)

        pair_key = f"{m1}_vs_{m2}"
        comparisons[pair_key] = {}
        for metric in ["test_pr_auc", "test_roc_auc"]:
            diff = (p1.loc[common, metric] - p2.loc[common, metric]).to_numpy()
            if np.allclose(diff, 0.0):
                stat, pval = 0.0, 1.0
            else:
                stat, pval = wilcoxon(p1.loc[common, metric], p2.loc[common, metric])
            comparisons[pair_key][metric] = {
                "mean_diff": float(np.mean(diff)),
                "statistic": float(stat),
                "p_value": float(pval),
                "significant_at_0_05": bool(pval < 0.05),
            }
    return comparisons


def train_and_benchmark(
    targets: List[str] = TARGET_COLS,
    seeds: List[int] = SEEDS,
    strategies: List[str] = IMBALANCE_STRATEGIES,
    models: List[str] = MODEL_NAMES,
) -> None:
    """Execute full multi-seed benchmark and export winning models per endpoint."""
    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    targets_df = pd.read_csv(TARGETS_PATH)
    X_full = pd.read_parquet(FEATURES_PATH)
    with open(SPLITS_PATH, "r", encoding="utf-8") as f:
        splits = json.load(f)

    records: List[Dict[str, Any]] = []
    t_start = time.time()

    for target in targets:
        target_t0 = time.time()
        valid_mask = targets_df[target].notna().to_numpy()

        for seed in seeds:
            split_info = splits[str(seed)]
            tr_idx = np.array([i for i in split_info["train"] if valid_mask[i]])
            va_idx = np.array([i for i in split_info["val"] if valid_mask[i]])
            te_idx = np.array([i for i in split_info["test"] if valid_mask[i]])

            X_tr_raw, y_tr = X_full.iloc[tr_idx], targets_df.iloc[tr_idx][target].to_numpy(dtype=int)
            X_va_raw, y_va = X_full.iloc[va_idx], targets_df.iloc[va_idx][target].to_numpy(dtype=int)
            X_te_raw, y_te = X_full.iloc[te_idx], targets_df.iloc[te_idx][target].to_numpy(dtype=int)

            # Fit preprocessor once on training fold; derive StandardScaler for LogReg
            prep_unscaled = FeaturePreprocessor(corr_threshold=0.95, scale=False).fit(X_tr_raw)
            X_tr_unscaled = prep_unscaled.transform(X_tr_raw)
            X_va_unscaled = prep_unscaled.transform(X_va_raw)
            X_te_unscaled = prep_unscaled.transform(X_te_raw)

            scaler = StandardScaler().fit(X_tr_unscaled)
            X_tr_scaled = scaler.transform(X_tr_unscaled).astype(np.float32)
            X_va_scaled = scaler.transform(X_va_unscaled).astype(np.float32)
            X_te_scaled = scaler.transform(X_te_unscaled).astype(np.float32)

            for strategy in strategies:
                X_res_unscaled, y_res_unscaled = resample_training_data(
                    X_tr_unscaled, y_tr, strategy, seed
                )
                if strategy in ("class_weight", "rus"):
                    X_res_scaled = scaler.transform(X_res_unscaled).astype(np.float32)
                    y_res_scaled = y_res_unscaled
                else:
                    X_res_scaled, y_res_scaled = resample_training_data(
                        X_tr_scaled, y_tr, strategy, seed
                    )

                for model_name in models:
                    if model_name == "LogisticRegression":
                        X_fit, y_fit = X_res_scaled, y_res_scaled
                        X_va, X_te = X_va_scaled, X_te_scaled
                    else:
                        X_fit, y_fit = X_res_unscaled, y_res_unscaled
                        X_va, X_te = X_va_unscaled, X_te_unscaled

                    clf = build_classifier(model_name, strategy, y_fit, seed)
                    clf.fit(X_fit, y_fit)

                    va_prob = clf.predict_proba(X_va)[:, 1]
                    te_prob = clf.predict_proba(X_te)[:, 1]

                    opt_thresh = find_optimal_threshold(y_va, va_prob)
                    va_metrics = compute_metrics(y_va, va_prob, opt_thresh)
                    te_metrics = compute_metrics(y_te, te_prob, opt_thresh)

                    records.append(
                        {
                            "target": target,
                            "seed": seed,
                            "model": model_name,
                            "strategy": strategy,
                            "n_features": X_fit.shape[1],
                            "threshold": opt_thresh,
                            "val_pr_auc": va_metrics["pr_auc"],
                            "val_roc_auc": va_metrics["roc_auc"],
                            "test_pr_auc": te_metrics["pr_auc"],
                            "test_roc_auc": te_metrics["roc_auc"],
                            "test_balanced_accuracy": te_metrics["balanced_accuracy"],
                            "test_mcc": te_metrics["mcc"],
                        }
                    )

        elapsed = time.time() - target_t0
        pd.DataFrame(records).to_csv(MODELS_DIR / "benchmark_results.csv", index=False)
        sub = pd.DataFrame([r for r in records if r["target"] == target])
        summary_best = (
            sub.groupby(["model", "strategy"])[["val_pr_auc", "test_pr_auc", "test_roc_auc"]]
            .mean()
            .sort_values("val_pr_auc", ascending=False)
            .iloc[0]
        )
        print(
            f"[{target:15s}] done in {elapsed:5.1f}s | "
            f"Best: {summary_best.name[0]} ({summary_best.name[1]}) | "
            f"Test PR-AUC={summary_best['test_pr_auc']:.4f}, ROC-AUC={summary_best['test_roc_auc']:.4f}",
            flush=True,
        )

    results_df = pd.DataFrame(records)
    results_df.to_csv(MODELS_DIR / "benchmark_results.csv", index=False)

    # Aggregate mean ± std summary
    agg_df = (
        results_df.groupby(["target", "model", "strategy"])
        .agg(
            val_pr_auc_mean=("val_pr_auc", "mean"),
            test_pr_auc_mean=("test_pr_auc", "mean"),
            test_pr_auc_std=("test_pr_auc", "std"),
            test_roc_auc_mean=("test_roc_auc", "mean"),
            test_roc_auc_std=("test_roc_auc", "std"),
            test_bal_acc_mean=("test_balanced_accuracy", "mean"),
            test_mcc_mean=("test_mcc", "mean"),
        )
        .reset_index()
    )
    agg_df.to_csv(MODELS_DIR / "benchmark_summary.csv", index=False)

    # Wilcoxon statistical significance tests
    wilcoxon_results = run_wilcoxon_comparisons(results_df)
    with open(MODELS_DIR / "wilcoxon_tests.json", "w", encoding="utf-8") as f:
        json.dump(wilcoxon_results, f, indent=2)

    # Export final winning model bundle per endpoint using reference split (first seed)
    ref_seed = seeds[0]
    ref_split = splits[str(ref_seed)]
    export_metadata: Dict[str, Any] = {"reference_seed": ref_seed, "endpoints": {}}

    # Save reference training-set SMILES & Morgan fingerprints for Applicability Domain
    ref_train_idx = np.array(ref_split["train"], dtype=np.int64)
    fp_cols = [f"fp_{i}" for i in range(2048)]
    ref_train_fps = X_full.iloc[ref_train_idx][fp_cols].to_numpy(dtype=np.uint8)
    np.savez_compressed(
        MODELS_DIR / "train_fingerprints.npz",
        fingerprints=ref_train_fps,
        smiles=targets_df.iloc[ref_train_idx]["clean_smiles"].to_numpy(),
    )

    for target in targets:
        target_agg = agg_df[agg_df["target"] == target].sort_values(
            "val_pr_auc_mean", ascending=False
        )
        best_row = target_agg.iloc[0]
        best_model_name = str(best_row["model"])
        best_strategy = str(best_row["strategy"])

        valid_mask = targets_df[target].notna().to_numpy()
        tr_idx = np.array([i for i in ref_split["train"] if valid_mask[i]])
        va_idx = np.array([i for i in ref_split["val"] if valid_mask[i]])

        X_tr_raw = X_full.iloc[tr_idx]
        y_tr = targets_df.iloc[tr_idx][target].to_numpy(dtype=int)
        X_va_raw = X_full.iloc[va_idx]
        y_va = targets_df.iloc[va_idx][target].to_numpy(dtype=int)

        prep = FeaturePreprocessor(
            corr_threshold=0.95, scale=(best_model_name == "LogisticRegression")
        ).fit(X_tr_raw)
        X_tr_proc = prep.transform(X_tr_raw)
        X_va_proc = prep.transform(X_va_raw)

        X_res, y_res = resample_training_data(X_tr_proc, y_tr, best_strategy, ref_seed)
        clf = build_classifier(best_model_name, best_strategy, y_res, ref_seed)
        clf.fit(X_res, y_res)

        va_prob = clf.predict_proba(X_va_proc)[:, 1]
        opt_thresh = find_optimal_threshold(y_va, va_prob)

        # Store a compact 100-sample background matrix for probability-space SHAP
        rng = np.random.default_rng(ref_seed)
        bg_size = min(100, len(X_tr_proc))
        bg_idx = rng.choice(len(X_tr_proc), size=bg_size, replace=False)
        background_X = X_tr_proc[bg_idx]

        bundle = {
            "target": target,
            "model_name": best_model_name,
            "strategy": best_strategy,
            "preprocessor": prep,
            "model": clf,
            "feature_names": prep.selected_columns_,
            "threshold": opt_thresh,
            "background_X": background_X,
            "positive_rate": float(y_tr.mean()),
            "cv_metrics": {
                "test_pr_auc_mean": float(best_row["test_pr_auc_mean"]),
                "test_pr_auc_std": float(best_row["test_pr_auc_std"]),
                "test_roc_auc_mean": float(best_row["test_roc_auc_mean"]),
                "test_roc_auc_std": float(best_row["test_roc_auc_std"]),
                "test_bal_acc_mean": float(best_row["test_bal_acc_mean"]),
                "test_mcc_mean": float(best_row["test_mcc_mean"]),
            },
        }
        joblib.dump(bundle, MODELS_DIR / f"{target}.joblib", compress=3)
        export_metadata["endpoints"][target] = {
            "model_name": best_model_name,
            "strategy": best_strategy,
            "n_features": len(prep.selected_columns_),
            "threshold": opt_thresh,
            **bundle["cv_metrics"],
        }

    with open(MODELS_DIR / "training_metadata.json", "w", encoding="utf-8") as f:
        json.dump(export_metadata, f, indent=2)

    print(f"\nALL DONE in {time.time() - t_start:.1f}s! Models saved in {MODELS_DIR}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Train and benchmark Tox21 models.")
    parser.add_argument("--targets", nargs="+", default=TARGET_COLS)
    parser.add_argument("--seeds", nargs="+", type=int, default=SEEDS)
    parser.add_argument("--strategies", nargs="+", default=IMBALANCE_STRATEGIES)
    parser.add_argument("--models", nargs="+", default=MODEL_NAMES)
    args = parser.parse_args()
    train_and_benchmark(
        targets=args.targets,
        seeds=args.seeds,
        strategies=args.strategies,
        models=args.models,
    )
