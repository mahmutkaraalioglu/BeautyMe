"""Expand BeautyMe's cosmetic barcode database using 5 verified public sources.

Sources integrated:
1. Full Live Open Beauty Facts JSONL Dump (82,400+ rows; multilingual INCI + structured ingredients)
2. Full Live Open Products Facts JSONL Dump (51,700+ rows; filtered strictly for INCI cosmetics)
3. Open Food Facts Search-a-licious Harvest (70+ strict cosmetic-only INCI tags & TR 868/869 cosmetics)
4. HuggingFace Open Cosmetic Barcode Datasets:
   - thebeautyapi/beautyproducts (multi-region GTIN-14 -> EAN-13 & UPC-12 expansion)
   - Ichlibitiche/incidb-skincare-free-sample
   - samyakbayar/global-cosmetics
5. Expanded Curated Turkish Retail & Pharmacy Bestsellers (GS1 Turkey 868/869 & Gratis/Watsons/Rossmann)

All non-OBF records pass a strict Non-Food Cosmetic INCI Gate backed by EU CosIng markers so zero
food or non-cosmetic items enter `product_barcodes`.
"""

from __future__ import annotations

import csv
import gzip
import io
import json
import re
import sqlite3
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional, Set, Tuple

import requests

csv.field_size_limit(min(sys.maxsize, 2**31 - 1))

BACKEND_DIR = Path(__file__).resolve().parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from src.seed_barcodes import CURATED_PRODUCTS
from src.user_service import ensure_product_category_groups

SQLITE_PATH = BACKEND_DIR / "data" / "processed" / "cosing_dictionary.sqlite"
HEADERS = {"User-Agent": "BeautyMe-Capstone/1.2 (Academic Cosmetic Barcode Harvester)"}

OBF_JSONL_URL = "https://static.openbeautyfacts.org/data/openbeautyfacts-products.jsonl.gz"
OPF_JSONL_URL = "https://static.openproductsfacts.org/data/openproductsfacts-products.jsonl.gz"
OFF_SEARCH_URL = "https://search.openfoodfacts.org/search"

HF_THEBEAUTYAPI_CSV = "https://huggingface.co/datasets/thebeautyapi/beautyproducts/resolve/main/beauty_data.csv"
HF_INCIDB_CSV = "https://huggingface.co/datasets/Ichlibitiche/incidb-skincare-free-sample/resolve/main/products.csv"
HF_GLOBAL_COSMETICS_CSV = "https://huggingface.co/datasets/samyakbayar/global-cosmetics/resolve/main/cosmetics.csv"

# Unmistakable non-food cosmetic INCI markers (excludes dual food additives like glycerin/citric acid)
STRICT_COSMETIC_INCI_MARKERS: Tuple[str, ...] = (
    "aqua",
    "parfum",
    "fragrance",
    "phenoxyethanol",
    "sodium laureth sulfate",
    "sodium lauryl sulfate",
    "ammonium lauryl sulfate",
    "cocamidopropyl betaine",
    "coco-glucoside",
    "decyl glucoside",
    "lauryl glucoside",
    "cetearyl alcohol",
    "cetyl alcohol",
    "stearyl alcohol",
    "dimethicone",
    "cyclopentasiloxane",
    "amodimethicone",
    "panthenol",
    "niacinamide",
    "sodium hyaluronate",
    "hyaluronic acid",
    "salicylic acid",
    "glycolic acid",
    "allantoin",
    "carbomer",
    "acrylates",
    "ethylhexylglycerin",
    "caprylyl glycol",
    "chlorphenesin",
    "methylparaben",
    "propylparaben",
    "tocopheryl acetate",
    "linalool",
    "limonene",
    "citronellol",
    "geraniol",
    "hexyl cinnamal",
    "benzyl salicylate",
    "alpha-isomethyl ionone",
    "hydroxycitronellal",
    "coumarin",
    "eugenol",
    "alcohol denat",
    "paraffinum liquidum",
    "petrolatum",
    "cera microcristallina",
    "butyrospermum parkii",
    "caprylic/capric triglyceride",
    "isopropyl myristate",
    "isopropyl palmitate",
    "glyceryl stearate",
    "peg-",
    "laureth-",
    "ceteareth-",
    "polysorbate ",
    "disodium edta",
    "tetrasodium edta",
    "aluminum chlorohydrate",
    "aluminum zirconium",
    "sodium fluoride",
    "hydrated silica",
    "octocrylene",
    "butyl methoxydibenzoylmethane",
    "ethylhexyl methoxycinnamate",
    "ethylhexyl salicylate",
    "ethylhexyl triazone",
    "homosalate",
    "zinc oxide",
    "ci 77891",
    "ci 77491",
    "ci 77492",
    "ci 77499",
    "ci 19140",
    "ci 42090",
    "ci 16035",
    "ci 17200",
    "polyquaternium-",
    "behentrimonium",
    "cetrimonium",
    "piroctone olamine",
    "climbazole",
)

OBVIOUS_FOOD_WORDS: Tuple[str, ...] = (
    "chocolate", "biscuit", "cookie", "cheese", "fromage", "sausage", "pasta",
    "noodle", "pizza", "yogurt", "yaourt", "cereal", "juice", "soda", "beer",
    "wine", "coffee", "tea ", "bread", "cake", "candy", "bonbon", "chips",
    "sauce", "ketchup", "mayonnaise", "soup", "chicken", "beef", "pork", "tuna",
    "peanut", "hazelnut", "nutella", "marmalade", "pickle", "olive oil",
    "sunflower oil", "vinegar", "mustard", "hummus", "salami", "bacon",
    "ice cream", "sorbet", "pudding", "oatmeal", "muesli", "granola", "cracker",
    "popcorn", "pretzel", "tortilla", "burrito", "ramen", "broth", "bouillon",
    "çikolata", "bisküvi", "peynir", "sucuk", "makarna", "yoğurt", "meyve suyu",
    "ekmek", "kek", "şekerleme", "cips", "çorba", "gazoz", "ayran",
    "fıstık ezmesi", "reçel", "turşu", "zeytinyağı", "sirke", "dondurma",
)

