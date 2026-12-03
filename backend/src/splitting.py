"""Bemis-Murcko scaffold-based dataset splitting (80/10/10 across 5 random seeds)."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import numpy as np
import pandas as pd
from rdkit import Chem
from rdkit.Chem.Scaffolds import MurckoScaffold

BACKEND_DIR = Path(__file__).resolve().parent.parent
PROCESSED_DIR = BACKEND_DIR / "data" / "processed"
TARGETS_PATH = PROCESSED_DIR / "tox21_clean_targets.csv"
SPLITS_OUTPUT_PATH = PROCESSED_DIR / "scaffold_splits.json"

SEEDS: List[int] = [42, 123, 456, 789, 2026]
TARGET_COLS: List[str] = [
    "NR-AR",
    "NR-AR-LBD",
    "NR-AhR",
    "NR-Aromatase",
    "NR-ER",
    "NR-ER-LBD",
    "NR-PPAR-gamma",
    "SR-ARE",
    "SR-ATAD5",
    "SR-HSE",
    "SR-MMP",
    "SR-p53",
]


def extract_bemis_murcko_scaffold(smiles: str, acyclic_as_unique: bool = True) -> str:
    """Extract chirality-agnostic Bemis-Murcko core scaffold SMILES.

    Acyclic molecules have no ring scaffold (`""`). When `acyclic_as_unique` is
    True, each acyclic molecule is keyed by its own canonical SMILES so acyclic
    compounds can distribute across train/val/test instead of collapsing into
    one giant bucket.
    """
    mol = Chem.MolFromSmiles(smiles)
    if mol is None:
        return f"INVALID::{smiles}"
    scaffold = MurckoScaffold.MurckoScaffoldSmiles(mol=mol, includeChirality=False)
    if not scaffold and acyclic_as_unique:
        return f"ACYCLIC::{smiles}"
    return scaffold


def build_scaffold_groups(smiles_list: List[str]) -> Dict[str, List[int]]:
    """Map each Bemis-Murcko scaffold string to its molecule row indices."""
    groups: Dict[str, List[int]] = {}
    for idx, smi in enumerate(smiles_list):
        scaffold = extract_bemis_murcko_scaffold(smi, acyclic_as_unique=True)
        groups.setdefault(scaffold, []).append(idx)
    return groups


def _has_enough_positives(
    targets_df: pd.DataFrame,
    val_idx: List[int],
    test_idx: List[int],
    min_positives: int = 3,
) -> bool:
    """Ensure every endpoint has at least `min_positives` positives in val and test."""
    for col in TARGET_COLS:
        val_pos = int((targets_df.iloc[val_idx][col] == 1).sum())
        test_pos = int((targets_df.iloc[test_idx][col] == 1).sum())
        if val_pos < min_positives or test_pos < min_positives:
            return False
    return True


def scaffold_split(
    smiles_list: List[str],
    targets_df: Optional[pd.DataFrame] = None,
    train_frac: float = 0.80,
    val_frac: float = 0.10,
    test_frac: float = 0.10,
    seed: int = 42,
    min_val_test_positives: int = 3,
    max_attempts: int = 50,
) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Partition indices into train/val/test preserving Bemis-Murcko scaffolds."""
    if not np.isclose(train_frac + val_frac + test_frac, 1.0):
        raise ValueError("train_frac + val_frac + test_frac must equal 1.0")

    n_total = len(smiles_list)
    n_val_target = int(round(n_total * val_frac))
    n_test_target = int(round(n_total * test_frac))

    groups = build_scaffold_groups(smiles_list)
    scaffold_keys = list(groups.keys())

    for attempt in range(max_attempts):
        rng = np.random.default_rng(seed + attempt * 1009)
        shuffled_keys = list(scaffold_keys)
        rng.shuffle(shuffled_keys)

        train_idx: List[int] = []
        val_idx: List[int] = []
        test_idx: List[int] = []

        # Assign large scaffolds (> val/test budget) directly to train first,
        # then greedily fill val and test up to their 10% budgets.
        for key in shuffled_keys:
            idxs = groups[key]
            group_size = len(idxs)
            if group_size > n_val_target or group_size > n_test_target:
                train_idx.extend(idxs)
            elif len(val_idx) + group_size <= n_val_target:
                val_idx.extend(idxs)
            elif len(test_idx) + group_size <= n_test_target:
                test_idx.extend(idxs)
            else:
                train_idx.extend(idxs)

        if targets_df is None or _has_enough_positives(
            targets_df, val_idx, test_idx, min_positives=min_val_test_positives
        ):
            return (
                np.array(sorted(train_idx), dtype=np.int64),
                np.array(sorted(val_idx), dtype=np.int64),
                np.array(sorted(test_idx), dtype=np.int64),
            )

    raise RuntimeError(
        f"Could not satisfy min_val_test_positives={min_val_test_positives} "
        f"for seed={seed} within {max_attempts} attempts."
    )


def generate_and_save_splits(
    targets_path: Path = TARGETS_PATH,
    output_path: Path = SPLITS_OUTPUT_PATH,
    seeds: List[int] = SEEDS,
) -> Dict[str, Dict[str, List[int]]]:
    """Generate 5-seed Bemis-Murcko scaffold splits and persist them to JSON."""
    df = pd.read_csv(targets_path)
    smiles_list = df["clean_smiles"].tolist()
    splits: Dict[str, Dict[str, List[int]]] = {}

    for seed in seeds:
        train_idx, val_idx, test_idx = scaffold_split(
            smiles_list, targets_df=df, seed=seed
        )
        splits[str(seed)] = {
            "train": train_idx.tolist(),
            "val": val_idx.tolist(),
            "test": test_idx.tolist(),
        }
        min_pos_val = min(int((df.iloc[val_idx][c] == 1).sum()) for c in TARGET_COLS)
        min_pos_test = min(int((df.iloc[test_idx][c] == 1).sum()) for c in TARGET_COLS)
        print(
            f"Seed {seed:4d} -> Train: {len(train_idx)} ({len(train_idx)/len(df):.1%}), "
            f"Val: {len(val_idx)} ({len(val_idx)/len(df):.1%}), "
            f"Test: {len(test_idx)} ({len(test_idx)/len(df):.1%}) | "
            f"Min positives (Val/Test): {min_pos_val}/{min_pos_test}"
        )

    output_path.parent.mkdir(parents=True, exist_ok=True)
    with open(output_path, "w", encoding="utf-8") as f:
        json.dump(splits, f)
    print(f"Scaffold splits saved to: {output_path}")
    return splits


if __name__ == "__main__":
    generate_and_save_splits()
