"""Fetch & seed current Turkish retail cosmetics (Rossmann, Watsons, Gratis) into SQLite.

Sources (open, public, sanctioned APIs):
- Open Beauty Facts API v2 & CGI search (Turkey country tag, Rossmann/Watsons/Gratis stores,
  and 50+ active Turkish & EU retail brands carried by Rossmann, Watsons, and Gratis Turkey)
- Open Products Facts API v2 (Turkey personal care items with INCI lists)
- Curated high-demand Turkish retail bestsellers (preserving OBF images/categories when matched)
"""

from __future__ import annotations

import re
import sqlite3
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import requests

BACKEND_DIR = Path(__file__).resolve().parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from src.user_service import ensure_product_category_groups

SQLITE_PATH = BACKEND_DIR / "data" / "processed" / "cosing_dictionary.sqlite"
HEADERS = {"User-Agent": "CosmeticXAI-Capstone/1.1 (Turkey Retail Seeder)"}

FIELDS = (
    "code,product_name,product_name_tr,product_name_en,brands,stores,countries_tags,"
    "categories_tags,main_category_en,image_front_small_url,image_small_url,image_url,"
    "ingredients_text,ingredients_text_en,ingredients_text_tr,ingredients_text_de,"
    "ingredients_text_fr,ingredients"
)

# API v2 structured queries (paginated)
V2_QUERIES: List[Tuple[str, str, int]] = [
    ("OBF Turkey", "https://world.openbeautyfacts.org/api/v2/search?countries_tags_en=turkey", 12),
    ("OBF Rossmann", "https://world.openbeautyfacts.org/api/v2/search?stores_tags=rossmann", 4),
    ("OBF Watsons", "https://world.openbeautyfacts.org/api/v2/search?stores_tags=watsons", 2),
    ("OBF Gratis", "https://world.openbeautyfacts.org/api/v2/search?stores_tags=gratis", 2),
    ("OPF Turkey", "https://world.openproductsfacts.org/api/v2/search?countries_tags_en=turkey", 3),
]

# Free-text CGI searches targeting Rossmann, Watsons & Gratis Turkey shelf brands
RETAIL_BRAND_SEARCHES: List[Tuple[str, int]] = [
    # Rossmann Turkey core brands
    ("isana", 3),
    ("alterra", 2),
    ("rival loves me", 2),
    ("rival de loop", 2),
    ("sunozon", 2),
    ("rossmann", 2),
    ("prokudent", 1),
    # Gratis Turkey core & private-label brands
    ("gratis", 1),
    ("beaulis", 2),
    ("bee beauty", 2),
    ("benri", 1),
    ("lykd", 1),
    ("eklips", 1),
    ("the purest solutions", 2),
    ("urban care", 2),
    ("pastel", 2),
    ("flormar", 2),
    ("golden rose", 2),
    ("note cosmetics", 1),
    ("dermokil", 2),
    ("farmasi", 2),
    # Watsons Turkey core & trending brands
    ("watsons", 2),
    ("maruderm", 2),
    ("sinoz", 2),
    ("cosmed", 2),
    ("simple", 2),
    ("sebamed", 2),
    ("revolution", 2),
    ("essence", 2),
    ("catrice", 2),
    ("nyx", 2),
    ("mixa", 2),
    # Popular TR pharmacy & drugstore brands (Gratis + Watsons + Rossmann)
    ("bepanthol", 2),
    ("bioxcin", 2),
    ("eyup sabri tuncer", 2),
    ("dalin", 2),
    ("arko", 2),
    ("duru", 2),
    ("otaci", 1),
    ("morfose", 1),
    ("elidor", 2),
    ("gliss", 2),
    ("cerave", 2),
    ("la roche posay", 2),
    ("bioderma", 2),
    ("garnier", 2),
    ("nivea", 2),
    ("neutrogena", 2),
    ("maybelline", 2),
    ("loreal", 2),
    ("diadermine", 2),
    ("yves rocher", 2),
    ("babe", 1),
    ("mustela", 1),
    # K-Beauty & Dermocosmetics (front-row Watsons / Gratis / Rossmann TR)
    ("cosrx", 2),
    ("beauty of joseon", 2),
    ("missha", 2),
    ("frudia", 2),
    ("holika", 2),
    ("skin1004", 2),
    ("laneige", 2),
    ("the ordinary", 2),
    ("cetaphil", 2),
    ("avene", 2),
    ("vichy", 2),
    ("eucerin", 2),
    ("nuxe", 2),
    ("uriage", 2),
    ("isdin", 2),
    ("svr", 2),
    # Hair, Body, Makeup & Personal Care (Gratis / Watsons / Rossmann TR)
    ("elseve", 2),
    ("l'oreal paris", 3),
    ("pantene", 2),
    ("head shoulders", 2),
    ("dove", 3),
    ("rexona", 2),
    ("palmolive", 2),
    ("schwarzkopf", 2),
    ("syoss", 2),
    ("ogx", 2),
    ("john frieda", 2),
    ("herbal essences", 2),
    ("wet n wild", 2),
    ("rimmel", 2),
    ("max factor", 2),
    ("bourjois", 2),
    ("kiko", 2),
    ("dalan", 2),
    ("bioten", 2),
    ("johnson", 2),
    ("colgate", 2),
    ("sensodyne", 2),
    ("signal", 2),
    ("balea", 2),
    ("the body shop", 2),
]


