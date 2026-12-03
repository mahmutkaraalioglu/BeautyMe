# Flutter Client Design Document (Android + Web / iOS Safari PWA)

This document specifies the user interface architecture, dual-theme system, bilingual localization, screen navigation flows, core widgets, and cross-platform adaptations for the **CosmeticXAI** Flutter application (`mobile_app/`).

---

## 1. UX Principles, Visual Identity & Localization

* **Transparency Over Black-Box Scoring:** Every analyzed ingredient displays its Tox21 biological pathway name, probability score, local SHAP feature drivers, 2D chemical structure, and Tanimoto Applicability Domain status alongside a persistent scientific disclaimer.
* **Clear Separation of Unmapped Substances:** Polymers, botanical extracts, inorganic minerals, and undefined fragrance mixtures (`unmapped_*`) are clearly separated from discrete organic compounds so users understand why ML inference was skipped.
* **Dual Theme System (`app_theme.dart`):** Persisted in `SharedPreferences` with smooth `350 ms` theme transitions:
  * **Light Mode (Soft Powder Pink):** `#FFF8FA` canvas, `#C85A7C` rose-berry primary, `#FCE4ED` pastel accents, clean white cards.
  * **Dark Mode (Velvet Midnight Navy):** `#0D1526` deep navy canvas, `#7CA7F5` soft sapphire primary, `#162238` elevated cards, high-contrast readable typography.
* **Bilingual Switching (`app_strings.dart`):** Complete live **EN | TR** switching available from the Dashboard, Auth, and Settings screens without restarting the app.
* **Zero-Scroll Sticky Action Bars:** Key CTAs (*Analyze Ingredients*, *Save Skin Profile*) remain pinned in a bottom action bar so users never hunt for submit buttons.

---

## 2. Screen Navigation Architecture

```mermaid
flowchart TB
    Hub["Dashboard Hub (dashboard_screen.dart)"]

    Hub --> Input["Analyze Ingredients (input_screen.dart)"]
    Hub --> Catalog["Product Catalog (product_search_screen.dart)"]
    Hub --> Favs["Favorites (favorites_screen.dart)"]
    Hub --> Profile["Skin Profile & History (profile_history_screen.dart)"]
    Hub --> Settings["Settings & FAQ (settings_screen.dart)"]
    Hub --> Auth["Sign In / Register (auth_screen.dart)"]

    Input --> Barcode["Barcode Camera (barcode_scanner_screen.dart)"]
    Input --> Results["Analysis Results (results_summary_screen.dart)"]
    Catalog --> Results
    Catalog -- "+ Select 2 Products" --> Compare["Side-by-Side Compare (compare_screen.dart)"]
    Favs --> Results
    Favs -- "+ Select 2 Products" --> Compare
    Profile -- "Open Past Scan" --> Results
    Results --> Detail["Ingredient Detail & SHAP (ingredient_detail_screen.dart)"]
```

---

## 3. Screen Specifications

### 3.1. Hub Dashboard (`dashboard_screen.dart`)
* Opens directly as the home screen (works both in Guest Mode and Authenticated Mode).
* Top header with brand emblem, quick **EN/TR** toggle, quick **Light/Dark** theme toggle, and user status pill.
* Clean card-based hub tiles launching **Ingredient Analysis**, **Product Catalog (23,675 items)**, **Favorites**, **Skin Profile & Scan History**, and **Settings**.

### 3.2. Ingredient Input, Barcode & Label OCR (`input_screen.dart`, `barcode_scanner_screen.dart`)
* **Multi-line INCI Editor** supporting up to `200` ingredients with a quick **Clear** button, **Autocomplete Quick-Add** (`GET /ingredients/search`), and one-tap **Sample Presets**.
* **Barcode Scanner (`mobile_scanner`):** Scans `EAN-13`, `EAN-8`, `UPC-A`, `UPC-E`, and `Code 128` barcodes; if an unlisted barcode is scanned, automatically links the next label OCR scan to that barcode via `POST /barcode/register`.
* **Platform-Aware Label OCR (`ocr_service.dart`):**
  * *Android (`ocr_platform_io.dart`):* Camera/gallery capture → interactive crop (`image_cropper`) → CLAHE server enhancement → on-device Google ML Kit fused with server-side RapidOCR.
  * *Web / iOS Safari (`ocr_platform_web.dart`):* Camera/photo selection → base64 upload directly to server-side RapidOCR + 24k CosIng normalization.

