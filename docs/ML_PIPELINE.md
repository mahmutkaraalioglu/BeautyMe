# Machine Learning and Cheminformatics Pipeline Design

This document details the end-to-end data science workflow, spanning raw `tox21.csv` ingestion, chemical standardization, feature engineering, scaffold-based validation, modeling, measured benchmark metrics, SHAP explainability stability, applicability domain calibration, and the downstream personalization layer.

---

## 1. Datasets and Biological Endpoints

### 1.1. Tox21 Training Benchmark
The system utilizes the **Tox21** benchmark dataset (`7,831` chemical compounds) from MoleculeNet across **12 binary classification endpoints**:

* **Nuclear Receptor Pathways (7 Endpoints):** `NR-AR`, `NR-AR-LBD`, `NR-AhR`, `NR-Aromatase`, `NR-ER`, `NR-ER-LBD`, `NR-PPAR-gamma`
* **Stress Response Pathways (5 Endpoints):** `SR-ARE`, `SR-ATAD5`, `SR-HSE`, `SR-MMP`, `SR-p53`

Because not every compound was assayed across all 12 targets, the label matrix contains missing values (`NaN`) with positive class ratios ranging from `2.88%` to `16.15%`. Accordingly, **12 independent binary classifiers (Binary Relevance)** are trained by filtering `NaN` rows per endpoint.

### 1.2. Cosmetic Ingredient & Product Knowledge Base
* **EU CosIng + PubChem Mapping (`24,074` INCI entries):** Mapped offline via `backend/src/map_cosing.py` into `cosing_dictionary.sqlite` with CAS numbers, Canonical SMILES (for discrete organic compounds), substance type classification (`discrete_candidate`, `unmapped_polymer`, `unmapped_botanical`, `unmapped_mixture`, `unmapped_inorganic`), CosIng functions, and EU annex notes.
* **Open Beauty Facts Product Catalog (`23,675` products):** Seeded via `backend/src/seed_barcodes.py`, including `17,524` photographed products classified into 7 cosmetic categories (`Skincare`, `Haircare`, `Cleansers`, `Makeup`, `Sun Care`, `Fragrance`, `Oral & Other`) for instant barcode/catalog lookup.

---

## 2. Chemical Data Preprocessing and Standardization (`prepare_data.py`)

Raw SMILES strings are processed sequentially using RDKit:
1. **Structural Validation:** Strings failing `Chem.MolFromSmiles()` or displaying invalid valences are discarded.
2. **Salt and Solvent Stripping:** `LargestFragmentChooser` strips counterions ($Na^+$, $Cl^-$, etc.) and crystallization solvents, retaining the largest parent organic fragment.
3. **Canonicalization and Deduplication:** Molecules are canonicalized without stereochemistry ambiguity; duplicate post-desalting structures are aggregated and records with conflicting labels ($0$ vs. $1$) on the same assay are removed.

---

## 3. Feature Engineering & Preprocessing (`prepare_data.py`, `preprocessing.py`)

Two complementary molecular representations are concatenated (`2,053–2,054` active features after filtering per endpoint):
* **Physicochemical & Topological Descriptors (RDKit 2D):** Interpretable molecular properties including `MolWt`, `MolLogP`, `TPSA`, `NumHDonors`, `NumHAcceptors`, `NumRotatableBonds`, `FractionCSP3`, `RingCount`, and aromaticity descriptors.
* **Morgan Circular Fingerprints (ECFP4):** Radius $r = 2$, length `2048` bits capturing local chemical substructures.
* **Leakage-Free Preprocessing (`preprocessing.py`):** Fitted exclusively on the training fold — removes zero-variance and highly collinear ($|r| > 0.95$) features, imputes missing descriptor values with training medians, and applies `StandardScaler` where needed (Logistic Regression).

---

## 4. Data Splitting Strategy: 5-Seed Bemis–Murcko Scaffold Splitting (`splitting.py`)

To prevent structural data leakage between close chemical analogs:
* Each compound's **Bemis–Murcko core scaffold** is extracted via RDKit.
* Identical scaffolds are kept within the same partition across **80% Training**, **10% Validation**, and **10% Test** splits.
* All benchmarks are evaluated across **5 distinct random seeds** (reference production seed: `42`) and compared via paired Wilcoxon signed-rank tests (`backend/models/wilcoxon_tests.json`).

---

## 5. Trained Production Models & Measured Performance (`training_metadata.json`)

Three model families (**Logistic Regression**, **Random Forest**, **XGBoost**) were benchmarked across four imbalance strategies (**Class Weighting**, **RUS**, **SMOTE**, **SMOTEENN**). Per-endpoint probability thresholds were tuned on the validation split, and the best-performing bundle per endpoint was serialized to `backend/models/<endpoint>.joblib`:

| Endpoint | Selected Model | Imbalance Strategy | Tuned Threshold | Test ROC-AUC (Mean ± SD) | Test PR-AUC (Mean ± SD) | Bal. Acc. | MCC | SHAP Split $\rho$ |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| `NR-AR` | XGBoost | `smoteenn` | 0.425 | 0.780 ± 0.053 | 0.537 ± 0.138 | 0.723 | 0.610 | **0.929** |
| `NR-AR-LBD` | RandomForest | `smoteenn` | 0.575 | 0.840 ± 0.083 | 0.454 ± 0.325 | 0.727 | 0.490 | **0.780** |
| `NR-AhR` | XGBoost | `class_weight` | 0.500 | 0.878 ± 0.026 | 0.584 ± 0.072 | 0.745 | 0.465 | **0.914** |
| `NR-Aromatase` | XGBoost | `smoteenn` | 0.150 | 0.790 ± 0.026 | 0.306 ± 0.064 | 0.616 | 0.255 | **0.898** |
| `NR-ER` | RandomForest | `rus` | 0.675 | 0.774 ± 0.026 | 0.527 ± 0.043 | 0.700 | 0.385 | **0.797** |
| `NR-ER-LBD` | XGBoost | `smoteenn` | 0.275 | 0.804 ± 0.067 | 0.492 ± 0.117 | 0.689 | 0.528 | **0.934** |
| `NR-PPAR-gamma` | RandomForest | `smote` | 0.225 | 0.808 ± 0.034 | 0.273 ± 0.106 | 0.628 | 0.249 | **0.760** |
| `SR-ARE` | RandomForest | `class_weight` | 0.375 | 0.825 ± 0.015 | 0.525 ± 0.044 | 0.732 | 0.385 | **0.744** |
| `SR-ATAD5` | RandomForest | `class_weight` | 0.350 | 0.823 ± 0.047 | 0.287 ± 0.100 | 0.659 | 0.278 | **0.771** |
| `SR-HSE` | RandomForest | `class_weight` | 0.400 | 0.808 ± 0.052 | 0.382 ± 0.058 | 0.685 | 0.374 | **0.760** |
| `SR-MMP` | RandomForest | `class_weight` | 0.400 | 0.908 ± 0.026 | 0.733 ± 0.054 | 0.826 | 0.614 | **0.780** |
| `SR-p53` | RandomForest | `class_weight` | 0.325 | 0.851 ± 0.035 | 0.430 ± 0.082 | 0.695 | 0.357 | **0.738** |

---

## 6. Explainability (SHAP) and Stability Verification (`explainability.py`)

* **Global Stability (`shap_stability_report.json`):** Split-half Spearman rank correlation of feature importance exceeds the target threshold ($\rho \ge 0.70$) on **all 12/12 endpoints** (range: `0.738` to `0.934`, all $p < 10^{-4}$). Top-10 global drivers per endpoint are persisted in `backend/models/global_shap_top10.json`.
* **Local Per-Ingredient Explanations:** At inference time, `TreeExplainer` computes the top-`k` (default `5`) local SHAP contributions for the top signaling pathways (default top `3` endpoints per molecule for low latency), mapping technical descriptor/fingerprint names to human-readable chemical explanations.

---

## 7. Applicability Domain Calibration (`ad_calibration.json`)

Aligned with OECD (Q)SAR validation principles, the Applicability Domain module computes the maximum Tanimoto similarity between each queried molecule's Morgan fingerprint ($A$) and the Tox21 training reference matrix ($B_i$ in `train_fingerprints.npz`):

$$T(A, B) = \frac{|A \cap B|}{|A \cup B|}$$

Coverage–accuracy curves across similarity thresholds (`0.00` to `0.50`) are recorded in `backend/models/ad_calibration.json`. Molecules falling below domain thresholds are flagged with `in_domain: false` and a human-readable low-confidence warning in the client UI so users never mistake structural extrapolation for reliable screening.

---

## 8. Downstream Personalization Layer (`personalization.py`)

On top of the molecule-level ML/SHAP output, `evaluate_personalization()` evaluates each product against the active user's profile:
* **Declared Allergens:** Critical exact/substring matching against INCI names.
* **Free-From Preferences:** Detects fragrance (using `_is_pure_fragrance()` to avoid false positives on humectants like `GLYCERIN`), parabens, sulfates, drying alcohols, silicones, and essential oils.
* **Skin Type & Pregnancy / Endocrine Sensitivity:** Flags comedogenic/irritating/harsh actives for sensitive, acne-prone, or dry skin and highlights elevated Nuclear Receptor (`NR-*`) signals when hormonal/pregnancy sensitivity is enabled.
* **Transparent Outputs:** Produces a `0–100` personal compatibility score (`suitable`, `caution`, `avoid`), bilingual highlights (`EN` & `TR`), CosIng functional breakdown counts, and 12-pathway peak probabilities for visual comparison.