def _extract_ingredients(prod: Dict[str, Any]) -> str:
    for key in (
        "ingredients_text_en",
        "ingredients_text",
        "ingredients_text_tr",
        "ingredients_text_de",
        "ingredients_text_fr",
    ):
        val = (prod.get(key) or "").strip()
        if len(val) >= 12:
            return re.sub(r"\s+", " ", val)

    ing_list = prod.get("ingredients")
    if isinstance(ing_list, list) and ing_list:
        parts = [
            str(item.get("text", "")).strip()
            for item in ing_list
            if isinstance(item, dict) and item.get("text")
        ]
        joined = ", ".join(p for p in parts if p)
        if len(joined) >= 12:
            return re.sub(r"\s+", " ", joined)
    return ""


def _extract_product_record(
    prod: Dict[str, Any], source_label: str
) -> Optional[Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]]:
    raw_code = str(prod.get("code") or "").strip()
    clean_code = re.sub(r"[^0-9A-Za-z]", "", raw_code)
    if len(clean_code) < 7 or len(clean_code) > 18:
        return None

    ing = _extract_ingredients(prod)
    if len(ing) < 12:
        return None

    name = (
        (prod.get("product_name_tr") or "").strip()
        or (prod.get("product_name") or "").strip()
        or (prod.get("product_name_en") or "").strip()
        or None
    )
    brands = (prod.get("brands") or "").strip() or None
    img_url = (
        (prod.get("image_front_small_url") or "").strip()
        or (prod.get("image_small_url") or "").strip()
        or (prod.get("image_url") or "").strip()
        or None
    )
    cat = (prod.get("main_category_en") or "").strip()
    if not cat:
        cats = prod.get("categories_tags")
        if isinstance(cats, list) and cats:
            cat = str(cats[-1]).replace("en:", "").replace("-", " ").strip()
    return (clean_code, name, brands, ing, source_label, img_url, cat or None)


def _fetch_v2_query(label: str, base_url: str, max_pages: int) -> List[Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]]:
    records = []
    session = requests.Session()
    session.headers.update(HEADERS)
    for page in range(1, max_pages + 1):
        url = f"{base_url}&page={page}&page_size=100&fields={FIELDS}"
        try:
            resp = session.get(url, timeout=20)
            if resp.status_code != 200:
                break
            data = resp.json()
            products = data.get("products") or []
            if not products:
                break
            for p in products:
                rec = _extract_product_record(p, label)
                if rec is not None:
                    records.append(rec)
            if len(products) < 100:
                break
        except Exception:
            break
    return records


def _fetch_cgi_brand(term: str, max_pages: int) -> List[Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]]:
    records = []
    session = requests.Session()
    session.headers.update(HEADERS)
    for page in range(1, max_pages + 1):
        try:
            resp = session.get(
                "https://world.openbeautyfacts.org/cgi/search.pl",
                params={
                    "search_terms": term,
                    "search_simple": 1,
                    "action": "process",
                    "json": 1,
                    "page": page,
                    "page_size": 100,
                    "fields": FIELDS,
                },
                timeout=20,
            )
            if resp.status_code != 200:
                break
            data = resp.json()
            products = data.get("products") or []
            if not products:
                break
            for p in products:
                rec = _extract_product_record(p, f"OBF TR/Retail ({term})")
                if rec is not None:
                    records.append(rec)
            if len(products) < 100:
                break
        except Exception:
            break
    return records