### 3.3. Categorized Photo Catalog & Favorites (`product_search_screen.dart`, `favorites_screen.dart`)
* 2-column photographed product gallery (`40` items/page infinite scroll) across 7 cosmetic categories (`Skincare`, `Haircare`, `Cleansers`, `Makeup`, `Sun Care`, `Fragrance`, `Oral & Other`) with instant keyword/brand/barcode search.
* Each product card features:
  * **Heart (`♡ / ♥`)** favorite bookmark toggle synced to `/api/v1/favorites/products`.
  * **Compare (`+`)** toggle opening a floating compare dock at the bottom; selecting any 2 products launches `CompareResultScreen` displaying actual product names (never generic "A/B" labels).
* Web/iOS builds automatically route product thumbnails through `/api/v1/products/image-proxy`; Android sends the custom `User-Agent` header directly.

### 3.4. Side-by-Side Comparison (`compare_screen.dart`)
* Compares two selected formulations under the user's personal profile: compatibility scores, allergy/free-from hits, high-signal counts, 12-pathway peak comparisons, shared vs. unique INCI lists, and a transparent bilingual recommendation banner.

### 3.5. Analysis Results & Ingredient SHAP Detail (`results_summary_screen.dart`, `ingredient_detail_screen.dart`)
* **Personalized Summary Card (`personalized_summary_card.dart`):** Shows `0–100` compatibility score, color-coded verdict (`Suitable` / `Caution` / `Avoid`), and critical allergen/free-from highlights.
* **Formulation Infographics (`formulation_infographics.dart`):** Visualizes CosIng ingredient function distribution and 12-pathway Tox21 peak probabilities.
* **Filterable Ingredient List (`All` | `Analyzed` | `Unmapped`)** leading to **Ingredient Detail**:
  * RDKit 2D chemical structure PNG (`/api/v1/molecule/image`), CAS number, Canonical SMILES, CosIng functions, and EU regulatory notes.
  * Applicability Domain banner (`domain_warning_card.dart`) showing max Tanimoto similarity and confidence status.
  * Sorted 12-endpoint biological activity list with custom diverging horizontal **SHAP Bar Chart (`shap_bar_chart.dart`)**.

### 3.6. Authentication, Skin Profile, History & Settings (`auth_screen.dart`, `profile_history_screen.dart`, `settings_screen.dart`)
* **Auth Screen:** Login by **username or email**, one-tap **Demo Account**, password visibility eye icon, and a live **5-rule strong password checklist** during registration.
* **Skin Profile & History:** Configure skin type (`Normal`, `Dry`, `Oily`, `Combination`, `Sensitive`, `Acne-Prone`), custom allergens, 6 free-from switches, and pregnancy/endocrine sensitivity; browse, favorite, reopen, or delete past scans.
* **Settings Screen:** Appearance (Light/Dark), Language (EN/TR), Account Management (Change Password with 5-rule live checklist & eye toggles, Clear Scan History, Delete Account, Sign Out returning to Hub), 5-item bilingual FAQ accordion, and a **hidden developer Server URL switcher** (unlocked by tapping the *"About CosmeticXAI"* card 5 times so end users never see technical server settings).

---

## 4. Flutter Project Folder Architecture

