"""Feature preprocessing (median imputation, zero-variance & collinearity filtering, scaling)."""

from __future__ import annotations

from typing import List, Optional

import numpy as np
import pandas as pd
from sklearn.base import BaseEstimator, TransformerMixin
from sklearn.preprocessing import StandardScaler

DESCRIPTOR_COLS: List[str] = [
    "MolWt",
    "MolLogP",
    "TPSA",
    "NumHDonors",
    "NumHAcceptors",
    "NumRotatableBonds",
]


class FeaturePreprocessor(BaseEstimator, TransformerMixin):
    """Training-fold-only feature filter, median imputer, and optional scaler.

    Fits strictly on training data to prevent validation/test leakage:
    1. Imputes missing values with training-set medians.
    2. Drops zero-variance features on the training fold.
    3. Drops highly collinear features (|r| > corr_threshold) prioritizing
       physicochemical descriptors over fingerprint bits.
    4. Optionally applies StandardScaler (used for Logistic Regression).
    """

    def __init__(self, corr_threshold: float = 0.95, scale: bool = False):
        self.corr_threshold = corr_threshold
        self.scale = scale

    def fit(self, X: pd.DataFrame, y=None) -> "FeaturePreprocessor":
        X_df = X.copy() if isinstance(X, pd.DataFrame) else pd.DataFrame(X)
        self.input_columns_: List[str] = list(X_df.columns)

        # Keep interpretable descriptors first so collinear fingerprint bits are dropped instead
        ordered_cols = [c for c in DESCRIPTOR_COLS if c in X_df.columns] + [
            c for c in X_df.columns if c not in DESCRIPTOR_COLS
        ]
        X_ord = X_df[ordered_cols].astype(np.float32)

        self.medians_: pd.Series = X_ord.median(numeric_only=True).fillna(0.0)
        X_imp = X_ord.fillna(self.medians_).to_numpy(dtype=np.float32)

        # 1. Remove zero-variance columns
        stds = X_imp.std(axis=0)
        non_zero_mask = stds > 1e-8
        cols_nz = [c for c, keep in zip(ordered_cols, non_zero_mask) if keep]
        X_nz = X_imp[:, non_zero_mask]
        stds_nz = stds[non_zero_mask]

        # 2. Remove highly collinear columns (|r| > corr_threshold) via fast matrix product
        if len(cols_nz) > 1:
            means = X_nz.mean(axis=0)
            Z = (X_nz - means) / stds_nz
            corr_matrix = np.abs((Z.T @ Z) / max(len(Z) - 1, 1))
            np.fill_diagonal(corr_matrix, 0.0)

            keep_flags = np.ones(len(cols_nz), dtype=bool)
            for i in range(len(cols_nz)):
                if not keep_flags[i]:
                    continue
                high_corr = np.where(corr_matrix[i, i + 1 :] > self.corr_threshold)[0]
                if len(high_corr) > 0:
                    keep_flags[i + 1 + high_corr] = False
            self.selected_columns_: List[str] = [
                c for c, keep in zip(cols_nz, keep_flags) if keep
            ]
        else:
            self.selected_columns_ = cols_nz

        X_sel = X_df[self.selected_columns_].fillna(
            self.medians_[self.selected_columns_]
        ).to_numpy(dtype=np.float32)

        self.scaler_: Optional[StandardScaler] = None
        if self.scale:
            self.scaler_ = StandardScaler()
            self.scaler_.fit(X_sel)

        return self

    def transform(self, X: pd.DataFrame) -> np.ndarray:
        # Fast NumPy column indexing avoids 400ms pandas 2054-column DataFrame.fillna overhead
        if not hasattr(self, "_fast_col_indices") or self._fast_col_indices is None:
            col_map = {c: i for i, c in enumerate(self.input_columns_)}
            self._fast_col_indices = np.array(
                [col_map[c] for c in self.selected_columns_], dtype=np.int64
            )
            self._fast_medians = self.medians_[self.selected_columns_].to_numpy(
                dtype=np.float32
            )

        if isinstance(X, pd.DataFrame):
            arr = X.to_numpy(dtype=np.float32, copy=False)
        else:
            arr = np.asarray(X, dtype=np.float32)

        X_sel = arr[:, self._fast_col_indices]
        if np.isnan(X_sel).any():
            X_sel = np.where(np.isnan(X_sel), self._fast_medians, X_sel)

        if self.scaler_ is not None:
            return self.scaler_.transform(X_sel).astype(np.float32)
        return X_sel