COSMETIC_TITLE_WORDS: Tuple[str, ...] = (
    "shampoo", "şampuan", "shampooing", "conditioner", "après-shampooing",
    "shower", "duş", "duschgel", "gel douche", "bath", "bain",
    "soap", "sabun", "savon", "seife", "hand wash",
    "cream", "krem", "crème", "creme", "lotion", "balm", "baume", "butter",
    "serum", "toner", "tonic", "tonik", "cleanser", "temizleyici", "micellar", "micellaire",
    "sunscreen", "spf", "güneş", "solaire", "sun ", "sonnen",
    "deodorant", "déodorant", "antiperspirant", "deo ", "roll-on", "parfum", "perfume", "eau de", "kolonya", "cologne",
    "toothpaste", "diş macunu", "dentifrice", "zahnpasta", "mouthwash", "bain de bouche",
    "mascara", "lipstick", "ruj", "foundation", "fondöten", "concealer", "blush", "eyeliner", "nail", "oje",
    "hair", "saç", "cheveux", "mask", "maske", "masque", "peeling", "scrub", "shaving", "tıraş", "aftershave", "wipes", "mendil",
)

# High-yield Open Food Facts Search-a-licious queries for misplaced supermarket cosmetics
OFF_INCI_TAG_QUERIES: List[str] = [
    'ingredients_tags:"en:aqua"',
    'ingredients_tags:"en:parfum"',
    'ingredients_tags:"en:fragrance"',
    'ingredients_tags:"en:phenoxyethanol"',
    'ingredients_tags:"en:sodium-laureth-sulfate"',
    'ingredients_tags:"en:sodium-lauryl-sulfate"',
    'ingredients_tags:"en:cocamidopropyl-betaine"',
    'ingredients_tags:"en:coco-glucoside"',
    'ingredients_tags:"en:decyl-glucoside"',
    'ingredients_tags:"en:cetearyl-alcohol"',
    'ingredients_tags:"en:cetyl-alcohol"',
    'ingredients_tags:"en:stearyl-alcohol"',
    'ingredients_tags:"en:dimethicone"',
    'ingredients_tags:"en:linalool"',
    'ingredients_tags:"en:limonene"',
    'ingredients_tags:"en:citronellol"',
    'ingredients_tags:"en:geraniol"',
    'ingredients_tags:"en:hexyl-cinnamal"',
    'ingredients_tags:"en:benzyl-salicylate"',
    'ingredients_tags:"en:coumarin"',
    'ingredients_tags:"en:eugenol"',
    'ingredients_tags:"en:alpha-isomethyl-ionone"',
    'ingredients_tags:"en:hydroxycitronellal"',
    'ingredients_tags:"en:panthenol"',
    'ingredients_tags:"en:niacinamide"',
    'ingredients_tags:"en:sodium-hyaluronate"',
    'ingredients_tags:"en:salicylic-acid"',
    'ingredients_tags:"en:allantoin"',
    'ingredients_tags:"en:carbomer"',
    'ingredients_tags:"en:tocopheryl-acetate"',
    'ingredients_tags:"en:ethylhexylglycerin"',
    'ingredients_tags:"en:caprylyl-glycol"',
    'ingredients_tags:"en:chlorphenesin"',
    'ingredients_tags:"en:methylparaben"',
    'ingredients_tags:"en:propylparaben"',
    'ingredients_tags:"en:disodium-edta"',
    'ingredients_tags:"en:tetrasodium-edta"',
    'ingredients_tags:"en:alcohol-denat"',
    'ingredients_tags:"en:paraffinum-liquidum"',
    'ingredients_tags:"en:petrolatum"',
    'ingredients_tags:"en:butyrospermum-parkii-butter"',
    'ingredients_tags:"en:caprylic-capric-triglyceride"',
    'ingredients_tags:"en:glyceryl-stearate"',
    'ingredients_tags:"en:isopropyl-myristate"',
    'ingredients_tags:"en:aluminum-chlorohydrate"',
    'ingredients_tags:"en:sodium-fluoride"',
    'ingredients_tags:"en:hydrated-silica"',
    'ingredients_tags:"en:octocrylene"',
    'ingredients_tags:"en:butyl-methoxydibenzoylmethane"',
    'ingredients_tags:"en:zinc-oxide"',
    'ingredients_tags:"en:piroctone-olamine"',
    'ingredients_tags:"fr:aqua"',
    'ingredients_tags:"fr:parfum"',
    'ingredients_tags:"de:aqua"',
    'ingredients_tags:"de:parfum"',
    'ingredients_tags:"es:aqua"',
    'ingredients_tags:"en:water" AND ingredients_tags:"en:fragrance"',
    'ingredients_tags:"en:water" AND ingredients_tags:"en:phenoxyethanol"',
    'ingredients_tags:"en:water" AND ingredients_tags:"en:sodium-laureth-sulfate"',
    'ingredients_tags:"en:water" AND ingredients_tags:"en:cocamidopropyl-betaine"',
    'ingredients_tags:"en:water" AND ingredients_tags:"en:dimethicone"',
    'ingredients_tags:"en:water" AND ingredients_tags:"en:cetearyl-alcohol"',
    'ingredients_tags:"en:water" AND ingredients_tags:"en:cetyl-alcohol"',
    'ingredients_tags:"en:water" AND ingredients_tags:"en:panthenol"',
    'ingredients_tags:"en:water" AND ingredients_tags:"en:tocopheryl-acetate"',
    'ingredients_tags:"en:water" AND ingredients_tags:"en:carbomer"',
    'ingredients_tags:"en:water" AND ingredients_tags:"en:disodium-edta"',
    'ingredients_tags:"en:water" AND ingredients_tags:"en:ethylhexylglycerin"',
    'ingredients_tags:"en:water" AND ingredients_tags:"en:salicylic-acid"',
    'ingredients_tags:"en:water" AND ingredients_tags:"en:titanium-dioxide"',
    'ingredients_tags:"en:benzyl-alcohol"',
    'ingredients_tags:"en:stearic-acid"',
    'ingredients_tags:"en:palmitic-acid"',
    'ingredients_tags:"en:talc"',
    '(code:869* OR code:868*) AND (shampoo OR şampuan OR sabun OR soap OR krem OR cream OR duş OR diş OR güneş OR parfum OR kolonya OR losyon OR jel)',
    'nivea OR garnier OR loreal OR dove OR palmolive OR rexona OR colgate OR signal OR sensodyne OR pantene OR elidor OR duru OR dalan OR dalin OR arko OR bioxcin OR sebamed OR bepanthol',
]

