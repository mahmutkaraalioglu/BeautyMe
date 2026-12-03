"""Download full Open Beauty Facts dump (19 MB) + curated TR market products into SQLite."""

from __future__ import annotations

import csv
import gzip
import sqlite3
import sys
from pathlib import Path
from typing import List, Tuple

import requests

# Increase CSV field size limit for long OBF rows
csv.field_size_limit(min(sys.maxsize, 2**31 - 1))

BACKEND_DIR = Path(__file__).resolve().parent.parent
RAW_DIR = BACKEND_DIR / "data" / "raw"
OBF_GZ_PATH = RAW_DIR / "en.openbeautyfacts.org.products.csv.gz"
SQLITE_PATH = BACKEND_DIR / "data" / "processed" / "cosing_dictionary.sqlite"
OBF_DUMP_URL = "https://static.openbeautyfacts.org/data/en.openbeautyfacts.org.products.csv.gz"

# Popular Turkish & EU market products (including regional EAN-13 codes)
CURATED_PRODUCTS: List[Tuple[str, str, str, str]] = [
    (
        "4005900253248",
        "Koruma & Nem Nemlendirici Güneş Losyonu SPF 50+ (200 ml)",
        "Nivea Sun",
        (
            "AQUA, ALCOHOL DENAT., GLYCERIN, BUTYL METHOXYDIBENZOYLMETHANE, "
            "C12-15 ALKYL BENZOATE, DIBUTYL ADIPATE, ISOPROPYL PALMITATE, "
            "BIS-ETHYLHEXYLOXYPHENOL METHOXYPHENYL TRIAZINE, "
            "DIETHYLAMINO HYDROXYBENZOYL HEXYL BENZOATE, ETHYLHEXYL SALICYLATE, "
            "ETHYLHEXYL TRIAZONE, PHENYLBENZIMIDAZOLE SULFONIC ACID, "
            "SILICA DIMETHYL SILYLATE, TOCOPHERYL ACETATE, SODIUM HYALURONATE, "
            "MICROCRYSTALLINE CELLULOSE, CELLULOSE GUM, XANTHAN GUM, "
            "CETYL PALMITATE, STEARYL ALCOHOL, "
            "POLYGLYCERYL-3 METHYLGLUCOSE DISTEARATE, GLYCERYL STEARATE, "
            "SODIUM STEAROYL GLUTAMATE, TRISODIUM ETHYLENEDIAMINE DISUCCINATE, "
            "SODIUM HYDROXIDE, SODIUM CHLORIDE, PHENOXYETHANOL, "
            "HYDROXYACETOPHENONE, CAPRYLYL GLYCOL, LINALOOL, BENZYL ALCOHOL, "
            "LINALYL ACETATE, ALPHA-ISOMETHYL IONONE, CITRONELLOL, VANILLIN, PARFUM"
        ),
    ),
    (
        "4005808012350",
        "Nivea Creme",
        "Nivea",
        (
            "AQUA, PARAFFINUM LIQUIDUM, CERA MICROCRISTALLINA, GLYCERIN, "
            "LANOLIN ALCOHOL, PARAFFIN, PANTHENOL, MAGNESIUM SULFATE, "
            "DECYL OLEATE, OCTYLDODECANOL, ALUMINUM STEARATES, CITRIC ACID, "
            "MAGNESIUM STEARATE, LIMONENE, GERANIOL, HYDROXYCITRONELLAL, "
            "LINALOOL, CITRONELLOL, BENZYL BENZOATE, CINNAMYL ALCOHOL, PARFUM"
        ),
    ),
    (
        "4005808807161",
        "Nivea Soft Nemlendirici Bakım Kremi",
        "Nivea",
        (
            "AQUA, GLYCERIN, PARAFFINUM LIQUIDUM, MYRISTYL ALCOHOL, "
            "BUTYLENE GLYCOL, ALCOHOL DENAT., MYRISTYL MYRISTATE, "
            "PALMITIC ACID, STEARIC ACID, CERA MICROCRISTALLINA, "
            "HYDROGENATED COCO-GLYCERIDES, SIMMONDSIA CHINENSIS SEED OIL, "
            "TOCOPHERYL ACETATE, LANOLIN ALCOHOL, MYRISTIC ACID, "
            "ARACHIDIC ACID, OLEIC ACID, POLYGLYCERYL-2 CAPRATE, "
            "DIMETHICONE, CARBOMER, SODIUM HYDROXIDE, PHENOXYETHANOL, "
            "LINALOOL, CITRONELLOL, ALPHA-ISOMETHYL IONONE, "
            "BENZYL ALCOHOL, LIMONENE, BENZYL SALICYLATE, PARFUM"
        ),
    ),
    (
        "3337875597388",
        "Anthelios UVMune 400 Invisible Fluid SPF 50+",
        "La Roche-Posay",
        (
            "AQUA, ALCOHOL DENAT., TRIETHYL CITRATE, DIISOPROPYL SEBACATE, "
            "SILICA, ETHYLHEXYL SALICYLATE, BIS-ETHYLHEXYLOXYPHENOL METHOXYPHENYL TRIAZINE, "
            "ETHYLHEXYL TRIAZONE, BUTYL METHOXYDIBENZOYLMETHANE, GLYCERIN, "
            "PROPANEDIOL, C12-22 ALKYL ACRYLATE/HYDROXYETHYLACRYLATE COPOLYMER, "
            "METHOXYPROPYLAMINO CYCLOHEXENYLIDENE ETHOXYETHYLCYANOACETATE, "
            "PERLITE, TOCOPHEROL, CAPRYLIC/CAPRIC TRIGLYCERIDE, "
            "ACRYLATES/C10-30 ALKYL ACRYLATE CROSSPOLYMER, CAPRYLYL GLYCOL, "
            "DIETHYLAMINO HYDROXYBENZOYL HEXYL BENZOATE, DROMETRIZOLE TRISILOXANE, "
            "HYDROXYETHYLCELLULOSE, TEREPHTHALYLIDENE DICAMPHOR SULFONIC ACID, "
            "TRIETHANOLAMINE, TRISODIUM ETHYLENEDIAMINE DISUCCINATE"
        ),
    ),
    (
        "3337875597197",
        "Moisturising Cream (Nemlendirici Krem)",
        "CeraVe",
        (
            "AQUA, GLYCERIN, CETEARYL ALCOHOL, CAPRYLIC/CAPRIC TRIGLYCERIDE, "
            "CETYL ALCOHOL, CETEARETH-20, PETROLATUM, POTASSIUM PHOSPHATE, "
            "CERAMIDE NP, CERAMIDE AP, CERAMIDE EOP, CARBOMER, DIMETHICONE, "
            "BEHENTRIMONIUM METHOSULFATE, SODIUM LAUROYL LACTYLATE, "
            "SODIUM HYALURONATE, CHOLESTEROL, PHENOXYETHANOL, "
            "DIPOTASSIUM PHOSPHATE, DISODIUM EDTA, TOCOPHEROL, "
            "PHYTOSPHINGOSINE, XANTHAN GUM, ETHYLHEXYLGLYCERIN"
        ),
    ),
    (
        "3337875597180",
        "Foaming Cleanser (Köpüren Temizleyici)",
        "CeraVe",
        (
            "AQUA, COCAMIDOPROPYL HYDROXYSULTAINE, GLYCERIN, "
            "SODIUM LAUROYL SARCOSINATE, PROPANEDIOL, PEG-150 PENTAERYTHRITYL TETRASTEARATE, "
            "NIACINAMIDE, PEG-6 CAPRYLIC/CAPRIC GLYCERIDES, CERAMIDE NP, "
            "CERAMIDE AP, CERAMIDE EOP, CARBOMER, SODIUM METHYL COCOYL TAURATE, "
            "SODIUM BENZOATE, SODIUM CHLORIDE, SODIUM LAUROYL LACTYLATE, "
            "SODIUM HYALURONATE, CHOLESTEROL, PHENOXYETHANOL, DISODIUM EDTA, "
            "CITRIC ACID, TETRASODIUM EDTA, PHYTOSPHINGOSINE, XANTHAN GUM, ETHYLHEXYLGLYCERIN"
        ),
    ),
    (
        "3401395376706",
        "Sensibio H2O Micellar Water",
        "Bioderma",
        (
            "AQUA, PEG-6 CAPRYLIC/CAPRIC GLYCERIDES, FRUCTOOLIGOSACCHARIDES, "
            "MANNITOL, XYLITOL, RHAMNOSE, CUCUMIS SATIVUS FRUIT EXTRACT, "
            "PROPYLENE GLYCOL, CETRIMONIUM BROMIDE, DISODIUM EDTA"
        ),
    ),
    (
        "3600541358775",
        "Micellar Kusursuz Makyaj Temizleme Suyu",
        "Garnier",
        (
            "AQUA, HEXYLENE GLYCOL, GLYCERIN, POLOXAMER 184, "
            "DISODIUM COCOAMPHODIACETATE, DISODIUM EDTA, MYRTRIMONIUM BROMIDE"
        ),
    ),
    (
        "3574661530871",
        "Hydro Boost Water Gel Nemlendirici",
        "Neutrogena",
        (
            "AQUA, DIMETHICONE, GLYCERIN, DIMETHICONE/VINYL DIMETHICONE CROSSPOLYMER, "
            "SODIUM HYALURONATE, ETHYLHEXYLGLYCERIN, DIMETHICONOL, "
            "CETEARYL OLIVATE, SORBITAN OLIVATE, LAURETH-7, "
            "C12-14 PARETH-12, POLYACRYLAMIDE, DIMETHICONE CROSSPOLYMER, "
            "CARBOMER,C13-14 ISOPARAFFIN, SODIUM HYDROXIDE, "
            "PHENOXYETHANOL, CHLORPHENESIN, METHYLPARABEN, BENZOIC ACID, CI 42090, PARFUM"
        ),
    ),
    (
        "8699546350117",
        "Derma Cilt Bakım Kremi (Dekspantenol)",
        "Bepanthol",
        (
            "AQUA, PANTHENOL, ISOPROPYL MYRISTATE, CETYL ALCOHOL, "
            "STEARYL ALCOHOL, PROPYLENE GLYCOL, LANOLIN, "
            "POTASSIUM CETYL PHOSPHATE, PANTOLACTONE, PHENOXYETHANOL, POTASSIUM HYDROXIDE"
        ),
    ),
    (
        "8681925606526",
        "Leke Karşıtı Güneş Kremi SPF 50+",
        "Sinoz",
        (
            "AQUA, OCTOCRYLENE, ETHYLHEXYL METHOXYCINNAMATE, "
            "BUTYL METHOXYDIBENZOYLMETHANE, C12-15 ALKYL BENZOATE, "
            "TITANIUM DIOXIDE, NIACINAMIDE, GLYCERIN, CETEARYL ALCOHOL, "
            "GLYCERYL STEARATE, PANTHENOL, TOCOPHERYL ACETATE, "
            "SODIUM HYALURONATE, ALLANTOIN, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN"
        ),
    ),
    (
        "8680512631194",
        "Sun Care SPF 50+ Çok Yüksek Korumalı Güneş Spreyi (200 ml)",
        "Bioxcin",
        (
            "AQUA, ETHYLHEXYL METHOXYCINNAMATE, "
            "DIETHYLAMINO HYDROXYBENZOYL HEXYL BENZOATE, "
            "BIS-ETHYLHEXYLOXYPHENOL METHOXYPHENYL TRIAZINE, "
            "ISOPROPYL MYRISTATE, PHENOXYETHANOL, GLYCERIN, "
            "GLYCERYL STEARATE, CETEARETH-15, DICAPRYLYL CARBONATE, "
            "HYALURONIC ACID, PANTHENOL, ALLANTOIN, "
            "SILYBUM MARIANUM SEED EXTRACT, CAMELLIA SINENSIS LEAF EXTRACT, "
            "PARFUM, ETHYLHEXYLGLYCERIN, CARBOMER, XANTHAN GUM"
        ),
    ),
]


