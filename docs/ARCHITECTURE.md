# Software Architecture Design

This document defines the overall software architecture, layer responsibilities, security controls, and end-to-end data flow for **CosmeticXAI** (*Explainable Machine Learning for Risk Assessment of Cosmetic Ingredients*).

---

## 1. Architectural Approach: Layered Client–Server + Unified Web PWA

To isolate native C++ cheminformatics (`RDKit`), gradient-boosted ML inference, SHAP attribution, and server-side OCR (`RapidOCR`) from mobile hardware constraints while supporting both **Android** and **iOS/Web** from a single codebase, the system follows a **layered client–server** architecture:

1. **Presentation Layer (Flutter — Android & Web/iOS Safari PWA):**
   Provides the Hub Dashboard, categorized 23,675-product photo catalog, favorites, side-by-side formulation comparison, manual/OCR/barcode ingredient entry, user auth & personal skin/allergy profile, scan history, bilingual **EN | TR** UI, and **Light (Powder Pink) / Dark (Midnight Navy)** themes. On Web/iOS, the compiled Flutter bundle (`backend/web_dist/`) is served directly from FastAPI at `/` (same-origin, zero CORS issues).
2. **Security & Edge Middleware Layer (`backend/src/security.py`):**
   Wraps every incoming request with sliding-window per-IP rate limiting (separate `auth`, `heavy`, and `general` tiers), a strict `6 MB` payload cap (`HTTP 413`), optional shared `X-App-Key` client gating, hardened HTTP headers (`X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy: camera=(self)`), and public-mode OpenAPI/Swagger suppression (`COSMETICXAI_PUBLIC_MODE=1`).
3. **Application & API Layer (`backend/api/main.py`):**
   Exposes **29 REST endpoints** under `/api/v1` covering analysis, side-by-side comparison, authentication & sessions, skin/allergy profiles, scan history, favorite products, 7-category catalog search, SSRF-allowlisted Open Beauty Facts image proxying, barcode lookup/registration, CLAHE + RapidOCR normalization, and RDKit 2D chemical structure rendering.
4. **Inference, Explainability & Personalization Layer:**
   * **ML + SHAP + AD Engine (`explainability.py`, `prepare_data.py`):** Executes 12 pre-trained binary Tox21 classifiers, computes local TreeSHAP/LinearSHAP feature attributions, evaluates maximum Tanimoto structural similarity against training Morgan fingerprints, and caches per-molecule results in memory.
   * **Personalization Engine (`personalization.py`):** Evaluates parsed ingredients against the user's declared skin type, specific allergens, free-from preferences (fragrance, paraben, sulfate, alcohol, silicone, essential oils), and pregnancy/endocrine sensitivity to compute a transparent `0–100` compatibility score, alerts, functional breakdown, and 12-pathway peaks.
   * **OCR & INCI Matcher (`ocr_matcher.py`):** Cleans raw label text, splits compound lists accurately (including numeric-suffix INCI names such as `POLYSORBATE 20`), and fuzzy-matches tokens against `24,074` EU CosIng names.
5. **Data & Persistence Layer (`cosing_dictionary.sqlite` + `backend/models/`):**
   A single self-contained SQLite database stores `cosing_ingredients` (`24,074` entries), `product_barcodes` (`23,675` products with `17,524` photographed catalog entries and 7 category groups), `users`, `user_sessions`, `user_profiles`, `user_scans`, and `user_favorite_products`. Pre-trained `.joblib` models and training Morgan fingerprints (`train_fingerprints.npz`) are loaded into memory at startup (`~54 MB` total footprint).

---

## 2. High-Level System Diagram