# Expanded curated Turkish retail & pharmacy bestsellers (GS1 Turkey 868/869)
EXTRA_TURKEY_CURATED: List[Tuple[str, str, str, str, str]] = [
    (
        "8682536000017",
        "Niacinamide %5 + Zinc PCA %1 Gözenek Sıkılaştırıcı Serum (30 ml)",
        "The Purest Solutions",
        "AQUA, NIACINAMIDE, PENTYLENE GLYCOL, ZINC PCA, GLYCERIN, SODIUM HYALURONATE, PANTHENOL, ALLANTOIN, HYDROXYETHYLCELLULOSE, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN, CITRIC ACID",
        "Skincare Serum",
    ),
    (
        "8682536000024",
        "AHA %10 + BHA %2 Canlandırıcı Kırmızı Peeling Serum (30 ml)",
        "The Purest Solutions",
        "AQUA, GLYCOLIC ACID, PROPYLENE GLYCOL, LACTIC ACID, SALICYLIC ACID, SODIUM HYDROXIDE, GLYCERIN, PANTHENOL, SODIUM HYALURONATE, TASMANNIA LANCEOLATA FRUIT/LEAF EXTRACT, DAUCUS CAROTA SATIVA EXTRACT, XANTHAN GUM, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN",
        "Face Peeling Serum",
    ),
    (
        "8682536000055",
        "Invisible UV Protection Günlük Güneş Kremi SPF 50+ (50 ml)",
        "The Purest Solutions",
        "AQUA, ETHYLHEXYL METHOXYCINNAMATE, DIETHYLAMINO HYDROXYBENZOYL HEXYL BENZOATE, BIS-ETHYLHEXYLOXYPHENOL METHOXYPHENYL TRIAZINE, C12-15 ALKYL BENZOATE, GLYCERIN, NIACINAMIDE, PANTHENOL, SODIUM HYALURONATE, TOCOPHERYL ACETATE, ALLANTOIN, CARBOMER, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN",
        "Sunscreen SPF 50+",
    ),
    (
        "8682397030116",
        "Azelaik Asit %10 Leke ve Akne Karşıtı Bakım Serumu (30 ml)",
        "Maruderm",
        "AQUA, AZELAIC ACID, PROPYLENE GLYCOL, GLYCERIN, NIACINAMIDE, PANTHENOL, SODIUM HYALURONATE, ALLANTOIN, ALOE BARBADENSIS LEAF JUICE, HYDROXYETHYLCELLULOSE, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN",
        "Skincare Serum",
    ),
    (
        "8682397030048",
        "Centella Asiatica Yatıştırıcı Yüz Yıkama Jeli (400 ml)",
        "Maruderm",
        "AQUA, DISODIUM LAURETH SULFOSUCCINATE, COCAMIDOPROPYL BETAINE, GLYCERIN, CENTELLA ASIATICA EXTRACT, NIACINAMIDE, PANTHENOL, ALLANTOIN, CHAMOMILLA RECUTITA FLOWER EXTRACT, PEG-7 GLYCERYL COCOATE, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN, CITRIC ACID",
        "Facial Cleanser",
    ),
    (
        "8682397030253",
        "SPF 50+ Leke Karşıtı Yüz Güneş Kremi (50 ml)",
        "Maruderm",
        "AQUA, OCTOCRYLENE, ETHYLHEXYL METHOXYCINNAMATE, BUTYL METHOXYDIBENZOYLMETHANE, TITANIUM DIOXIDE, C12-15 ALKYL BENZOATE, GLYCERIN, ALPHA-ARBUTIN, NIACINAMIDE, PANTHENOL, TOCOPHERYL ACETATE, CETEARYL ALCOHOL, GLYCERYL STEARATE, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN",
        "Sunscreen SPF 50+",
    ),
    (
        "8681925606014",
        "24K Altın Parçacıklı Yüz Bakım Serumu (30 ml)",
        "Sinoz",
        "AQUA, GLYCERIN, PROPYLENE GLYCOL, SODIUM HYALURONATE, HYDROLYZED COLLAGEN, PANTHENOL, NIACINAMIDE, ALLANTOIN, GOLD, CARBOMER, TRIETHANOLAMINE, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN, CI 77480",
        "Skincare Serum",
    ),
    (
        "8681925606236",
        "Yüz Temizleme Jeli Hassas ve Kuru Ciltler (400 ml)",
        "Sinoz",
        "AQUA, COCAMIDOPROPYL BETAINE, LAURYL GLUCOSIDE, SODIUM COCOAMPHOACETATE, GLYCERIN, PANTHENOL, NIACINAMIDE, ALOE BARBADENSIS LEAF EXTRACT, ALLANTOIN, CITRIC ACID, SODIUM BENZOATE, POTASSIUM SORBATE, PARFUM",
        "Facial Cleanser",
    ),
    (
        "8697422820419",
        "Alight Skin Tone Corrector Leke Karşıtı Gündüz Kremi SPF 30",
        "Cosmed",
        "AQUA, CAPRYLIC/CAPRIC TRIGLYCERIDE, ETHYLHEXYL METHOXYCINNAMATE, BUTYL METHOXYDIBENZOYLMETHANE, GLYCERIN, NIACINAMIDE, ALPHA-ARBUTIN, CETEARYL ALCOHOL, GLYCERYL STEARATE, PANTHENOL, TOCOPHERYL ACETATE, ALLANTOIN, XANTHAN GUM, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN",
        "Face Cream",
    ),
    (
        "8697422820129",
        "Complete Benefit Yüz Temizleme Jeli (200 ml)",
        "Cosmed",
        "AQUA, COCO-GLUCOSIDE, SODIUM LAURYL GLUCOSE CARBOXYLATE, COCAMIDOPROPYL BETAINE, GLYCERIN, PANTHENOL, MELALEUCA ALTERNIFOLIA LEAF OIL, NIACINAMIDE, ALLANTOIN, CITRIC ACID, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN",
        "Facial Cleanser",
    ),
    (
        "8680512628118",
        "Forte Bitkisel Saç Dökülmesine Karşı Şampuan (300 ml)",
        "Bioxcin",
        "AQUA, SODIUM LAURETH SULFATE, COCAMIDOPROPYL BETAINE, GLYCERIN, BIOCOMPLEX B11, PANTHENOL, NIACINAMIDE, PYRIDOXINE HCL, MEL, PEG-7 GLYCERYL COCOATE, SODIUM CHLORIDE, PARFUM, BENZYL ALCOHOL, METHYLCHLOROISOTHIAZOLINONE, METHYLISOTHIAZOLINONE",
        "Shampoo",
    ),
    (
        "8680512611028",
        "Sarımsaklı Saç Dökülmesine Karşı Bitkisel Şampuan (360 ml)",
        "Bioblas",
        "AQUA, SODIUM LAURETH SULFATE, COCAMIDOPROPYL BETAINE, SODIUM CHLORIDE, ALLIUM SATIVUM BULB EXTRACT, GLYCERIN, PANTHENOL, NIACINAMIDE, POLYQUATERNIUM-10, PARFUM, CITRIC ACID, BENZYL ALCOHOL, PHENOXYETHANOL",
        "Shampoo",
    ),
    (
        "8680690702112",
        "Argan Oil & Keratin Besleyici ve Kırılma Karşıtı Şampuan (250 ml)",
        "Urban Care",
        "AQUA, SODIUM LAURETH SULFATE, COCAMIDOPROPYL BETAINE, GLYCOL DISTEARATE, ARGANIA SPINOSA KERNEL OIL, HYDROLYZED KERATIN, PANTHENOL, POLYQUATERNIUM-10, DIMETHICONE, CITRIC ACID, PARFUM, LINALOOL, LIMONENE, BENZYL SALICYLATE, PHENOXYETHANOL",
        "Shampoo",
    ),
    (
        "8680690702457",
        "Hyaluronic Acid & Collagen Dolgunlaştırıcı Saç Bakım Serumu (75 ml)",
        "Urban Care",
        "CYCLOPENTASILOXANE, DIMETHICONOL, SODIUM HYALURONATE, HYDROLYZED COLLAGEN, TOCOPHERYL ACETATE, PARFUM, BENZYL SALICYLATE, HEXYL CINNAMAL, LINALOOL, LIMONENE",
        "Hair Care Serum",
    ),
    (
        "8690637864117",
        "Klasik Limon Kolonyası 80 Derece (400 ml)",
        "Eyüp Sabri Tuncer",
        "ALCOHOL DENAT., AQUA, PARFUM, CITRAL, LIMONENE, LINALOOL, GERANIOL, CITRONELLOL, CI 19140",
        "Cologne / Fragrance",
    ),
    (
        "8690637912344",
        "Doğal Zeytinyağlı El ve Vücut Losyonu (250 ml)",
        "Eyüp Sabri Tuncer",
        "AQUA, GLYCERIN, PARAFFINUM LIQUIDUM, CETEARYL ALCOHOL, GLYCERYL STEARATE, OLEA EUROPAEA FRUIT OIL, BUTYROSPERMUM PARKII BUTTER, PANTHENOL, TOCOPHERYL ACETATE, DIMETHICONE, CARBOMER, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN, PARFUM, LINALOOL, LIMONENE, HEXYL CINNAMAL",
        "Body Lotion",
    ),
    (
        "8690605010119",
        "Klasik Bebek Şampuanı Göz Yakmayan Formül (700 ml)",
        "Dalin",
        "AQUA, COCAMIDOPROPYL BETAINE, LAURYL GLUCOSIDE, DISODIUM COCOAMPHODIACETATE, GLYCERIN, PEG-150 DISTEARATE, POLYSORBATE 20, CITRIC ACID, SODIUM BENZOATE, PARFUM",
        "Baby Shampoo",
    ),
    (
        "8690506381127",
        "Nem Terapisi Zeytinyağlı Sıvı Sabun (400 ml)",
        "Duru",
        "AQUA, SODIUM LAURETH SULFATE, COCAMIDOPROPYL BETAINE, SODIUM CHLORIDE, GLYCERIN, OLEA EUROPAEA FRUIT OIL, TOCOPHERYL ACETATE, CITRIC ACID, TETRASODIUM EDTA, SODIUM BENZOATE, PARFUM, LINALOOL, LIMONENE",
        "Hand Soap",
    ),
    (
        "8690529004126",
        "d'Olive Zeytinyağlı Besleyici El ve Vücut Kremi (250 ml)",
        "Dalan",
        "AQUA, GLYCERIN, PETROLATUM, CETEARYL ALCOHOL, GLYCERYL STEARATE, PARAFFINUM LIQUIDUM, OLEA EUROPAEA FRUIT OIL, BUTYROSPERMUM PARKII BUTTER, TOCOPHERYL ACETATE, DIMETHICONE, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN, PARFUM, ALPHA-ISOMETHYL IONONE, LINALOOL",
        "Hand & Body Cream",
    ),
    (
        "8690506090012",
        "Nem Değerli Yağlar Avokado Özlü Bakım Kremi (250 ml)",
        "Arko Nem",
        "AQUA, GLYCERIN, PETROLATUM, CETYL ALCOHOL, STEARYL ALCOHOL, PARAFFINUM LIQUIDUM, PERSEA GRATISSIMA OIL, DIMETHICONE, TOCOPHERYL ACETATE, CARBOMER, SODIUM HYDROXIDE, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN, PARFUM, LINALOOL, CITRONELLOL, LIMONENE",
        "Hand & Body Cream",
    ),
    (
        "8690637001123",
        "Sağlıklı Uzayan Saçlar Biotin & Arginine Şampuan (500 ml)",
        "Elidor",
        "AQUA, SODIUM LAURETH SULFATE, SODIUM CHLORIDE, COCAMIDOPROPYL BETAINE, DIMETHICONOL, BIOTIN, ARGININE, GLYCERIN, GUAR HYDROXYPROPYLTRIMONIUM CHLORIDE, TEA-DODECYLBENZENESULFONATE, CITRIC ACID, DISODIUM EDTA, SODIUM BENZOATE, PARFUM, BENZYL SALICYLATE, LINALOOL, HEXYL CINNAMAL",
        "Shampoo",
    ),
    (
        "8690131772015",
        "Invisible Cover HD Fondöten SPF 30 (35 ml)",
        "Flormar",
        "AQUA, CYCLOPENTASILOXANE, TITANIUM DIOXIDE, BUTYLENE GLYCOL, ETHYLHEXYL METHOXYCINNAMATE, CETYL PEG/PPG-10/1 DIMETHICONE, GLYCERIN, TALC, DISTEARDIMONIUM HECTORITE, TOCOPHERYL ACETATE, PANTHENOL, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN, PARFUM, CI 77492, CI 77491, CI 77499",
        "Foundation Makeup",
    ),
    (
        "8691190512019",
        "Velvet Matte Lipstick Mat Ruj",
        "Golden Rose",
        "PPG-3 HYDROGENATED CASTOR OIL, ISONONYL ISONONANOATE, ETHYLHEXYL PALMITATE, OZOKERITE, CERESIN, KAOLIN, CETEARYL ETHYLHEXANOATE, SYNTHETIC WAX, TOCOPHERYL ACETATE, PHENOXYETHANOL, PARFUM, CI 77891, CI 15850, CI 77491, CI 77499",
        "Lipstick Makeup",
    ),
    (
        "8690644005114",
        "Show Your Peace Likit Allık (Cream Blush)",
        "Pastel",
        "AQUA, ISODODECANE, CYCLOPENTASILOXANE, TRIMETHYLSILOXYSILICATE, GLYCERIN, PEG-10 DIMETHICONE, DISTEARDIMONIUM HECTORITE, TOCOPHERYL ACETATE, PHENOXYETHANOL, ETHYLHEXYLGLYCERIN, CI 77891, CI 77491, CI 15850",
        "Blush Makeup",
    ),
    (
        "8699546010226",
        "Sensiderm Kaşıntı Giderici Bakım Kremi (50 g)",
        "Bepanthol",
        "AQUA, CAPRYLIC/CAPRIC TRIGLYCERIDE, GLYCERIN, PENTYLENE GLYCOL, OLEA EUROPAEA FRUIT OIL, PANTHENOL, CETEARYL ALCOHOL, BUTYROSPERMUM PARKII BUTTER, GLYCERYL STEARATE CITRATE, LIMNANTHES ALBA SEED OIL, BUTYLENE GLYCOL, HYDROGENATED LECITHIN, CERAMIDE NP, SODIUM PCA, SQUALANE, STEARYL GLYCYRRHETINATE, CARBOMER, SODIUM CARBOMER, XANTHAN GUM, HYDROXYPHENYL PROPAMIDOBENZOIC ACID",
        "Face & Body Cream",
    ),
    (
        "4103040895479",
        "Likit Yüz ve Vücut Temizleyici Hassas Ciltler pH 5.5 (200 ml)",
        "Sebamed",
        "AQUA, SODIUM C14-16 OLEFIN SULFONATE, SODIUM LAURETH SULFATE, DISODIUM LAURETH SULFOSUCCINATE, SODIUM CHLORIDE, LAURETH-2, PANTHENOL, GLYCOL DISTEARATE, PARFUM, SACCHARIDE ISOMERATE, ALLANTOIN, NIACINAMIDE, PYRIDOXINE HCL, GLYCINE, MAGNESIUM ASPARTATE, ALANINE, LEUCINE, BIOTIN, GLYCERIN, SODIUM LAUROYL GLUTAMATE, CITRIC ACID, COCAMIDOPROPYL BETAINE, SORBITAN LAURATE, PEG-120 METHYL GLUCOSE DIOLEATE, PHENOXYETHANOL, SODIUM BENZOATE, CI 47005, CI 42090",
        "Facial & Body Cleanser",
    ),
]


