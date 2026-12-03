# FastAPI Backend Service and REST API Specification (`v1.1.0`)

This document defines the HTTP endpoints, authentication, security controls, request/response contracts, and error codes exposed by the CosmeticXAI FastAPI service (`backend/api/main.py`).

---

## 1. General API Standards & Security

* **Base URL:**
  * Local PC: `http://127.0.0.1:8000/api/v1`
  * Android Emulator: `http://10.0.2.2:8000/api/v1`
  * Public HTTPS (Cloudflare Tunnel / Hugging Face Spaces): `https://<host>/api/v1` (auto-detected on Web/iOS PWA via `${Uri.base.origin}/api/v1`).
* **Content Type:** JSON endpoints use `application/json; charset=utf-8`. Binary endpoints return `image/png` or proxied `image/*`. Root `/` serves the compiled Flutter Web / iOS Safari PWA (`backend/web_dist/`) when present.
* **Authentication:** Optional Bearer token (`Authorization: Bearer <token>`) for core `/analyze` and `/compare` (enables automatic profile personalization & history saving); required for `/profile`, `/history`, `/favorites`, and account management. Passwords are hashed with `PBKDF2-HMAC-SHA256` (120,000 iterations) and enforce a 5-rule strength policy (≥ 8 chars, uppercase, lowercase, digit, special character).
* **Limits & Hardening (`backend/src/security.py`):**
  * **Max ingredients per analysis:** `200` items (`422 MAX_INGREDIENTS_EXCEEDED`).
  * **Max request body size:** `6 MB` (`413 PAYLOAD_TOO_LARGE`).
  * **Per-IP sliding-window rate limits (`429 RATE_LIMIT_EXCEEDED`):** Auth endpoints `20 req / 5 min`; Heavy ML/OCR (`/analyze`, `/compare`, `/ocr/*`) `35 req / min`; General endpoints `180 req / min`.
  * **Optional Client Gate:** Setting `COSMETICXAI_APP_KEY` enforces `X-App-Key` on `/api/v1/*` (exempting `/health`, `/molecule/image`, `/products/image-proxy`).
  * **Public Mode:** Setting `COSMETICXAI_PUBLIC_MODE=1` disables `/docs`, `/redoc`, and `/openapi.json`.
  * **Security Headers:** `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, `Permissions-Policy: camera=(self), microphone=(), geolocation=()`.

---

## 2. Endpoint Summary (29 REST Routes)

### 2.1. Health, Search & Molecule Rendering
| Method | Path | Auth | Description |
| :---: | :--- | :---: | :--- |
| `GET` | `/api/v1/health` | No | Server health, loaded models (`12`), CosIng count (`24,074`), catalog products count (`23,675`), version (`1.1.0`). |
| `GET` | `/api/v1/ingredients/search?q=&limit=10` | No | Fast prefix/substring INCI autocomplete against `cosing_ingredients`. |
| `GET` | `/api/v1/molecule/image?smiles=` | No | Renders a cached `560×300` RDKit 2D chemical structure PNG for a valid SMILES string. |

### 2.2. Authentication & Account Management
| Method | Path | Auth | Description |
| :---: | :--- | :---: | :--- |
| `POST` | `/api/v1/auth/register` | No | Register new account (username, optional email, strong password, optional initial profile) and return Bearer token. |
| `POST` | `/api/v1/auth/login` | No | Login with **username or email** + password; returns Bearer token, user info, and saved profile. |
| `POST` | `/api/v1/auth/demo` | No | Instant one-tap sign-in to a preconfigured demo account for testing/jury demos. |
| `POST` | `/api/v1/auth/logout` | Yes | Invalidate active session token. |
| `GET` | `/api/v1/auth/me` | Yes | Fetch currently authenticated user info and skin/allergy profile. |
| `POST` | `/api/v1/auth/change-password` | Yes | Change password after verifying current password and 5-rule strength requirements. |
| `DELETE` | `/api/v1/auth/account` | Yes | Permanently delete user account, sessions, profile, scan history, and favorites (requires password confirmation). |

### 2.3. Personal Skin & Allergy Profile
| Method | Path | Auth | Description |
| :---: | :--- | :---: | :--- |
| `GET` | `/api/v1/profile` | Yes | Retrieve active user's skin type, allergies, free-from preferences, and pregnancy/endocrine flag. |
| `PUT` | `/api/v1/profile` | Yes | Update personal skin & allergy profile. |

### 2.4. Product Catalog, Image Proxy & Favorites
| Method | Path | Auth | Description |
| :---: | :--- | :---: | :--- |
| `GET` | `/api/v1/products/categories` | No | Return product counts across the 7 catalog category groups (photographed items). |
| `GET` | `/api/v1/products/search?q=&category=&has_image=&limit=40&offset=0` | No | Paginated catalog search across `23,675` products (with brand/name/barcode filtering & category tabs). |
| `GET` | `/api/v1/products/image-proxy?url=` | No | SSRF-protected image proxy strictly allowlisted to `https://images.openbeautyfacts.org/` (cached in memory for Web/iOS Safari `<img>` loading). |
| `GET` | `/api/v1/favorites/products` | Yes | List user's bookmarked catalog products. |
| `POST` | `/api/v1/favorites/products` | Yes | Add a catalog product to user favorites. |
| `DELETE` | `/api/v1/favorites/products/{barcode}` | Yes | Remove a catalog product from user favorites. |

