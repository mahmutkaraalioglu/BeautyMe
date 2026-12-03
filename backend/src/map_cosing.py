"""Build the local CosIng + PubChem Canonical SMILES dictionary (SQLite & Parquet)."""

from __future__ import annotations

import argparse
import json
import re
import sqlite3
import sys
import time
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import pandas as pd
import requests

BACKEND_DIR = Path(__file__).resolve().parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from src.prepare_data import standardize_smiles

COSING_RAW_DIR = BACKEND_DIR / "data" / "raw" / "cosing"
PROCESSED_DIR = BACKEND_DIR / "data" / "processed"
SQLITE_PATH = PROCESSED_DIR / "cosing_dictionary.sqlite"
PARQUET_PATH = PROCESSED_DIR / "cosing_dictionary.parquet"
STATS_PATH = PROCESSED_DIR / "cosing_mapping_stats.json"

PUBCHEM_BASE = "https://pubchem.ncbi.nlm.nih.gov/rest/pug/compound"

# High-frequency cosmetic ingredients pre-seeded with verified SMILES
# (all passed through RDKit standardize_smiles before persistence).
SEED_COSMETIC_SMILES: Dict[str, str] = {
    "AQUA": "O",
    "WATER": "O",
    "GLYCERIN": "OCC(O)CO",
    "PROPYLENE GLYCOL": "CC(O)CO",
    "BUTYLENE GLYCOL": "CC(O)CCO",
    "PENTYLENE GLYCOL": "OCCCCC(O)",
    "PROPANEDIOL": "OCCCO",
    "CAPRYLYL GLYCOL": "CCCCCCC(O)CO",
    "SORBITOL": "OC[C@H](O)[C@@H](O)[C@H](O)[C@H](O)CO",
    "UREA": "NC(N)=O",
    "ALLANTOIN": "O=C1NC(=O)C(NC(N)=O)N1",
    "PANTHENOL": "CC(C)(CO)[C@@H](O)C(=O)NCCCO",
    "NIACINAMIDE": "NC(=O)c1cccnc1",
    "TOCOPHEROL": "Cc1c(C)c2c(c(C)c1O)CCC(C)(CCCC(C)CCCC(C)CCCC(C)C)O2",
    "TOCOPHERYL ACETATE": "CC(=O)Oc1c(C)c(C)c2c(c1C)CCC(C)(CCCC(C)CCCC(C)CCCC(C)C)O2",
    "ASCORBIC ACID": "O=C1OC(C(O)CO)=C(O)C1O",
    "RETINOL": "CC1=C(C(CCC1)(C)C)/C=C/C(=C/C=C/C(=C/CO)/C)/C",
    "SALICYLIC ACID": "O=C(O)c1ccccc1O",
    "GLYCOLIC ACID": "O=C(O)CO",
    "LACTIC ACID": "CC(O)C(=O)O",
    "CITRIC ACID": "O=C(O)CC(O)(C(=O)O)CC(=O)O",
    "AZELAIC ACID": "O=C(O)CCCCCCCC(=O)O",
    "KOJIC ACID": "O=c1cc(CO)occ1O",
    "CAFFEINE": "Cn1cnc2c1c(=O)n(C)c(=O)n2C",
    "RESVERATROL": "Oc1ccc(/C=C/c2cc(O)cc(O)c2)cc1",
    "METHYLPARABEN": "COC(=O)c1ccc(O)cc1",
    "ETHYLPARABEN": "CCOC(=O)c1ccc(O)cc1",
    "PROPYLPARABEN": "CCCOC(=O)c1ccc(O)cc1",
    "BUTYLPARABEN": "CCCCOC(=O)c1ccc(O)cc1",
    "PHENOXYETHANOL": "OCCOc1ccccc1",
    "BENZYL ALCOHOL": "OCc1ccccc1",
    "BENZOIC ACID": "O=C(O)c1ccccc1",
    "SODIUM BENZOATE": "O=C([O-])c1ccccc1.[Na+]",
    "SORBIC ACID": "CC=CC=CC(=O)O",
    "POTASSIUM SORBATE": "CC=CC=CC(=O)[O-].[K+]",
    "CHLORPHENESIN": "OCC(O)COc1ccc(Cl)cc1",
    "TRICLOSAN": "Oc1cc(Cl)ccc1Oc1ccc(Cl)cc1Cl",
    "BHT": "Cc1cc(C(C)(C)C)c(O)c(C(C)(C)C)c1",
    "BHA": "COc1ccc(O)c(C(C)(C)C)c1",
    "DISODIUM EDTA": "O=C(O)CN(CCN(CC(=O)[O-])CC(=O)O)CC(=O)[O-].[Na+].[Na+]",
    "TETRASODIUM EDTA": "O=C([O-])CN(CCN(CC(=O)[O-])CC(=O)[O-])CC(=O)[O-].[Na+].[Na+].[Na+].[Na+]",
    "HOMOSALATE": "CC1CC(C)(C)CC(OC(=O)c2ccccc2O)C1",
    "BENZOPHENONE-3": "COc1ccc(C(=O)c2ccccc2)c(O)c1",
    "OXYBENZONE": "COc1ccc(C(=O)c2ccccc2)c(O)c1",
    "BUTYL METHOXYDIBENZOYLMETHANE": "COc1ccc(C(=O)CC(=O)c2ccc(C(C)(C)C)cc2)cc1",
    "AVOBENZONE": "COc1ccc(C(=O)CC(=O)c2ccc(C(C)(C)C)cc2)cc1",
    "OCTOCRYLENE": "CCCCC(CC)COC(=O)C(=C(c1ccccc1)c1ccccc1)C#N",
    "ETHYLHEXYL METHOXYCINNAMATE": "CCCCC(CC)COC(=O)/C=C/c1ccc(OC)cc1",
    "ETHYLHEXYL SALICYLATE": "CCCCC(CC)COC(=O)c1ccccc1O",
    "STEARIC ACID": "CCCCCCCCCCCCCCCCCC(=O)O",
    "PALMITIC ACID": "CCCCCCCCCCCCCCCC(=O)O",
    "OLEIC ACID": "CCCCCCCC/C=C\\CCCCCCCC(=O)O",
    "LINOLEIC ACID": "CCCCC/C=C\\C/C=C\\CCCCCCCC(=O)O",
    "CETYL ALCOHOL": "CCCCCCCCCCCCCCCCO",
    "STEARYL ALCOHOL": "CCCCCCCCCCCCCCCCCCO",
    "CETEARYL ALCOHOL": "CCCCCCCCCCCCCCCCO",
    "SQUALANE": "CC(C)CCCC(C)CCCC(C)CCCCC(C)CCCC(C)CCCC(C)C",
    "SODIUM LAURYL SULFATE": "CCCCCCCCCCCCOS(=O)(=O)[O-].[Na+]",
    "COCAMIDOPROPYL BETAINE": "CCCCCCCCCCCC(=O)NCCC[N+](C)(C)CC(=O)[O-]",
    "CAPRYLIC/CAPRIC TRIGLYCERIDE": "CCCCCCCC(=O)OCC(COC(=O)CCCCCCCC)OC(=O)CCCCCCC",
    "ISOPROPYL MYRISTATE": "CCCCCCCCCCCCCC(=O)OC(C)C",
    "TRIETHANOLAMINE": "OCCN(CCO)CCO",
    "SODIUM HYDROXIDE": "[Na+].[OH-]",
    "ALCOHOL DENAT.": "CCO",
    "ETHANOL": "CCO",
    "LIMONENE": "CC1=CCC(C(=C)C)CC1",
    "LINALOOL": "CC(C)=CCCC(C)(O)C=C",
    "GERANIOL": "CC(C)=CCCC(C)=CCO",
    "CITRONELLOL": "CC(C)=CCCC(C)CCO",
    "EUGENOL": "C=CCc1ccc(O)c(OC)c1",
    "COUMARIN": "O=c1ccc2ccccc2o1",
}