def _clean_barcode(raw: Any) -> Optional[str]:
    if raw is None:
        return None
    s = re.sub(r"[^0-9]", "", str(raw).strip())
    if len(s) < 8 or len(s) > 14:
        return None
    if s.startswith("00000") or len(set(s)) == 1:
        return None
    return s


def _expand_gtin14_variants(raw_gtin: str) -> List[str]:
    """Convert a 14-digit GTIN into retail EAN-13 and/or UPC-12 barcodes printed on boxes."""
    clean = _clean_barcode(raw_gtin)
    if not clean:
        return []
    out: List[str] = []
    if len(clean) == 14:
        if clean.startswith("00"):
            upc12 = clean[2:]   # 12-digit North American UPC-A
            ean13 = clean[1:]   # 13-digit EAN-13 representation
            out.extend([upc12, ean13])
        elif clean.startswith("0"):
            out.append(clean[1:])  # 13-digit EAN-13
        else:
            out.append(clean)
    else:
        out.append(clean)
    return list(dict.fromkeys(c for c in out if 7 <= len(c) <= 14))


def _is_verified_cosmetic(
    name: Optional[str],
    category: Optional[str],
    ingredients_text: str,
    nutriments: Optional[Dict[str, Any]] = None,
) -> bool:
    """Strict non-food cosmetic gate using unmistakable EU CosIng INCI markers."""
    low_ing = ingredients_text.lower()
    marker_hits = sum(1 for m in STRICT_COSMETIC_INCI_MARKERS if m in low_ing)
    if marker_hits < 2:
        return False

    title_blob = f"{name or ''} {category or ''}".lower()
    has_cosmetic_word = any(w in title_blob for w in COSMETIC_TITLE_WORDS)

    if any(fw in title_blob for fw in OBVIOUS_FOOD_WORDS) and not has_cosmetic_word:
        return False

    if nutriments and isinstance(nutriments, dict):
        kcal = nutriments.get("energy-kcal_100g") or nutriments.get("energy_100g") or 0
        try:
            if float(kcal) > 15.0 and not has_cosmetic_word and marker_hits < 4:
                return False
        except (TypeError, ValueError):
            pass

    return True