```text
mobile_app/
├── web/
│   ├── index.html                           # iOS Safari PWA meta tags, viewport-fit & pink splash screen
│   └── manifest.json                        # Standalone PWA manifest (#C85A7C / #FFF8FA)
├── lib/
│   ├── main.dart                            # Entry point, saved API config, Theme/Language/Auth/Analysis providers
│   ├── core/
│   │   ├── api_constants.dart               # Auto same-origin on Web, saved override, image proxy URL helper
│   │   ├── app_strings.dart                 # Complete EN | TR bilingual string registry
│   │   └── app_theme.dart                   # Light (Powder Pink) & Dark (Midnight Navy) ThemeData + ThemeProvider
│   ├── models/
│   │   ├── analysis_response.dart           # AnalyzeResponse, Summary, PersonalizedSummary, CompareResponse
│   │   ├── ingredient_result.dart           # IngredientResult, RegulatoryInfo, ApplicabilityDomain, PersonalAlert
│   │   ├── prediction_item.dart             # PredictionItem & ShapContribution DTOs
│   │   └── user_models.dart                 # UserInfo, UserProfile, ScanHistoryItem, ProductCatalogItem
│   ├── providers/
│   │   ├── analysis_provider.dart           # Analysis execution, loading & error state management
│   │   └── auth_provider.dart               # Session persistence, login/register, profile & favorites state
│   ├── services/
│   │   ├── api_service.dart                 # Web-safe HTTP client for all 29 FastAPI endpoints
│   │   ├── ocr_service.dart                 # Conditional platform router + INCI text cleaner
│   │   ├── ocr_platform_io.dart             # Android ML Kit + ImageCropper + CLAHE pipeline
│   │   └── ocr_platform_web.dart            # Web / iOS Safari ImagePicker -> base64 RapidOCR pipeline
│   ├── screens/
│   │   ├── dashboard_screen.dart            # Hub home screen
│   │   ├── input_screen.dart                # INCI paste/autocomplete, barcode & OCR entry
│   │   ├── barcode_scanner_screen.dart      # Live camera barcode scanner
│   │   ├── product_search_screen.dart       # 7-category photographed product catalog + compare dock
│   │   ├── favorites_screen.dart            # Saved favorite products + compare dock
│   │   ├── compare_screen.dart              # Side-by-side product comparison results
│   │   ├── results_summary_screen.dart      # Personalized summary, infographics & filterable ingredient list
│   │   ├── ingredient_detail_screen.dart    # 2D structure, AD card, 12 pathways & SHAP chart
│   │   ├── auth_screen.dart                 # Login (username/email) & 5-rule registration
│   │   ├── profile_history_screen.dart      # Personal skin/allergy profile & scan history
│   │   └── settings_screen.dart             # Theme, language, account controls, FAQ & hidden dev URL modal
│   └── widgets/
│       ├── disclaimer_banner.dart           # Reusable scientific/legal scope disclaimer
│       ├── domain_warning_card.dart         # Applicability Domain & Tanimoto similarity banner
│       ├── formulation_infographics.dart    # Function breakdown & 12-pathway peak charts
│       ├── personalized_summary_card.dart   # 0-100 compatibility gauge & allergy/avoid highlights
│       └── shap_bar_chart.dart              # Diverging horizontal SHAP attribution chart
└── test/
    └── widget_test.dart                     # Hub rendering, EN/TR, form navigation & OCR cleaner tests
```

---

## 5. Cross-Platform & Network Resilience

* **Web / iOS Safari Compatibility:** Zero `dart:io` imports in shared code (`api_service.dart` uses `http.ClientException`; native OCR is isolated behind Dart conditional imports).
* **Automatic Endpoint Resolution:** On Web (`kIsWeb`), `ApiConstants` automatically targets `${Uri.base.origin}/api/v1`; on Android, it supports compile-time `--dart-define=API_BASE_URL=...` and runtime persisted overrides via the hidden Settings dialog.
* **Graceful Error Handling:** Friendly localized error messages for offline servers, `413` payload limits, `422` ingredient caps, and `429` rate limits without losing the user's typed ingredient list.