POLYMER_KEYWORDS = (
    "POLYMER", "COPOLYMER", "CROSSPOLYMER", "TERPOLYMER", "HYALURONATE",
    "HYALURONIC ACID", "CARBOMER", "CELLULOSE", "DIMETHICONE", "SILOXANE",
    "SILICONE", "METHICONE", "POLYSORBATE", "ACRYLATE", "ACRYLAMIDE",
    "METHACRYLATE", "STARCH", "XANTHAN GUM", "GUAR", "PECTIN", "AGAR",
    "DEXTRAN", "CHITOSAN", "COLLAGEN", "ELASTIN", "KERATIN", "PROTEIN",
    "PEPTIDE", "PVP", "NYLON-", "POLYETHYLENE", "POLYPROPYLENE",
    "POLYQUATERNIUM", "POLOXAMER", "POLYGLYCERYL", "CARRAGEENAN", "ALGIN",
)
POLYMER_PREFIX_RE = re.compile(r"^(PEG|PPG|POLY|C\d+-\d+\s+ALKYL)")

MIXTURE_KEYWORDS = (
    "PARFUM", "FRAGRANCE", "AROMA", "EXTRACT", " OIL", "BUTTER", " WAX",
    "FILTRATE", "FERMENT", "DISTILLATE", "JUICE", "RESIN", "TINCTURE",
    "LYSATE", "HYDROLYSATE", "ESSENTIAL", "FLOWER WATER", "LEAF WATER",
    "SEED POWDER", "SHELL POWDER", "BARK POWDER", "ROOT POWDER",
    "FRUIT POWDER", "LEAF POWDER", "STEM POWDER", "WAX ESTERS",
)