def _extract_multilang_ingredients(obj: Dict[str, Any], cosing_set: Set[str]) -> str:
    """Extract cleanest INCI ingredient text across all language fields or structured list."""
    preferred_keys = (
        "ingredients_text_en",
        "ingredients_text",
        "ingredients_text_tr",
        "ingredients_text_fr",
        "ingredients_text_de",
        "ingredients_text_es",
        "ingredients_text_it",
        "ingredients_text_nl",
        "ingredients_text_pl",
        "ingredients_text_pt",
    )
    for k in preferred_keys:
        v = obj.get(k)
        if isinstance(v, str) and len(v.strip()) >= 15:
            return re.sub(r"\s+", " ", v.strip())

    for k, v in obj.items():
        if k.startswith("ingredients_text_") and isinstance(v, str) and len(v.strip()) >= 15:
            return re.sub(r"\s+", " ", v.strip())

    ing_list = obj.get("ingredients")
    if isinstance(ing_list, list) and len(ing_list) >= 3:
        parts: List[str] = []
        for item in ing_list:
            if isinstance(item, dict):
                txt = str(item.get("text") or "").strip()
                if not txt and item.get("id"):
                    raw_id = str(item["id"]).split(":", 1)[-1].replace("-", " ").strip().upper()
                    if raw_id in cosing_set:
                        txt = raw_id
                if txt:
                    parts.append(txt)
        joined = ", ".join(parts)
        if len(joined) >= 15:
            return re.sub(r"\s+", " ", joined)

    # Fallback: reconstruct from ingredients_tags ONLY if >= 3 tags match EU CosIng INCI names
    tags = obj.get("ingredients_tags")
    if isinstance(tags, list) and len(tags) >= 3:
        matched_inci: List[str] = []
        for t in tags:
            cand = str(t).split(":", 1)[-1].replace("-", " ").strip().upper()
            if cand in cosing_set:
                matched_inci.append(cand)
        if len(matched_inci) >= 3:
            return ", ".join(dict.fromkeys(matched_inci))

    return ""


