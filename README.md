# BeautyMe — Explainable Machine Learning for Risk Assessment of Cosmetic Ingredients

**BeautyMe** is an end-to-end decision support system that predicts potential toxicity-related biological activities of chemical ingredients found on cosmetic and personal care product labels using their molecular structures (SMILES). It pairs transparent, feature-level justifications via **Explainable AI (SHAP)** and **Applicability Domain (AD)** reliability boundaries with **personal skin & allergy compatibility screening**, a **30,120-product catalog**, **barcode & OCR label scanning**, **side-by-side product comparison**, and **Android + iOS/Web PWA** access.

> **Important Scientific and Legal Disclaimer:** This system is strictly intended for informational and academic research purposes. Model predictions are derived from *in vitro* cellular assay data (Tox21); they do not constitute definitive proof of safety or hazard for finished cosmetic products, do not account for formulation or concentration effects, and do not replace medical advice or regulatory safety assessments.

---

## 1. Key Features & Technology Stack

* **Cheminformatics & ML/XAI:** Python, RDKit (2D descriptors, Morgan ECFP4 fingerprints, 2D structure PNG rendering), Pandas, NumPy, Scikit-learn, XGBoost, SHAP, Imbalanced-learn.
* **Backend REST API & Security:** FastAPI (`v1.1.0`, 29 endpoints), Uvicorn, Pydantic, SQLite (CosIng + Open Beauty Facts + User Auth/Profiles/History/Favorites), RapidOCR (ONNX Runtime) + CLAHE label enhancement, `SecurityMiddleware` (per-IP sliding-window rate limiting, 6 MB payload cap, optional `X-App-Key`, SSRF-safe image proxy, `BEAUTYME_PUBLIC_MODE=1` docs hiding).
* **Cross-Platform Client (Android + Web / iOS Safari PWA):** Flutter (Dart), Material 3, Provider state management, **EN | TR** bilingual interface, **Dual Theme** (Soft Powder Pink Light Mode & Velvet Midnight Navy Dark Mode), on-device ML Kit OCR (Android) + server-side RapidOCR fallback (Web/iOS), live camera barcode scanner (`mobile_scanner`), custom interactive SHAP charts and formulation infographics.
* **Data Sources:** MoleculeNet Tox21 (`7,831` raw compounds across 12 endpoints; `7,583` after RDKit standardization), European Commission CosIng Database (`24,074` INCI entries), PubChem SMILES mapping, Open Beauty Facts / Open Products Facts / Open Food Facts cosmetic harvest (`30,120` products / `21,217` photographed catalog items).

---

## 2. Repository Structure

```text
BeautyMe/
├── README.md                          # Project overview and quick start guide
├── start_backend.bat                  # Local FastAPI server launcher (LAN 0.0.0.0:8000)
├── start_emulator.bat                 # Android emulator launcher
├── start_mobile.bat                   # Flutter run launcher for emulator
├── start_phone.bat                    # Flutter run launcher for physical Android device
├── start_public_tunnel.bat            # Public HTTPS launcher (127.0.0.1 + Cloudflare Tunnel)
├── build_web_pwa.bat                  # Build Flutter Web release & sync to backend/web_dist
├── docs/                              # Architecture, ML, API, UI, and Deployment documentation
│   ├── ARCHITECTURE.md                # Layered architecture, security, and data-flow diagrams
│   ├── ML_PIPELINE.md                 # Tox21 pipeline, benchmark results, SHAP stability & AD
│   ├── API_SPEC.md                    # Complete FastAPI v1.1.0 endpoint & error contract
│   ├── MOBILE_APP_DESIGN.md           # Flutter Hub UX, themes, screens, and Web PWA design
│   └── PUBLIC_DEPLOY.md               # Free public HTTPS deployment (Cloudflare & HF Spaces)
├── backend/                           # Python ML/XAI pipeline, SQLite DB, and FastAPI server
│   ├── Dockerfile                     # Container image for Hugging Face Spaces / cloud deploy
│   ├── requirements.txt               # Python dependencies
│   ├── data/
│   │   ├── raw/                       # Raw tox21.csv and CosIng exports
│   │   └── processed/                 # Standardized datasets & cosing_dictionary.sqlite
│   ├── models/                        # 12 serialized .joblib models, fingerprints, metrics JSON
│   ├── web_dist/                      # Compiled Flutter Web / iOS Safari PWA served at '/'
│   ├── src/
│   │   ├── prepare_data.py            # RDKit standardization and feature extraction
│   │   ├── preprocessing.py           # Variance/collinearity filtering, median imputation, scaling
│   │   ├── splitting.py               # 5-seed Bemis-Murcko scaffold splitting
│   │   ├── train_models.py            # LR, RF, XGBoost training & imbalance benchmarks
│   │   ├── explainability.py          # SHAP computation, stability analysis, Tanimoto AD
│   │   ├── map_cosing.py              # CosIng - PubChem Canonical SMILES mapping
│   │   ├── seed_barcodes.py           # Open Beauty Facts barcode, photo & category seeding
│   │   ├── ocr_matcher.py             # Fuzzy INCI parser & 24k CosIng token normalizer
│   │   ├── personalization.py         # Skin type, allergy, free-from & compatibility scoring
│   │   ├── user_service.py            # Auth (PBKDF2-SHA256), profiles, history, favorites, catalog
│   │   └── security.py                # Rate limiter, payload cap, X-App-Key, HTTP headers
│   ├── api/
│   │   ├── main.py                    # FastAPI application, 29 REST routes & static PWA mount
│   │   └── schemas.py                 # Pydantic request/response contracts
│   └── tests/
│       └── test_api.py                # End-to-end ASGI integration & security test suite
└── mobile_app/                        # Flutter application (Android + Web / iOS Safari PWA)
    ├── web/                           # PWA manifest.json, iOS Safari meta tags & splash screen
    ├── lib/
    │   ├── main.dart                  # Entry point, dual theme & language providers
    │   ├── core/                      # api_constants.dart, app_strings.dart, app_theme.dart
    │   ├── models/                    # Analysis, ingredient, prediction, user & catalog DTOs
    │   ├── providers/                 # analysis_provider.dart, auth_provider.dart
    │   ├── services/                  # api_service.dart, platform-split ocr_service.dart
    │   ├── screens/                   # Hub, input, catalog, favorites, compare, results, auth, profile, settings
    │   └── widgets/                   # SHAP bar chart, domain warning, infographics, personal summary
    └── test/
        └── widget_test.dart           # Widget & OCR cleaning unit tests
```