INORGANIC_NAMES = {
    "TITANIUM DIOXIDE", "ZINC OXIDE", "IRON OXIDES", "MICA", "TALC",
    "SILICA", "KAOLIN", "BENTONITE", "MAGNESIUM ALUMINUM SILICATE",
    "ALUMINUM HYDROXIDE", "CALCIUM CARBONATE", "MAGNESIUM CARBONATE",
    "SODIUM CHLORIDE", "MAGNESIUM SULFATE", "SODIUM SULFATE",
    "ULTRAMARINES", "CHROMIUM OXIDE GREENS", "FERRIC FERROCYANIDE",
    "BISMUTH OXYCHLORIDE", "TIN OXIDE", "ZINC STEARATE",
}


def classify_ingredient(inci_name: str, description: str = "") -> str:
    """Classify a CosIng entry as discrete_candidate, unmapped_polymer, unmapped_mixture, or unmapped_inorganic."""
    upper = inci_name.upper().strip()
    desc_upper = (description or "").upper()

    if upper in SEED_COSMETIC_SMILES:
        return "discrete_candidate"
    if upper in INORGANIC_NAMES or upper.startswith("CI "):
        return "unmapped_inorganic"
    if any(k in upper for k in POLYMER_KEYWORDS) or POLYMER_PREFIX_RE.match(upper):
        return "unmapped_polymer"
    if any(k in upper for k in MIXTURE_KEYWORDS):
        return "unmapped_mixture"
    if "REACTION PRODUCT" in desc_upper or "COPOLYMER" in desc_upper or "POLYMER" in desc_upper:
        return "unmapped_polymer"
    if "EXTRACT OF" in desc_upper or "FIXED OIL" in desc_upper or "ESSENTIAL OIL" in desc_upper:
        return "unmapped_mixture"
    return "discrete_candidate"


def clean_cas(cas_raw: Any) -> Optional[str]:
    """Extract primary valid CAS number from CosIng CAS string."""
    if not isinstance(cas_raw, str):
        return None
    s = cas_raw.strip()
    if not s or s in ("-", "-/-"):
        return None
    # Pick first valid CAS pattern NNNNN-NN-N
    m = re.search(r"\b\d{2,7}-\d{2}-\d\b", s)
    return m.group(0) if m else None


def parse_functions(func_raw: Any) -> List[str]:
    """Parse comma-separated CosIng functions into Title Case list."""
    if not isinstance(func_raw, str) or not func_raw.strip():
        return []
    parts = [p.strip().title() for p in func_raw.split(",") if p.strip()]
    return list(dict.fromkeys(parts))