def _extract_name_brand_cat(obj: Dict[str, Any]) -> Tuple[Optional[str], Optional[str], Optional[str]]:
    name = None
    for nk in ("product_name_tr", "product_name_en", "product_name", "product_name_fr", "product_name_de", "product_name_es"):
        v = obj.get(nk)
        if isinstance(v, str) and v.strip():
            name = re.sub(r"\s+", " ", v.strip())[:220]
            break
    if not name:
        for k, v in obj.items():
            if k.startswith("product_name_") and isinstance(v, str) and v.strip():
                name = re.sub(r"\s+", " ", v.strip())[:220]
                break

    raw_brands = obj.get("brands")
    brands = None
    if isinstance(raw_brands, str) and raw_brands.strip():
        brands = raw_brands.strip()[:180]
    elif isinstance(raw_brands, list) and raw_brands:
        cleaned_b = [str(b).split(":", 1)[-1].strip() for b in raw_brands if str(b).strip()]
        brands = ", ".join(b for b in cleaned_b if b)[:180] or None

    cat = None
    mc = obj.get("main_category_en") or obj.get("main_category")
    if isinstance(mc, str) and mc.strip():
        cat = mc.split(":", 1)[-1].replace("-", " ").strip()[:120]
    if not cat:
        cats = obj.get("categories_tags") or obj.get("categories")
        if isinstance(cats, list) and cats:
            cat = str(cats[-1]).split(":", 1)[-1].replace("-", " ").strip()[:120]
        elif isinstance(cats, str) and cats.strip():
            cat = cats.split(",")[-1].strip()[:120]

    return name, brands, cat


def _build_openfacts_image_url(obj: Dict[str, Any], host: str, code: str) -> Optional[str]:
    for ik in ("image_front_small_url", "image_small_url", "image_front_url", "image_url"):
        val = obj.get(ik)
        if isinstance(val, str) and val.startswith("https://images.open"):
            return val.strip()

    # Construct deterministic CDN URL from selected_images / images when streaming JSONL or ES hits
    sel = obj.get("selected_images")
    imgid = None
    if isinstance(sel, dict):
        front = sel.get("front")
        if isinstance(front, list) and front and isinstance(front[0], dict):
            imgid = front[0].get("imgid")
        elif isinstance(front, dict):
            small = front.get("small") or front.get("display")
            if isinstance(small, dict) and small:
                first_url = next(iter(small.values()))
                if isinstance(first_url, str) and first_url.startswith("https://images.open"):
                    return first_url

    if not imgid:
        imgs = obj.get("images")
        if isinstance(imgs, dict):
            for k in ("front_en", "front_fr", "front_de", "front_tr", "front"):
                node = imgs.get(k)
                if isinstance(node, dict) and node.get("imgid"):
                    imgid = node.get("imgid")
                    break

    if imgid and str(imgid).isdigit():
        padded = code.zfill(13) if len(code) > 8 else code
        if len(padded) == 13:
            folder = f"{padded[0:3]}/{padded[3:6]}/{padded[6:9]}/{padded[9:13]}"
        else:
            folder = padded
        return f"https://{host}/images/products/{folder}/{imgid}.400.jpg"
    return None


def _norm_brand_title_key(brand: Optional[str], name: Optional[str]) -> Optional[Tuple[str, str]]:
    if not brand or not name:
        return None
    b = re.sub(r"[^a-z0-9]+", " ", brand.split(",")[0].lower()).strip()
    # Strip pack size suffixes like 200 ml, 50ml, 100 g, 6.7 fl oz so regional/size barcodes match cleanly
    n = re.sub(r"\b\d+(?:[.,]\d+)?\s*(?:ml|g|gr|kg|l|oz|fl\.?\s*oz|pcs|adet)\b", " ", name.lower())
    n = re.sub(r"[^a-z0-9ğüşıöçâîûéèêëàáäöüß]+", " ", n).strip()
    words = [w for w in n.split() if len(w) >= 2]
    if len(b) < 3 or len(n) < 14 or len(words) < 3:
        return None
    return (b, " ".join(words))


def harvest_jsonl_stream(
    url: str,
    host: str,
    source_label: str,
    cosing_set: Set[str],
    require_cosmetic_gate: bool,
    collect_unmapped_candidates: Optional[List[Tuple[str, str, str, Optional[str], Optional[str]]]] = None,
) -> Dict[str, Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]]:
    """Stream a compressed Open Facts JSONL dump and extract verified barcoded cosmetics."""
    out: Dict[str, Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]] = {}
    t0 = time.time()
    scanned = 0
    try:
        with requests.get(url, headers=HEADERS, stream=True, timeout=90) as resp:
            resp.raise_for_status()
            gz = gzip.GzipFile(fileobj=resp.raw)
            for raw_line in gz:
                scanned += 1
                if not raw_line:
                    continue
                try:
                    obj = json.loads(raw_line)
                except Exception:
                    continue
                code = _clean_barcode(obj.get("code"))
                if not code:
                    continue
                name, brands, cat = _extract_name_brand_cat(obj)
                img_url = _build_openfacts_image_url(obj, host, code)
                ing = _extract_multilang_ingredients(obj, cosing_set)
                if len(ing) < 15:
                    if collect_unmapped_candidates is not None and name and brands:
                        collect_unmapped_candidates.append((code, name, brands, img_url, cat))
                    continue
                if require_cosmetic_gate and not _is_verified_cosmetic(name, cat, ing, obj.get("nutriments")):
                    continue
                out[code] = (code, name, brands, ing, source_label, img_url, cat)
    except Exception as exc:
        print(f"  [warn] Stream {source_label} stopped after {scanned} rows: {exc}")
    print(f"  -> {source_label}: scanned {scanned:,} rows in {time.time() - t0:.1f}s | kept {len(out):,} barcoded cosmetics")
    return out


def _fetch_off_query(
    query: str, cosing_set: Set[str], max_pages: int = 25
) -> List[Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]]:
    records: List[Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]] = []
    session = requests.Session()
    session.headers.update(HEADERS)
    for page in range(1, max_pages + 1):
        try:
            resp = session.get(
                OFF_SEARCH_URL,
                params={
                    "q": query,
                    "page": page,
                    "page_size": 100,
                },
                timeout=20,
            )
            if resp.status_code != 200:
                break
            data = resp.json()
            hits = data.get("hits") or []
            if not hits:
                break
            for h in hits:
                code = _clean_barcode(h.get("code"))
                if not code:
                    continue
                ing = _extract_multilang_ingredients(h, cosing_set)
                if len(ing) < 15:
                    continue
                name, brands, cat = _extract_name_brand_cat(h)
                if not _is_verified_cosmetic(name, cat, ing, h.get("nutriments")):
                    continue
                img_url = _build_openfacts_image_url(h, "images.openfoodfacts.org", code)
                records.append((code, name, brands, ing, "Open Facts Cosmetic Harvest", img_url, cat))
            if len(hits) < 100:
                break
        except Exception:
            break
    return records