---

## 3. Quick Start

### 3.0. First Run: Build the Datasets & SQLite Database

`backend/data/` is intentionally **not** version-controlled: it holds the raw third-party corpora and a live SQLite database with real user accounts. A fresh clone therefore ships the trained models but no database, and the API will report `degraded` health until you build one.

```bash
cd backend
# 1. Place the raw inputs under backend/data/raw/
#    - tox21.csv                     (MoleculeNet Tox21, 7,831 compounds)
#    - cosing/COSING_*.csv           (European Commission CosIng exports + annexes)
# 2. Standardize molecules and build the Tox21 feature matrix + scaffold splits
venv\Scripts\python.exe -m src.prepare_data
venv\Scripts\python.exe -m src.splitting
# 3. Build the CosIng INCI dictionary and resolve SMILES via PubChem
venv\Scripts\python.exe -m src.map_cosing
# 4. Populate the product catalog (curated retail list + Open Facts harvest)
venv\Scripts\python.exe -m src.seed_barcodes
venv\Scripts\python.exe -m src.expand_barcodes
```

The twelve trained classifiers in `backend/models/` are committed, so retraining is optional. To reproduce them from scratch instead, run `src.train_models` followed by `src.explainability` (SHAP stability and Applicability Domain calibration).

### 3.1. Local Development (Backend + Mobile)
```bash
cd backend
python -m venv venv
venv\Scripts\activate            # Linux/macOS: source venv/bin/activate
pip install -r requirements.txt
uvicorn api.main:app --reload --host 0.0.0.0 --port 8000
```
On Windows, you can alternatively use the helper scripts in the root folder (`start_backend.bat`, `start_emulator.bat`, `start_mobile.bat`, `start_phone.bat`).

### 3.2. Running Automated Verification Tests
```bash
# Backend end-to-end ASGI integration & security suite
backend\venv\Scripts\python.exe backend\tests\test_api.py

# Flutter static analysis & unit/widget tests
cd mobile_app
flutter analyze --no-fatal-infos
flutter test
```

### 3.3. Public HTTPS Access (Web & iOS Safari PWA)
1. If you modified the Flutter UI, rebuild the Web bundle with `build_web_pwa.bat` (outputs into `backend/web_dist/`).
2. Double-click `start_public_tunnel.bat` to launch FastAPI in hardened public mode (`BEAUTYME_PUBLIC_MODE=1`) behind a free Cloudflare HTTPS tunnel (`https://<random>.trycloudflare.com`).
3. Open the generated HTTPS URL directly on **iPhone Safari** (*Share → Add to Home Screen*), **Android Chrome**, or any desktop browser. For 24/7 free cloud hosting on Hugging Face Spaces, see [docs/PUBLIC_DEPLOY.md](docs/PUBLIC_DEPLOY.md).