def load_annex_notes() -> Tuple[Dict[str, str], Dict[str, str]]:
    """Build EU regulatory notes keyed by Annex ref (e.g. 'V/12') and CAS number."""
    by_ref: Dict[str, str] = {}
    by_cas: Dict[str, str] = {}

    annex_specs = [
        ("II", "COSING_Annex.II_v2.csv", "Prohibited substance under EU Cosmetics Regulation Annex II."),
        ("III", "COSING_Annex.III_v2.csv", "Restricted substance under EU Cosmetics Regulation Annex III"),
        ("IV", "COSING_Annex.IV_v2.csv", "Permitted colorant under EU Cosmetics Regulation Annex IV"),
        ("V", "COSING_Annex.V_v2.csv", "Permitted preservative under EU Cosmetics Regulation Annex V"),
        ("VI", "COSING_Annex.VI_v2.csv", "Permitted UV filter under EU Cosmetics Regulation Annex VI"),
    ]

    for roman, filename, prefix in annex_specs:
        path = COSING_RAW_DIR / filename
        if not path.exists():
            continue
        df = pd.read_csv(path, dtype=str, on_bad_lines="skip")
        ref_col = "Reference Number" if "Reference Number" in df.columns else "Reference number"
        max_col = "Maximum concentration in ready for use preparation"
        prod_col = "Product Type, body parts"

        for _, row in df.iterrows():
            ref_val = str(row.get(ref_col, "") or "").strip()
            chem_name = str(row.get("Chemical name / INN", "") or row.get("Chemical name", "") or "").strip()
            if chem_name.lower() == "moved or deleted":
                continue

            details = []
            if max_col in df.columns and pd.notna(row.get(max_col)) and str(row[max_col]).strip():
                details.append(f"Max concentration: {str(row[max_col]).strip()}")
            if prod_col in df.columns and pd.notna(row.get(prod_col)) and str(row[prod_col]).strip():
                details.append(f"Scope: {str(row[prod_col]).strip()}")

            note = prefix if not details else f"{prefix} ({'; '.join(details)})."
            if roman == "II":
                note = prefix

            if ref_val:
                by_ref[f"{roman}/{ref_val}"] = note
            cas = clean_cas(row.get("CAS Number"))
            if cas and cas not in by_cas:
                by_cas[cas] = note

    return by_ref, by_cas


def fetch_pubchem_smiles(identifier: str, timeout: float = 5.0) -> Optional[str]:
    """Query PubChem PUG-REST for ConnectivitySMILES/CanonicalSMILES and standardize with RDKit."""
    url = f"{PUBCHEM_BASE}/name/{requests.utils.quote(identifier, safe='')}/property/ConnectivitySMILES,CanonicalSMILES/JSON"
    try:
        resp = requests.get(url, timeout=timeout)
        if resp.status_code != 200:
            return None
        props = resp.json().get("PropertyTable", {}).get("Properties", [])
        if not props:
            return None
        raw_smi = props[0].get("ConnectivitySMILES") or props[0].get("CanonicalSMILES")
        if not raw_smi:
            return None
        return standardize_smiles(raw_smi)
    except Exception:
        return None