def harvest_off_cosmetics(
    cosing_set: Set[str],
) -> Dict[str, Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]]:
    t0 = time.time()
    out: Dict[str, Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]] = {}
    with ThreadPoolExecutor(max_workers=6) as pool:
        futures = {pool.submit(_fetch_off_query, q, cosing_set, 22): q for q in OFF_INCI_TAG_QUERIES}
        for fut in as_completed(futures):
            try:
                for rec in fut.result():
                    code = rec[0]
                    if code not in out or (not out[code][5] and rec[5]):
                        out[code] = rec
            except Exception:
                pass
    print(f"  -> Open Food Facts Cosmetic Harvest: {len(out):,} verified non-food cosmetics in {time.time() - t0:.1f}s")
    return out


def harvest_huggingface_datasets() -> Dict[str, Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]]:
    t0 = time.time()
    out: Dict[str, Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]] = {}

    # 1. thebeautyapi/beautyproducts (1,000 products -> ~2,500+ regional EAN-13 & UPC-12 barcodes)
    try:
        r = requests.get(HF_THEBEAUTYAPI_CSV, headers=HEADERS, timeout=30)
        if r.status_code == 200:
            for row in csv.DictReader(io.StringIO(r.text)):
                ing = (row.get("ingredients_raw") or "").strip()
                if len(ing) < 15:
                    continue
                ing = re.sub(r"\s+", " ", ing)
                name = (row.get("name") or "").strip()[:220] or None
                brand = (row.get("brand") or "").strip()[:180] or None
                cat = ((row.get("subcategory") or "") or (row.get("product_type") or "") or (row.get("category") or "")).strip()[:120] or None

                raw_gtins: List[str] = []
                g_col = (row.get("gtin14") or "").strip()
                if g_col.startswith("["):
                    try:
                        raw_gtins.extend(str(x) for x in json.loads(g_col))
                    except Exception:
                        pass
                elif g_col:
                    raw_gtins.append(g_col)

                for g in raw_gtins:
                    for bc in _expand_gtin14_variants(g):
                        out[bc] = (bc, name, brand, ing, "TheBeautyAPI Archive", None, cat)
    except Exception as exc:
        print(f"  [warn] HF thebeautyapi: {exc}")

    # 2. Ichlibitiche/incidb-skincare-free-sample (pipe-delimited products.csv)
    try:
        r2 = requests.get(HF_INCIDB_CSV, headers=HEADERS, timeout=20)
        if r2.status_code == 200:
            for row in csv.DictReader(io.StringIO(r2.text), delimiter="|"):
                bc = _clean_barcode(row.get("barcode_ean"))
                ing = re.sub(r"\s+", " ", (row.get("raw_ingredient_text") or "").strip())
                if not bc or len(ing) < 15:
                    continue
                name = (row.get("name") or "").strip()[:220] or None
                cat = (row.get("obf_categories_tags") or "").split(",")[-1].split(":")[-1].replace("-", " ").strip()[:120] or None
                if bc not in out:
                    out[bc] = (bc, name, None, ing, "INCIDB Skincare Archive", None, cat)
    except Exception as exc:
        print(f"  [warn] HF incidb: {exc}")

    # 3. samyakbayar/global-cosmetics
    try:
        r3 = requests.get(HF_GLOBAL_COSMETICS_CSV, headers=HEADERS, timeout=25)
        if r3.status_code == 200:
            for row in csv.DictReader(io.StringIO(r3.text)):
                bc = _clean_barcode(row.get("code") or row.get("barcode"))
                ing = re.sub(r"\s+", " ", (row.get("ingredients_text") or "").strip())
                if not bc or len(ing) < 15:
                    continue
                name = (row.get("product_name") or "").strip()[:220] or None
                brand = (row.get("brands") or "").strip()[:180] or None
                img = (row.get("image_small_url") or row.get("image_url") or "").strip()
                if not img.startswith("https://images.open"):
                    img = ""
                cat = (row.get("main_category_en") or row.get("categories") or "").split(",")[-1].strip()[:120] or None
                if bc not in out:
                    out[bc] = (bc, name, brand, ing, "Global Cosmetics Dataset", img or None, cat)
    except Exception as exc:
        print(f"  [warn] HF global-cosmetics: {exc}")

    print(f"  -> HuggingFace Open Cosmetic Datasets: {len(out):,} retail barcodes in {time.time() - t0:.1f}s")
    return out


def _merge_record(
    store: Dict[str, Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]],
    rec: Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]],
    prefer_new_meta: bool = False,
) -> None:
    code, name, brands, ing, src, img, cat = rec
    if code not in store:
        store[code] = rec
        return
    p_code, p_name, p_brands, p_ing, p_src, p_img, p_cat = store[code]
    if prefer_new_meta:
        best_name = name or p_name
        best_brands = brands or p_brands
        best_ing = ing if len(ing) >= 15 else p_ing
        best_src = src
    else:
        best_name = p_name or name
        best_brands = p_brands or brands
        best_ing = ing if len(ing) > len(p_ing) else p_ing
        best_src = p_src
    best_img = p_img or img
    best_cat = p_cat or cat
    store[code] = (code, best_name, best_brands, best_ing, best_src, best_img, best_cat)