### 2.5. Scan History
| Method | Path | Auth | Description |
| :---: | :--- | :---: | :--- |
| `GET` | `/api/v1/history?limit=40` | Yes | List user's past ingredient analyses with compatibility score, verdict, and timestamps. |
| `GET` | `/api/v1/history/{scan_id}` | Yes | Retrieve full stored `AnalyzeResponse` JSON for a historical scan. |
| `PATCH` | `/api/v1/history/{scan_id}/favorite` | Yes | Toggle favorite flag on a past scan. |
| `DELETE` | `/api/v1/history/{scan_id}` | Yes | Delete a single scan record. |
| `DELETE` | `/api/v1/history` | Yes | Clear all scan history for the current user. |

### 2.6. Barcode & Label OCR Pipeline
| Method | Path | Auth | Description |
| :---: | :--- | :---: | :--- |
| `GET` | `/api/v1/barcode/{code}` | No | Lookup product ingredients in local SQLite cache, then fallback to Open Beauty / Food / Products Facts APIs and cache results locally. |
| `POST` | `/api/v1/barcode/register` | No | Save a newly scanned barcode + normalized INCI list into local `product_barcodes`. |
| `POST` | `/api/v1/ocr/enhance` | No | Apply local CLAHE contrast enhancement + Lanczos upscaling to a base64 cropped label image. |
| `POST` | `/api/v1/ocr/normalize` | No | Fuse optional on-device ML Kit `raw_text` with optional server-side `RapidOCR` (`image_base64`) and normalize tokens against 24k CosIng INCI names. |

### 2.7. Core Analysis & Product Comparison
| Method | Path | Auth | Description |
| :---: | :--- | :---: | :--- |
| `POST` | `/api/v1/analyze` | Optional | Parse up to `200` ingredients, run 12-endpoint Tox21 ML + SHAP + Tanimoto AD + Personalization, and optionally save to user history. |
| `POST` | `/api/v1/compare` | Optional | Run side-by-side analysis on `product_a` and `product_b` under the active user profile, computing shared/unique ingredients, pathway peaks, and bilingual recommendation rationale. |

---

## 3. Core Request & Response Example (`POST /api/v1/analyze`)

**Request Body:**
```json
{
  "raw_text": "Aqua, Glycerin, Methylparaben, Sodium Hyaluronate, Parfum",
  "top_k_shap": 5,
  "shap_endpoints_limit": 3,
  "product_name": "Sample Cream",
  "brands": "Demo Brand",
  "barcode": "3600550964707",
  "save_to_history": true
}
```