def build_cosing_dictionary(max_pubchem: int = 300, sleep_sec: float = 0.22) -> None:
    """Parse CosIng CSVs, resolve SMILES via seed + PubChem, and write SQLite & Parquet."""
    PROCESSED_DIR.mkdir(parents=True, exist_ok=True)
    inv_path = COSING_RAW_DIR / "COSING_Ingredients-Fragrance.Inventory_v2.csv"
    if not inv_path.exists():
        raise FileNotFoundError(f"CosIng inventory not found at {inv_path}")

    print("1/4 - Reading CosIng inventory and Annex II-VI regulatory tables...")
    inv = pd.read_csv(inv_path, skiprows=6, dtype=str, keep_default_na=False, on_bad_lines="skip")
    by_ref, by_cas = load_annex_notes()

    # Deduplicate by normalized INCI name
    records_by_inci: Dict[str, Dict[str, Any]] = {}
    for _, row in inv.iterrows():
        raw_inci = str(row.get("INCI name", "") or "").strip()
        if not raw_inci or raw_inci.lower() == "nan":
            continue
        inci = re.sub(r"\s+", " ", raw_inci).upper()
        cas = clean_cas(row.get("CAS No"))
        funcs = parse_functions(row.get("Function"))
        desc = str(row.get("Chem/IUPAC Name / Description", "") or "").strip()
        restr = str(row.get("Restriction", "") or "").strip()
        if restr.lower() == "nan":
            restr = ""

        note = "No specific annex restrictions recorded."
        if restr:
            first_ref = restr.split(",")[0].split()[0].strip()
            if first_ref in by_ref:
                note = by_ref[first_ref]
            else:
                note = f"EU CosIng restriction reference: {restr}."
        elif cas and cas in by_cas:
            note = by_cas[cas]

        if inci in records_by_inci:
            existing = records_by_inci[inci]
            existing["functions"] = list(dict.fromkeys(existing["functions"] + funcs))
            if not existing["cas_number"] and cas:
                existing["cas_number"] = cas
            continue

        sub_type = classify_ingredient(inci, desc)
        if sub_type == "unmapped_mixture" and "Perfuming" in funcs and "PARFUM" in inci:
            note = "Fragrance compound mixture."

        records_by_inci[inci] = {
            "inci_name": inci,
            "cas_number": cas,
            "functions": funcs,
            "eu_cosing_note": note,
            "restriction_code": restr or None,
            "substance_type": sub_type,
            "canonical_smiles": None,
            "smiles_source": None,
        }

    # Ensure core seed ingredients exist even if missing from older CosIng dump
    for inci, raw_smi in SEED_COSMETIC_SMILES.items():
        std_smi = standardize_smiles(raw_smi)
        if inci not in records_by_inci:
            records_by_inci[inci] = {
                "inci_name": inci,
                "cas_number": None,
                "functions": [],
                "eu_cosing_note": "No specific annex restrictions recorded.",
                "restriction_code": None,
                "substance_type": "discrete_candidate",
                "canonical_smiles": std_smi,
                "smiles_source": "seed",
            }
        else:
            records_by_inci[inci]["substance_type"] = "discrete_candidate"
            records_by_inci[inci]["canonical_smiles"] = std_smi
            records_by_inci[inci]["smiles_source"] = "seed"

    print(f"      Unique INCI entries parsed: {len(records_by_inci)}")

    # Phase 2: Offline PubChem enrichment prioritizing regulated/CAS discrete candidates
    print(f"2/4 - Resolving up to {max_pubchem} regulated/CAS discrete ingredients via PubChem...")
    candidates = [
        rec
        for rec in records_by_inci.values()
        if rec["substance_type"] == "discrete_candidate"
        and rec["canonical_smiles"] is None
        and rec["cas_number"] is not None
    ]
    # Prioritize entries that carry EU Annex restrictions first
    candidates.sort(key=lambda r: (0 if r["restriction_code"] else 1, r["inci_name"]))

    mapped_pubchem = 0
    for rec in candidates[:max_pubchem]:
        smi = fetch_pubchem_smiles(rec["cas_number"])
        if smi is None:
            smi = fetch_pubchem_smiles(rec["inci_name"])
        if smi:
            rec["canonical_smiles"] = smi
            rec["smiles_source"] = "pubchem"
            mapped_pubchem += 1
        time.sleep(sleep_sec)

    print(f"      PubChem mapped: {mapped_pubchem} / {min(len(candidates), max_pubchem)}")

    # Build DataFrame & SQLite
    print("3/4 - Writing SQLite and Parquet dictionary...")
    df_out = pd.DataFrame(
        [
            {
                "inci_name": r["inci_name"],
                "cas_number": r["cas_number"],
                "functions_json": json.dumps(r["functions"]),
                "eu_cosing_note": r["eu_cosing_note"],
                "restriction_code": r["restriction_code"],
                "substance_type": r["substance_type"],
                "canonical_smiles": r["canonical_smiles"],
                "has_structure": bool(r["canonical_smiles"]),
                "smiles_source": r["smiles_source"],
            }
            for r in records_by_inci.values()
        ]
    )

    df_out.to_parquet(PARQUET_PATH, index=False)

    if SQLITE_PATH.exists():
        SQLITE_PATH.unlink()
    conn = sqlite3.connect(SQLITE_PATH)
    df_out.to_sql("cosing_ingredients", conn, index=False)
    conn.execute("CREATE UNIQUE INDEX idx_inci_name ON cosing_ingredients(inci_name)")
    conn.execute("CREATE INDEX idx_cas_number ON cosing_ingredients(cas_number)")
    conn.commit()
    conn.close()

    stats = {
        "total_entries": int(len(df_out)),
        "has_structure_count": int(df_out["has_structure"].sum()),
        "substance_type_counts": df_out["substance_type"].value_counts().to_dict(),
        "smiles_source_counts": df_out["smiles_source"].dropna().value_counts().to_dict(),
    }
    with open(STATS_PATH, "w", encoding="utf-8") as f:
        json.dump(stats, f, indent=2)

    print("4/4 - Done! Dictionary summary:", json.dumps(stats))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Build CosIng-PubChem SMILES dictionary.")
    parser.add_argument("--max-pubchem", type=int, default=250)
    args = parser.parse_args()
    build_cosing_dictionary(max_pubchem=args.max_pubchem)