```mermaid
flowchart TB
    subgraph Client ["Client Layer (Flutter: Android APK & Web / iOS Safari PWA)"]
        UI_Hub["Hub Dashboard & Settings (EN/TR, Light/Dark)"]
        UI_Catalog["Catalog, Favorites & Side-by-Side Compare"]
        UI_Input["Ingredient Input, Barcode Scanner & Label OCR"]
        UI_Results["Personalized Summary, Risk List & SHAP Detail"]
        UI_Auth["Auth (5-Rule Password), Skin/Allergy Profile & History"]
    end

    subgraph Edge ["Security & Static Edge"]
        Sec["SecurityMiddleware (Rate Limit, 6 MB Cap, Headers, Optional X-App-Key)"]
        PWA["StaticFiles ('/' -> backend/web_dist Flutter Web PWA)"]
    end

    subgraph Backend ["Backend Layer (Python FastAPI v1.1.0)"]
        API["REST API Router (/api/v1/* — 29 Endpoints)"]
        OCR["OCR & Barcode Service (CLAHE + RapidOCR + CosIng Fuzzy Matcher)"]
        AuthSvc["User, Session (PBKDF2-SHA256), Catalog & Favorites Service"]
        RDKit["RDKit Standardization, Descriptors, Morgan FP & 2D PNG"]
        Predictor["12-Endpoint Tox21 ML + Local SHAP + Tanimoto AD Engine"]
        Pers["Personalization Engine (Allergy, Free-From, Compatibility 0-100)"]
        Proxy["SSRF-Safe Image Proxy (images.openbeautyfacts.org only)"]
    end

    subgraph Storage ["Data & Model Repository (~54 MB)"]
        DB[("SQLite DB (CosIng 24k, Products 23.6k, Users, Profiles, Scans, Favorites)")]
        Models[("12 Trained Models (.joblib) & Training Fingerprints (.npz)")]
    end

    Client -- "HTTPS (Cloudflare Tunnel / HF Spaces / LAN)" --> Sec
    Sec --> PWA
    Sec --> API
    API --> OCR
    API --> AuthSvc
    API --> Proxy
    API --> RDKit
    OCR <--> DB
    AuthSvc <--> DB
    RDKit --> Predictor
    Models --> Predictor
    Predictor --> Pers
    AuthSvc -. "Active Skin/Allergy Profile" .-> Pers
    Pers -- "JSON (Compatibility + 12-Pathway Predictions + SHAP + AD)" --> UI_Results
```

---

## 3. End-to-End Personalized Analysis Flow

```mermaid
sequenceDiagram
    actor User as User (Android / iPhone Safari)
    participant App as Flutter Client
    participant Sec as SecurityMiddleware
    participant API as FastAPI Server
    participant DB as SQLite (CosIng + User DB)
    participant ML as RDKit + ML + SHAP + AD
    participant Pers as Personalization Engine

    User->>App: Scans barcode/label, picks catalog product, or pastes INCI list
    App->>Sec: POST /api/v1/analyze (Bearer token + raw_text)
    Sec->>API: Validates payload <= 6 MB & rate-limit bucket
    API->>DB: Authenticate Bearer session & load user skin/allergy profile
    API->>DB: Parse & match up to 200 INCI tokens against 24,074 CosIng entries
    DB-->>API: Canonical SMILES + CosIng functions/regulatory notes

    loop For Each Discrete Chemical SMILES (with in-memory cache)
        API->>ML: Standardize SMILES & extract RDKit descriptors + Morgan FP
        ML->>ML: Predict 12 Tox21 endpoints, compute top-k SHAP & max Tanimoto AD
        ML-->>API: Probabilities + SHAP attributions + Domain status
    end

    API->>Pers: Evaluate alerts (allergens, free-from, skin/pregnancy) & 0-100 fit score
    Pers-->>API: Personalized summary, function breakdown & 12-pathway peaks
    API->>DB: Persist scan summary in user_scans (when authenticated)
    API-->>App: Structured AnalyzeResponse JSON
    App-->>User: Displays Compatibility Card, Infographics, Ingredient List & SHAP Charts
```

---

## 4. Key Architectural Decisions and Rationale

* **Server-Side Cheminformatics & Dual-Path OCR:** `RDKit`, `XGBoost`, `SHAP`, and `RapidOCR` rely on native C++/ONNX libraries that cannot run uniformly across Android and iOS Safari WebAssembly. Keeping inference on FastAPI enables instant updates and zero client bloat. On Android, label OCR fuses on-device Google ML Kit with server-side RapidOCR; on Web/iOS Safari, `ocr_service.dart` uses Dart conditional imports (`ocr_platform_io.dart` vs. `ocr_platform_web.dart`) to send captured label photos directly to server-side RapidOCR.
* **Unified Origin for Web / iOS Safari PWA:** Mounting the compiled Flutter Web bundle (`backend/web_dist/`) directly on FastAPI's `/` route means a single public HTTPS URL (`Cloudflare Tunnel` or `Hugging Face Spaces`) serves both the UI and the `/api/v1` API with automatic same-origin detection (`Uri.base.origin`).
* **SSRF-Safe Product Image Proxy:** `images.openbeautyfacts.org` blocks default browser/HTTP clients lacking a custom `User-Agent`, which browsers forbid JS from setting. `/api/v1/products/image-proxy` resolves this on Web while strictly allowlisting only `https://images.openbeautyfacts.org/` to prevent Server-Side Request Forgery (SSRF).
* **JSON-Driven Native Visualizations:** SHAP bar charts, 12-pathway radar/bar infographics, and formulation role breakdowns are rendered natively in Flutter from raw JSON payloads rather than static Python images, ensuring crisp dark/light theming at any screen density.
* **Zero-Config Local Persistence & Compact Deployment:** Consolidating CosIng, 23,675 products, and user/session tables inside SQLite alongside `~30 MB` of `.joblib` models keeps the entire deployable backend around `54 MB`, fitting comfortably inside free cloud tiers (`Hugging Face Spaces` 16 GB RAM / 50 GB disk).