**Response (`200 OK`, abbreviated):**
```json
{
  "summary": {
    "total_parsed": 5,
    "analyzed_count": 3,
    "unmapped_count": 2,
    "scan_id": 42,
    "disclaimer": "Predictions are based on in vitro Tox21 cellular assays for informational screening only and do not constitute medical or regulatory safety approval.",
    "personalized": {
      "profile_active": true,
      "skin_type": "sensitive",
      "compatibility_score": 13,
      "verdict_level": "avoid",
      "allergy_hits_count": 1,
      "avoid_hits_count": 2,
      "skin_concern_hits_count": 1,
      "highlights": [
        {
          "severity": "critical",
          "message_en": "1 declared allergen match(es): METHYLPARABEN",
          "message_tr": "Profilinizde kayıtlı 1 alerjen tespit edildi: METHYLPARABEN"
        }
      ]
    },
    "function_breakdown": { "HUMECTANT": 2, "PRESERVATIVE": 1, "PERFUMING": 1 },
    "pathway_peaks": { "NR-ER": 0.68, "SR-MMP": 0.22 }
  },
  "ingredients": [
    {
      "input_name": "Methylparaben",
      "inci_name": "METHYLPARABEN",
      "cas_number": "99-76-3",
      "status": "analyzed",
      "canonical_smiles": "COC(=O)c1ccc(O)cc1",
      "regulatory_info": {
        "functions": ["PRESERVATIVE"],
        "eu_cosing_note": "Permitted preservative under EU Cosmetics Regulation Annex V."
      },
      "applicability_domain": {
        "in_domain": true,
        "max_tanimoto_similarity": 0.86,
        "confidence_level": "High",
        "warning_message": null
      },
      "personal_alerts": [
        {
          "category": "allergy",
          "severity": "critical",
          "title_en": "Declared Allergen",
          "title_tr": "Kayıtlı Alerjen"
        }
      ],
      "predictions": [
        {
          "target": "NR-ER",
          "target_description": "Estrogen Receptor Signaling Pathway",
          "probability": 0.68,
          "signal_level": "Moderate-High Signal",
          "threshold": 0.675,
          "base_value": 0.13,
          "shap_contributions": [
            { "feature": "MolLogP", "feature_label": "Lipophilicity (LogP)", "value": 1.96, "shap_value": 0.24 }
          ]
        }
      ]
    }
  ]
}
```

---

## 4. Standard Error Codes

| HTTP Status | Error Code | Description |
| :---: | :--- | :--- |
| `400` | `EMPTY_INGREDIENT_LIST` | No valid ingredient tokens could be parsed from `raw_text`. |
| `400` | `INVALID_IMAGE_HOST` | Image proxy rejected a URL outside `https://images.openbeautyfacts.org/`. |
| `400` | `INVALID_SMILES` / `IMAGE_ENHANCE_ERROR` | Malformed SMILES string or corrupted base64 image payload. |
| `400` | `USERNAME_INVALID` / `WEAK_PASSWORD` / `EMAIL_INVALID` | Registration or password change failed validation rules. |
| `401` | `UNAUTHORIZED` / `INVALID_CREDENTIALS` | Missing/expired Bearer token or incorrect credentials. |
| `403` | `FORBIDDEN_CLIENT` | Missing or invalid `X-App-Key` when `COSMETICXAI_APP_KEY` is active. |
| `404` | `NOT_FOUND` | Requested scan or resource does not exist for this user. |
| `409` | `USERNAME_EXISTS` / `EMAIL_EXISTS` | Account with the given username or email already exists. |
| `413` | `PAYLOAD_TOO_LARGE` | Request `Content-Length` exceeds the `6 MB` security limit. |
| `422` | `MAX_INGREDIENTS_EXCEEDED` | Submitted ingredient count exceeds the maximum limit of `200` items. |
| `429` | `RATE_LIMIT_EXCEEDED` | Client IP exceeded the sliding-window rate limit (includes `Retry-After` header). |
| `500` | `MODEL_INFERENCE_ERROR` | Unexpected failure during RDKit feature extraction or model prediction. |