def seed_full_obf_database() -> None:
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    if not OBF_GZ_PATH.exists():
        print(f"1/3 - Downloading full Open Beauty Facts dump ({OBF_DUMP_URL})...")
        with requests.get(
            OBF_DUMP_URL,
            headers={"User-Agent": "CosmeticXAI-Capstone/1.0"},
            stream=True,
            timeout=60,
        ) as resp:
            resp.raise_for_status()
            with open(OBF_GZ_PATH, "wb") as f:
                for chunk in resp.iter_content(chunk_size=1024 * 256):
                    if chunk:
                        f.write(chunk)
        print(f"      Saved {OBF_GZ_PATH.stat().st_size / (1024*1024):.1f} MB")
    else:
        print(f"1/3 - Using cached OBF dump at {OBF_GZ_PATH}")

    print("2/3 - Extracting all products with barcodes, photos, categories, and ingredient lists...")
    rows_to_insert: List[Tuple[str, str, str, str, str, str, str]] = []
    seen_codes: set[str] = set()
    curated_barcodes = {c[0] for c in CURATED_PRODUCTS}
    obf_meta: dict[str, Tuple[str, str]] = {}

    with gzip.open(OBF_GZ_PATH, mode="rt", encoding="utf-8", errors="replace") as gz:
        reader = csv.DictReader(gz, delimiter="\t")
        for row in reader:
            code = (row.get("code") or "").strip()
            if not code or len(code) < 7:
                continue
            img_url = (row.get("image_small_url") or row.get("image_url") or "").strip()
            cat = (row.get("main_category_en") or "").strip()
            if code in curated_barcodes:
                obf_meta[code] = (img_url, cat)
                continue
            if code in seen_codes:
                continue
            ing = (row.get("ingredients_text") or "").strip()
            if len(ing) < 12:
                continue
            name = (row.get("product_name") or "").strip() or None
            brands = (row.get("brands") or "").strip() or None
            seen_codes.add(code)
            rows_to_insert.append(
                (code, name, brands, ing, "Open Beauty Facts Dump", img_url or None, cat or None)
            )

    for code, name, brand, ing in CURATED_PRODUCTS:
        img_url, cat = obf_meta.get(code, ("", ""))
        rows_to_insert.insert(
            0,
            (code, name, brand, ing, "Curated TR/EU DB", img_url or None, cat or None),
        )

    print(f"      Found {len(rows_to_insert)} products with verified ingredient lists!")

    print("3/3 - Writing to SQLite product_barcodes table...")
    conn = sqlite3.connect(SQLITE_PATH)
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS product_barcodes (
            barcode TEXT PRIMARY KEY,
            product_name TEXT,
            brands TEXT,
            ingredients_text TEXT NOT NULL,
            source TEXT,
            image_url TEXT,
            category TEXT
        )
        """
    )
    existing_cols = {r[1] for r in conn.execute("PRAGMA table_info(product_barcodes)").fetchall()}
    if "image_url" not in existing_cols:
        conn.execute("ALTER TABLE product_barcodes ADD COLUMN image_url TEXT")
    if "category" not in existing_cols:
        conn.execute("ALTER TABLE product_barcodes ADD COLUMN category TEXT")

    conn.executemany(
        """
        INSERT OR REPLACE INTO product_barcodes
            (barcode, product_name, brands, ingredients_text, source, image_url, category)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        """,
        rows_to_insert,
    )
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_product_name ON product_barcodes(product_name)"
    )
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_product_brands ON product_barcodes(brands)"
    )
    conn.commit()
    total = conn.execute("SELECT COUNT(*) FROM product_barcodes").fetchone()[0]
    with_img = conn.execute(
        "SELECT COUNT(*) FROM product_barcodes WHERE image_url IS NOT NULL AND image_url != ''"
    ).fetchone()[0]
    conn.close()
    print(f"DONE! Total products: {total} | With photos: {with_img}")


if __name__ == "__main__":
    seed_full_obf_database()