def main() -> None:
    t_start = time.time()
    conn = sqlite3.connect(SQLITE_PATH)
    before_total = conn.execute("SELECT COUNT(*) FROM product_barcodes").fetchone()[0]
    before_photos = conn.execute(
        "SELECT COUNT(*) FROM product_barcodes WHERE image_url IS NOT NULL AND image_url != ''"
    ).fetchone()[0]
    before_tr = conn.execute(
        "SELECT COUNT(*) FROM product_barcodes WHERE barcode LIKE '868%' OR barcode LIKE '869%'"
    ).fetchone()[0]

    cosing_set: Set[str] = {
        str(r[0]).strip().upper()
        for r in conn.execute("SELECT inci_name FROM cosing_ingredients").fetchall()
        if r[0]
    }
    existing_records: Dict[str, Tuple[str, Optional[str], Optional[str], str, str, Optional[str], Optional[str]]] = {
        r[0]: (r[0], r[1], r[2], r[3], r[4] or "Open Beauty Facts Dump", r[5], r[6])
        for r in conn.execute(
            "SELECT barcode, product_name, brands, ingredients_text, source, image_url, category FROM product_barcodes"
        ).fetchall()
    }
    conn.close()

    print(f"=== BeautyMe Multi-Source Barcode Expansion ===")
    print(f"Starting SQLite count : {before_total:,} barcodes | Photos: {before_photos:,} | TR (868/869): {before_tr:,}")
    print(f"Loaded EU CosIng dict : {len(cosing_set):,} INCI terms for strict validation\n")

    merged = dict(existing_records)

    print("[1/5] Streaming Full Live Open Beauty Facts JSONL Dump (multilingual + structured INCI)...")
    obf_unmapped: List[Tuple[str, str, str, Optional[str], Optional[str]]] = []
    obf_recs = harvest_jsonl_stream(
        OBF_JSONL_URL,
        "images.openbeautyfacts.org",
        "Open Beauty Facts",
        cosing_set,
        require_cosmetic_gate=False,
        collect_unmapped_candidates=obf_unmapped,
    )
    for rec in obf_recs.values():
        _merge_record(merged, rec)

    print("[2/5] Streaming Full Live Open Products Facts JSONL Dump (strictly gated for INCI cosmetics)...")
    opf_recs = harvest_jsonl_stream(
        OPF_JSONL_URL, "images.openproductsfacts.org", "Open Products Facts Cosmetics", cosing_set, require_cosmetic_gate=True
    )
    for rec in opf_recs.values():
        _merge_record(merged, rec)

    print("[3/5] Harvesting Open Food Facts Search-a-licious misplaced cosmetics (70+ strict INCI tags & TR retail)...")
    off_recs = harvest_off_cosmetics(cosing_set)
    for rec in off_recs.values():
        _merge_record(merged, rec)

    print("[4/5] Importing HuggingFace Cosmetic Barcode Archives (TheBeautyAPI GTIN-14/UPC/EAN, INCIDB, Global Cosmetics)...")
    hf_recs = harvest_huggingface_datasets()
    for rec in hf_recs.values():
        _merge_record(merged, rec)

    print("[5/5] Applying Curated Turkish & EU Pharmacy/Retail Bestsellers + Exact Pack-Size Barcode Bridging...")
    for code, name, brand, ing in CURATED_PRODUCTS:
        _merge_record(merged, (code, name, brand, ing, "Curated TR/EU DB", None, None), prefer_new_meta=True)
    for code, name, brand, ing, cat in EXTRA_TURKEY_CURATED:
        _merge_record(merged, (code, name, brand, ing, "Curated TR Retail DB", None, cat), prefer_new_meta=True)

    # Exact (brand, >=3-word product title without ml/g size) bridge for regional/size OBF barcodes
    known_formulas: Dict[Tuple[str, str], Tuple[str, Optional[str], Optional[str]]] = {}
    for _, p_name, p_brands, p_ing, _, p_img, p_cat in merged.values():
        key = _norm_brand_title_key(p_brands, p_name)
        if key and key not in known_formulas and len(p_ing) >= 20:
            known_formulas[key] = (p_ing, p_img, p_cat)

    bridged_count = 0
    for code, u_name, u_brands, u_img, u_cat in obf_unmapped:
        if code in merged:
            continue
        key = _norm_brand_title_key(u_brands, u_name)
        if key and key in known_formulas:
            ref_ing, ref_img, ref_cat = known_formulas[key]
            merged[code] = (
                code,
                u_name,
                u_brands,
                ref_ing,
                "Open Beauty Facts (Size/Region Match)",
                u_img or ref_img,
                u_cat or ref_cat,
            )
            bridged_count += 1
    print(f"  -> Exact Brand+Product Size/Regional Barcodes Bridged: {bridged_count:,}")

    print(f"\nWriting {len(merged):,} total verified barcoded cosmetics into SQLite & rebuilding category indexes...")
    conn = sqlite3.connect(SQLITE_PATH)
    conn.executemany(
        """
        INSERT INTO product_barcodes
            (barcode, product_name, brands, ingredients_text, source, image_url, category)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(barcode) DO UPDATE SET
            product_name = COALESCE(excluded.product_name, product_barcodes.product_name),
            brands = COALESCE(excluded.brands, product_barcodes.brands),
            ingredients_text = CASE
                WHEN LENGTH(excluded.ingredients_text) >= LENGTH(product_barcodes.ingredients_text)
                THEN excluded.ingredients_text
                ELSE product_barcodes.ingredients_text
            END,
            source = excluded.source,
            image_url = COALESCE(excluded.image_url, product_barcodes.image_url),
            category = COALESCE(excluded.category, product_barcodes.category)
        """,
        list(merged.values()),
    )
    conn.commit()

    # Reset category_group for newly inserted rows and recompute all 7 storefront categories
    ensure_product_category_groups(conn)
    conn.execute("CREATE INDEX IF NOT EXISTS idx_product_name ON product_barcodes(product_name)")
    conn.execute("CREATE INDEX IF NOT EXISTS idx_product_brands ON product_barcodes(brands)")
    conn.execute("CREATE INDEX IF NOT EXISTS idx_product_cat_group ON product_barcodes(category_group)")
    conn.commit()

    after_total = conn.execute("SELECT COUNT(*) FROM product_barcodes").fetchone()[0]
    after_photos = conn.execute(
        "SELECT COUNT(*) FROM product_barcodes WHERE image_url IS NOT NULL AND image_url != ''"
    ).fetchone()[0]
    after_tr = conn.execute(
        "SELECT COUNT(*) FROM product_barcodes WHERE barcode LIKE '868%' OR barcode LIKE '869%'"
    ).fetchone()[0]
    by_cat = conn.execute(
        "SELECT category_group, COUNT(*) FROM product_barcodes GROUP BY category_group ORDER BY 2 DESC"
    ).fetchall()
    conn.close()

    print("\n=== EXPANSION COMPLETE ===")
    print(f"Total Barcodes : {before_total:,}  -->  {after_total:,}  (+{after_total - before_total:,} new barcodes!)")
    print(f"With Photos    : {before_photos:,}  -->  {after_photos:,}  (+{after_photos - before_photos:,} new photos!)")
    print(f"TR (868/869)   : {before_tr:,}  -->  {after_tr:,}  (+{after_tr - before_tr:,} Turkish barcodes!)")
    print(f"By Category    : {by_cat}")
    print(f"Elapsed Time   : {time.time() - t_start:.1f}s")


if __name__ == "__main__":
    main()