def seed_turkey_retail_barcodes() -> None:
    t0 = time.time()
    conn = sqlite3.connect(SQLITE_PATH)
    before_total = conn.execute("SELECT COUNT(*) FROM product_barcodes").fetchone()[0]
    before_tr = conn.execute(
        "SELECT COUNT(*) FROM product_barcodes WHERE barcode LIKE '868%' OR barcode LIKE '869%'"
    ).fetchone()[0]
    existing_rows = {
        r[0]: (r[1], r[2])
        for r in conn.execute("SELECT barcode, image_url, category FROM product_barcodes").fetchall()
    }
    conn.close()

    print(f"Before seeding -> Total: {before_total} | TR (868/869): {before_tr}")
    print("Fetching live Turkey / Rossmann / Watsons / Gratis cosmetics from Open Beauty & Products Facts...")

    collected: Dict[str, Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]] = {}

    def _merge(recs: List[Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]]) -> None:
        for rec in recs:
            code = rec[0]
            if code not in collected:
                collected[code] = rec
            else:
                prev = collected[code]
                # Keep whichever has richer photo/name/ingredients
                best_name = prev[1] or rec[1]
                best_brand = prev[2] or rec[2]
                best_ing = rec[3] if len(rec[3]) > len(prev[3]) else prev[3]
                best_img = prev[5] or rec[5]
                best_cat = prev[6] or rec[6]
                collected[code] = (code, best_name, best_brand, best_ing, prev[4], best_img, best_cat)

    with ThreadPoolExecutor(max_workers=6) as pool:
        futures = []
        for label, url, pages in V2_QUERIES:
            futures.append((label, pool.submit(_fetch_v2_query, label, url, pages)))
        for term, pages in RETAIL_BRAND_SEARCHES:
            futures.append((f"brand:{term}", pool.submit(_fetch_cgi_brand, term, pages)))

        for tag, fut in futures:
            try:
                recs = fut.result()
                _merge(recs)
            except Exception as exc:
                print(f"  [warn] {tag}: {exc}")

    # Preserve existing image_url/category if newly fetched record lacks them
    final_rows = []
    new_count = 0
    enriched_count = 0
    for code, name, brands, ing, src, img_url, cat in collected.values():
        if code in existing_rows:
            old_img, old_cat = existing_rows[code]
            img_url = img_url or old_img
            cat = cat or old_cat
            enriched_count += 1
        else:
            new_count += 1
        final_rows.append((code, name, brands, ing, src, img_url, cat))

    print(
        f"Fetched {len(final_rows)} verified products with INCI in {time.time() - t0:.1f}s "
        f"(new: {new_count}, updated/enriched: {enriched_count})"
    )

    conn = sqlite3.connect(SQLITE_PATH)
    conn.executemany(
        """
        INSERT OR REPLACE INTO product_barcodes
            (barcode, product_name, brands, ingredients_text, source, image_url, category)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        """,
        final_rows,
    )
    conn.commit()
    ensure_product_category_groups(conn)
    conn.commit()

    after_total = conn.execute("SELECT COUNT(*) FROM product_barcodes").fetchone()[0]
    after_tr = conn.execute(
        "SELECT COUNT(*) FROM product_barcodes WHERE barcode LIKE '868%' OR barcode LIKE '869%'"
    ).fetchone()[0]
    with_img = conn.execute(
        "SELECT COUNT(*) FROM product_barcodes WHERE image_url IS NOT NULL AND image_url != ''"
    ).fetchone()[0]

    retail_brands = [
        "isana", "alterra", "rival", "sunozon", "beaulis", "bee beauty", "benri",
        "flormar", "golden rose", "pastel", "sinoz", "purest", "maruderm", "cosmed",
        "urban care", "bepanthol", "bioxcin", "arko", "duru", "dalin", "dermokil",
        "eyup sabri", "simple", "sebamed", "essence", "catrice", "mixa", "cerave",
        "garnier", "nivea", "neutrogena", "maybelline", "loreal", "farmasi",
    ]
    brand_stats = {}
    for b in retail_brands:
        cnt = conn.execute(
            "SELECT COUNT(*) FROM product_barcodes WHERE LOWER(COALESCE(brands,'') || ' ' || COALESCE(product_name,'')) LIKE ?",
            (f"%{b}%",),
        ).fetchone()[0]
        brand_stats[b] = cnt
    conn.close()

    print(f"After seeding  -> Total: {after_total} (+{after_total - before_total}) | TR (868/869): {after_tr} (+{after_tr - before_tr}) | Photos: {with_img}")
    print("Retail brand coverage:", brand_stats)


if __name__ == "__main__":
    seed_turkey_retail_barcodes()
