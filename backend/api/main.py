"""FastAPI REST service for BeautyMe ingredient analysis, personalization, catalog, and XAI."""

from __future__ import annotations

import base64
import io
import json
import os
import re
import sqlite3
import sys
from concurrent.futures import ThreadPoolExecutor
from contextlib import asynccontextmanager
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple
from urllib.parse import urlparse

import cv2
import joblib
import numpy as np
import requests
from fastapi import APIRouter, FastAPI, Header, Query, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse, Response
from fastapi.staticfiles import StaticFiles
from PIL import Image, ImageOps
from rapidocr_onnxruntime import RapidOCR
from rdkit import Chem
from rdkit.Chem import Draw

BACKEND_DIR = Path(__file__).resolve().parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from api.schemas import (
    AnalyzeRequest,
    AnalyzeResponse,
    AnalyzeSummary,
    ApplicabilityDomainInfo,
    AuthResponse,
    BarcodeLookupResponse,
    BarcodeRegisterRequest,
    ChangePasswordRequest,
    ComparedProductMetrics,
    CompareRequest,
    CompareResponse,
    DeleteAccountRequest,
    FavoriteProductRequest,
    FavoriteProductsResponse,
    FavoriteToggleRequest,
    HealthResponse,
    IngredientResult,
    IngredientSearchItem,
    IngredientSearchResponse,
    LoginRequest,
    OcrEnhanceRequest,
    OcrEnhanceResponse,
    OcrNormalizeRequest,
    OcrNormalizeResponse,
    PersonalAlert,
    PersonalizedHighlight,
    PersonalizedSummary,
    PredictionItem,
    ProductCatalogItem,
    ProductCategoriesResponse,
    ProductSearchResponse,
    RegisterRequest,
    RegulatoryInfo,
    ScanDetailResponse,
    ScanHistoryItem,
    ScanHistoryListResponse,
    ShapContribution,
    UserInfo,
    UserProfilePayload,
    UserProfileResponse,
)
from src.explainability import (
    ApplicabilityDomainChecker,
    _create_explainer,
    explain_local_prediction,
)
from src.map_cosing import fetch_pubchem_smiles
from src.ocr_matcher import CosIngOcrMatcher
from src.personalization import evaluate_personalization
from src.prepare_data import extract_features
from src.security import SecurityMiddleware
from src.splitting import TARGET_COLS
from src.user_service import (
    add_favorite_product,
    authenticate_token,
    change_user_password,
    clear_user_history,
    delete_user_account,
    delete_user_scan,
    ensure_product_category_groups,
    ensure_user_tables,
    get_category_counts,
    get_user_scan_detail,
    list_favorite_products,
    list_user_scans,
    login_or_create_demo_user,
    login_user,
    logout_token,
    register_user,
    remove_favorite_product,
    save_user_scan,
    search_products,
    toggle_scan_favorite,
    update_user_profile,
)

MODELS_DIR = BACKEND_DIR / "models"
PRED_CACHE_PATH = MODELS_DIR / "prediction_cache.joblib"
SQLITE_PATH = BACKEND_DIR / "data" / "processed" / "cosing_dictionary.sqlite"

MAX_INGREDIENTS = 200
MAX_MOL_CACHE_ENTRIES = 4000
MAX_PROXY_IMAGE_BYTES = 4 * 1024 * 1024  # 4 MB cap for upstream product photos
MAX_UPLOAD_IMAGE_BYTES = 5 * 1024 * 1024  # 5 MB decoded image cap for OCR endpoints
MAX_IMAGE_DIMENSION = 3200
ALLOWED_PROXY_HOSTS = frozenset(
    {
        "images.openbeautyfacts.org",
        "images.openproductsfacts.org",
        "images.openfoodfacts.org",
    }
)
ALLOWED_PROXY_CONTENT_TYPES = frozenset(
    {"image/jpeg", "image/jpg", "image/png", "image/webp", "image/gif", "image/avif"}
)

# Guard against Pillow decompression bombs on user-uploaded label images
Image.MAX_IMAGE_PIXELS = 25_000_000
DISCLAIMER_TEXT = (
    "Predictions are based on in vitro Tox21 cellular assays for informational "
    "screening only and do not constitute medical or regulatory safety approval."
)

TARGET_DESCRIPTIONS: Dict[str, str] = {
    "NR-AR": "Androgen Receptor Signaling Pathway",
    "NR-AR-LBD": "Androgen Receptor Ligand Binding Domain",
    "NR-AhR": "Aryl Hydrocarbon Receptor Pathway",
    "NR-Aromatase": "Aromatase Inhibition Pathway",
    "NR-ER": "Estrogen Receptor Signaling Pathway",
    "NR-ER-LBD": "Estrogen Receptor Ligand Binding Domain",
    "NR-PPAR-gamma": "Peroxisome Proliferator-Activated Receptor Gamma",
    "SR-ARE": "Antioxidant Response Element (Oxidative Stress)",
    "SR-ATAD5": "ATAD5 Genotoxicity / DNA Damage Response",
    "SR-HSE": "Heat Shock Factor Response Element",
    "SR-MMP": "Mitochondrial Membrane Potential Disruption",
    "SR-p53": "p53 Tumor Suppressor Stress Pathway",
}

UNMAPPED_REASONS: Dict[str, str] = {
    "unmapped_polymer": (
        "Polymeric/macromolecular substance; cannot be represented by a discrete "
        "SMILES structure for model inference."
    ),
    "unmapped_mixture": (
        "Complex/undefined mixture or botanical extract; excluded from discrete "
        "molecular structure prediction."
    ),
    "unmapped_inorganic": (
        "Inorganic mineral/pigment compound; outside organic Tox21 model scope."
    ),
    "unmapped_no_structure": (
        "Discrete CosIng entry without a resolved SMILES structure in the local dictionary."
    ),
    "unmapped_not_found": (
        "Ingredient name was not found in the local CosIng dictionary."
    ),
}


class ApiError(Exception):
    """Structured API error matching docs/API_SPEC.md error codes."""

    def __init__(self, status_code: int, error_code: str, detail: str):
        self.status_code = status_code
        self.error_code = error_code
        self.detail = detail


class InferenceState:
    """Holds loaded ML models, SHAP explainers, AD checker, and CosIng metadata."""

    def __init__(self) -> None:
        self.bundles: Dict[str, Dict[str, Any]] = {}
        self.explainers: Dict[str, Any] = {}
        self.ad_checker: Optional[ApplicabilityDomainChecker] = None
        self.cosing_count: int = 0
        self.products_count: int = 0
        self.mol_cache: Dict[Tuple[str, int, int], Dict[str, Any]] = {}
        self.img_cache: Dict[str, bytes] = {}
        self.product_img_cache: Dict[str, Tuple[bytes, str]] = {}
        self.ocr_matcher: CosIngOcrMatcher = CosIngOcrMatcher()
        self.rapid_ocr: Optional[RapidOCR] = None

    def load(self) -> None:
        try:
            self.rapid_ocr = RapidOCR()
        except Exception:
            self.rapid_ocr = None
        for target in TARGET_COLS:
            bundle_path = MODELS_DIR / f"{target}.joblib"
            if not bundle_path.exists():
                continue
            bundle = joblib.load(bundle_path)
            # Single-row inference is up to 50x faster with n_jobs=1 (avoids thread-pool spawn overhead)
            if hasattr(bundle["model"], "n_jobs"):
                bundle["model"].n_jobs = 1
            self.bundles[target] = bundle
            bg_fast = bundle["background_X"][:8]
            self.explainers[target] = _create_explainer(
                bundle["model_name"], bundle["model"], bg_fast
            )

        self.ad_checker = ApplicabilityDomainChecker(
            train_fps_path=MODELS_DIR / "train_fingerprints.npz"
        )

        if PRED_CACHE_PATH.exists():
            try:
                self.mol_cache = joblib.load(PRED_CACHE_PATH)
            except Exception:
                self.mol_cache = {}

        if SQLITE_PATH.exists():
            conn = sqlite3.connect(SQLITE_PATH)
            conn.row_factory = sqlite3.Row
            try:
                self.cosing_count = self.ocr_matcher.load_from_sqlite(conn)
                conn.execute(
                    """
                    CREATE TABLE IF NOT EXISTS product_barcodes (
                        barcode TEXT PRIMARY KEY,
                        product_name TEXT,
                        brands TEXT,
                        ingredients_text TEXT NOT NULL,
                        source TEXT
                    )
                    """
                )
                ensure_user_tables(conn)
                ensure_product_category_groups(conn)
                row = conn.execute("SELECT COUNT(*) FROM product_barcodes").fetchone()
                self.products_count = int(row[0]) if row else 0
                conn.commit()
            finally:
                conn.close()


state = InferenceState()


@asynccontextmanager
async def lifespan(_app: FastAPI):
    state.load()
    yield


def _get_env(primary: str, legacy: str, default: str = "") -> str:
    val = os.environ.get(primary)
    if val is not None:
        return val
    return os.environ.get(legacy, default)


PUBLIC_MODE = _get_env("BEAUTYME_PUBLIC_MODE", "COSMETICXAI_PUBLIC_MODE", "0") == "1"

app = FastAPI(
    title="BeautyMe API",
    description="Explainable ML, Applicability Domain & Personalized Screening API",
    version="1.1.0",
    lifespan=lifespan,
    docs_url=None if PUBLIC_MODE else "/docs",
    redoc_url=None if PUBLIC_MODE else "/redoc",
    openapi_url=None if PUBLIC_MODE else "/openapi.json",
)

_raw_origins = _get_env(
    "BEAUTYME_ALLOWED_ORIGINS", "COSMETICXAI_ALLOWED_ORIGINS", ""
).strip()
ALLOWED_CORS_ORIGINS = (
    [o.strip() for o in _raw_origins.split(",") if o.strip()]
    if _raw_origins
    else ["*"]
)

app.add_middleware(SecurityMiddleware)
app.add_middleware(
    CORSMiddleware,
    allow_origins=ALLOWED_CORS_ORIGINS,
    allow_credentials=False,
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type", "X-App-Key"],
)


@app.exception_handler(ApiError)
async def api_error_handler(_request: Request, exc: ApiError) -> JSONResponse:
    return JSONResponse(
        status_code=exc.status_code,
        content={"error_code": exc.error_code, "detail": exc.detail},
    )


router = APIRouter(prefix="/api/v1")


def _get_db_conn() -> sqlite3.Connection:
    if not SQLITE_PATH.exists():
        raise ApiError(500, "MODEL_INFERENCE_ERROR", "CosIng dictionary database is missing.")
    conn = sqlite3.connect(SQLITE_PATH)
    conn.row_factory = sqlite3.Row
    ensure_user_tables(conn)
    return conn


def _require_auth(
    conn: sqlite3.Connection, authorization: Optional[str]
) -> Tuple[Dict[str, Any], Dict[str, Any]]:
    auth = authenticate_token(conn, authorization)
    if auth is None:
        raise ApiError(401, "UNAUTHORIZED", "Authentication required or session expired.")
    return auth


def classify_signal_level(probability: float, threshold: float) -> str:
    """Convert raw probability and tuned threshold to a human-readable signal tier."""
    if probability >= max(0.70, threshold + 0.20):
        return "High Signal"
    if probability >= max(0.45, threshold):
        return "Moderate-High Signal"
    if probability >= 0.25:
        return "Moderate Signal"
    return "Low Signal"


def predict_and_explain_smiles(
    smiles: str, top_k_shap: int, shap_endpoints_limit: int
) -> Dict[str, Any]:
    """Run 12-endpoint ML prediction, AD assessment, and top-endpoint SHAP."""
    cache_key = (smiles, top_k_shap, shap_endpoints_limit)
    if cache_key in state.mol_cache:
        return state.mol_cache[cache_key]

    X_row, valid_idx = extract_features([smiles])
    if not valid_idx or X_row.empty:
        raise ApiError(
            500,
            "MODEL_INFERENCE_ERROR",
            f"RDKit feature extraction failed for SMILES: {smiles}",
        )

    assert state.ad_checker is not None
    ad_info = state.ad_checker.assess_smiles(smiles)

    raw_preds: List[Dict[str, Any]] = []
    for target, bundle in state.bundles.items():
        X_proc = bundle["preprocessor"].transform(X_row)
        prob = float(bundle["model"].predict_proba(X_proc)[0, 1])
        thresh = float(bundle["threshold"])
        raw_preds.append(
            {
                "target": target,
                "target_description": TARGET_DESCRIPTIONS.get(target, target),
                "probability": round(prob, 4),
                "signal_level": classify_signal_level(prob, thresh),
                "threshold": round(thresh, 4),
            }
        )

    raw_preds.sort(key=lambda p: p["probability"], reverse=True)

    predictions: List[PredictionItem] = []
    for idx, item in enumerate(raw_preds):
        base_value = None
        shap_contribs: List[ShapContribution] = []
        if idx < shap_endpoints_limit:
            target = item["target"]
            shap_out = explain_local_prediction(
                state.bundles[target],
                X_row,
                smiles=smiles,
                top_k=top_k_shap,
                explainer=state.explainers[target],
            )
            base_value = shap_out["base_value"]
            shap_contribs = [ShapContribution(**c) for c in shap_out["shap_contributions"]]

        predictions.append(
            PredictionItem(
                **item,
                base_value=base_value,
                shap_contributions=shap_contribs,
            )
        )

    result = {
        "applicability_domain": ApplicabilityDomainInfo(**ad_info),
        "predictions": predictions,
    }
    if len(state.mol_cache) >= MAX_MOL_CACHE_ENTRIES:
        state.mol_cache.pop(next(iter(state.mol_cache)))
    state.mol_cache[cache_key] = result
    return result


def _run_analysis_pipeline(
    conn: sqlite3.Connection,
    raw_text: str,
    top_k_shap: int,
    shap_endpoints_limit: int,
    active_profile: Optional[Dict[str, Any]],
) -> Tuple[AnalyzeResponse, int]:
    """Shared ML + CosIng + Personalized assessment pipeline."""
    resolved_pairs = state.ocr_matcher.resolve_tokens(raw_text)
    if not resolved_pairs:
        raise ApiError(
            400,
            "EMPTY_INGREDIENT_LIST",
            "No valid ingredient tokens could be parsed from the submitted text.",
        )
    if len(resolved_pairs) > MAX_INGREDIENTS:
        raise ApiError(
            422,
            "MAX_INGREDIENTS_EXCEEDED",
            f"Submitted ingredient count ({len(resolved_pairs)}) exceeds the maximum limit of {MAX_INGREDIENTS}.",
        )

    fetched_entries: List[Tuple[str, Optional[Dict[str, Any]]]] = []
    pubchem_todo: List[Dict[str, Any]] = []
    seen_pubchem_inci: set[str] = set()

    for token, matched_inci in resolved_pairs:
        entry = None
        if matched_inci:
            row = conn.execute(
                "SELECT * FROM cosing_ingredients WHERE inci_name = ?",
                (matched_inci,),
            ).fetchone()
            if row is not None:
                entry = dict(row)
                if (
                    entry["substance_type"] == "discrete_candidate"
                    and not entry["canonical_smiles"]
                    and entry["inci_name"] not in seen_pubchem_inci
                ):
                    seen_pubchem_inci.add(entry["inci_name"])
                    pubchem_todo.append(entry)
        fetched_entries.append((token, entry))

    if pubchem_todo:
        def _resolve_one(ent: Dict[str, Any]) -> Tuple[str, Optional[str]]:
            lookup_id = ent["cas_number"] or ent["inci_name"]
            smi = fetch_pubchem_smiles(lookup_id, timeout=1.8)
            if not smi and ent["cas_number"]:
                smi = fetch_pubchem_smiles(ent["inci_name"], timeout=1.8)
            return ent["inci_name"], smi

        resolved_smiles_map: Dict[str, str] = {}
        with ThreadPoolExecutor(max_workers=min(8, len(pubchem_todo))) as pool:
            for inci_k, smi_v in pool.map(_resolve_one, pubchem_todo):
                if smi_v:
                    resolved_smiles_map[inci_k] = smi_v
                    conn.execute(
                        """
                        UPDATE cosing_ingredients
                        SET canonical_smiles = ?, has_structure = 1, smiles_source = 'pubchem_live'
                        WHERE inci_name = ?
                        """,
                        (smi_v, inci_k),
                    )
        if resolved_smiles_map:
            conn.commit()
            for _, ent in fetched_entries:
                if ent and ent["inci_name"] in resolved_smiles_map:
                    ent["canonical_smiles"] = resolved_smiles_map[ent["inci_name"]]

    results: List[IngredientResult] = []
    analyzed_count = 0
    unmapped_count = 0
    effective_shap_limit = (
        1 if len(resolved_pairs) > 12 else shap_endpoints_limit
    )

    for token, entry in fetched_entries:
        if entry is None:
            unmapped_count += 1
            results.append(
                IngredientResult(
                    input_name=token,
                    status="unmapped_not_found",
                    reason=UNMAPPED_REASONS["unmapped_not_found"],
                )
            )
            continue

        functions = json.loads(entry["functions_json"] or "[]")
        reg_info = RegulatoryInfo(
            functions=functions,
            eu_cosing_note=entry["eu_cosing_note"]
            or "No specific annex restrictions recorded.",
        )
        sub_type = entry["substance_type"]
        smiles = entry["canonical_smiles"]

        if sub_type != "discrete_candidate":
            unmapped_count += 1
            results.append(
                IngredientResult(
                    input_name=token,
                    inci_name=entry["inci_name"],
                    cas_number=entry["cas_number"],
                    status=sub_type,
                    regulatory_info=reg_info,
                    reason=UNMAPPED_REASONS.get(sub_type, "Excluded from SMILES prediction."),
                )
            )
            continue

        if not smiles:
            unmapped_count += 1
            results.append(
                IngredientResult(
                    input_name=token,
                    inci_name=entry["inci_name"],
                    cas_number=entry["cas_number"],
                    status="unmapped_no_structure",
                    regulatory_info=reg_info,
                    reason=UNMAPPED_REASONS["unmapped_no_structure"],
                )
            )
            continue

        try:
            ml_out = predict_and_explain_smiles(
                smiles=smiles,
                top_k_shap=top_k_shap,
                shap_endpoints_limit=effective_shap_limit,
            )
        except ApiError:
            raise
        except Exception as exc:
            raise ApiError(
                500,
                "MODEL_INFERENCE_ERROR",
                f"Inference error while processing {entry['inci_name']}.",
            ) from exc

        analyzed_count += 1
        results.append(
            IngredientResult(
                input_name=token,
                inci_name=entry["inci_name"],
                cas_number=entry["cas_number"],
                status="analyzed",
                canonical_smiles=smiles,
                regulatory_info=reg_info,
                applicability_domain=ml_out["applicability_domain"],
                predictions=ml_out["predictions"],
            )
        )

    per_alerts, pers_meta = evaluate_personalization(results, active_profile)
    for res_item, alerts in zip(results, per_alerts):
        res_item.personal_alerts = [PersonalAlert(**a) for a in alerts]

    personalized_summary = PersonalizedSummary(
        profile_active=pers_meta["profile_active"],
        skin_type=pers_meta["skin_type"],
        compatibility_score=pers_meta["compatibility_score"],
        verdict_level=pers_meta["verdict_level"],
        allergy_hits_count=pers_meta["allergy_hits_count"],
        avoid_hits_count=pers_meta["avoid_hits_count"],
        skin_concern_hits_count=pers_meta["skin_concern_hits_count"],
        highlights=[PersonalizedHighlight(**h) for h in pers_meta["highlights"]],
    )

    response = AnalyzeResponse(
        summary=AnalyzeSummary(
            total_parsed=len(resolved_pairs),
            analyzed_count=analyzed_count,
            unmapped_count=unmapped_count,
            disclaimer=DISCLAIMER_TEXT,
            personalized=personalized_summary,
            function_breakdown=pers_meta["function_breakdown"],
            pathway_peaks=pers_meta["pathway_peaks"],
        ),
        ingredients=results,
    )
    return response, len(resolved_pairs)


# --- Health & Metadata Endpoints ---


@router.get("/molecule/image")
async def get_molecule_image(smiles: str = Query(..., min_length=1, max_length=500)) -> Response:
    """Render a 2D chemical structure PNG from SMILES using RDKit."""
    clean_smi = smiles.strip()
    if clean_smi in state.img_cache:
        return Response(content=state.img_cache[clean_smi], media_type="image/png")

    mol = Chem.MolFromSmiles(clean_smi)
    if mol is None:
        raise ApiError(400, "INVALID_SMILES", "Could not parse SMILES for 2D structure rendering.")

    img = Draw.MolToImage(mol, size=(560, 300))
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    png_bytes = buf.getvalue()
    if len(state.img_cache) < 512:
        state.img_cache[clean_smi] = png_bytes
    return Response(content=png_bytes, media_type="image/png")


@router.get("/health", response_model=HealthResponse)
async def health_check() -> HealthResponse:
    return HealthResponse(
        status="healthy" if len(state.bundles) == len(TARGET_COLS) else "degraded",
        models_loaded=len(state.bundles),
        cosing_entries_count=state.cosing_count,
        products_count=state.products_count,
        api_version="1.1.0",
    )


@router.get("/ingredients/search", response_model=IngredientSearchResponse)
async def search_ingredients(
    q: str = Query(..., min_length=1, max_length=100),
    limit: int = Query(default=10, ge=1, le=25),
) -> IngredientSearchResponse:
    query_upper = q.strip().upper()
    conn = _get_db_conn()
    try:
        rows = conn.execute(
            """
            SELECT inci_name, cas_number, has_structure
            FROM cosing_ingredients
            WHERE inci_name LIKE ?
            ORDER BY
                CASE WHEN inci_name LIKE ? THEN 0 ELSE 1 END,
                has_structure DESC,
                LENGTH(inci_name) ASC
            LIMIT ?
            """,
            (f"%{query_upper}%", f"{query_upper}%", limit),
        ).fetchall()
    finally:
        conn.close()

    return IngredientSearchResponse(
        query=q,
        results=[
            IngredientSearchItem(
                inci_name=r["inci_name"],
                cas_number=r["cas_number"],
                has_structure=bool(r["has_structure"]),
            )
            for r in rows
        ],
    )


# --- User Authentication & Profile Endpoints ---


@router.post("/auth/register", response_model=AuthResponse)
async def register(payload: RegisterRequest) -> AuthResponse:
    conn = _get_db_conn()
    try:
        auth_data, err = register_user(
            conn,
            username=payload.username,
            password=payload.password,
            email=payload.email,
            full_name=payload.full_name,
            profile_data=payload.profile.model_dump() if payload.profile else None,
        )
        if err == "USERNAME_INVALID":
            raise ApiError(
                400,
                "USERNAME_INVALID",
                "Username must be 3-40 alphanumeric, '.', '_' or '-' characters.",
            )
        if err == "EMAIL_INVALID":
            raise ApiError(400, "EMAIL_INVALID", "Please enter a valid email address.")
        if err == "PASSWORD_WEAK":
            raise ApiError(
                400,
                "PASSWORD_WEAK",
                "Password must be at least 8 characters and include uppercase, lowercase, a digit, and a special character.",
            )
        if err == "USERNAME_EXISTS":
            raise ApiError(409, "USERNAME_EXISTS", "This username is already taken.")
        if err == "EMAIL_EXISTS":
            raise ApiError(409, "EMAIL_EXISTS", "This email is already registered.")
        assert auth_data is not None
        return AuthResponse(
            token=auth_data["token"],
            user=UserInfo(**auth_data["user"]),
            profile=UserProfileResponse(**auth_data["profile"]),
        )
    finally:
        conn.close()


@router.post("/auth/login", response_model=AuthResponse)
async def login(payload: LoginRequest) -> AuthResponse:
    conn = _get_db_conn()
    try:
        auth_data, err = login_user(conn, payload.identifier, payload.password)
        if err or auth_data is None:
            raise ApiError(401, "INVALID_CREDENTIALS", "Invalid username/email or password.")
        return AuthResponse(
            token=auth_data["token"],
            user=UserInfo(**auth_data["user"]),
            profile=UserProfileResponse(**auth_data["profile"]),
        )
    finally:
        conn.close()


@router.post("/auth/demo", response_model=AuthResponse)
async def demo_login() -> AuthResponse:
    conn = _get_db_conn()
    try:
        auth_data = login_or_create_demo_user(conn)
        return AuthResponse(
            token=auth_data["token"],
            user=UserInfo(**auth_data["user"]),
            profile=UserProfileResponse(**auth_data["profile"]),
        )
    finally:
        conn.close()


@router.post("/auth/logout")
async def logout(authorization: Optional[str] = Header(default=None)) -> Dict[str, bool]:
    conn = _get_db_conn()
    try:
        logout_token(conn, authorization)
        return {"ok": True}
    finally:
        conn.close()


@router.post("/auth/change-password")
async def change_password(
    payload: ChangePasswordRequest,
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, bool]:
    conn = _get_db_conn()
    try:
        user, _ = _require_auth(conn, authorization)
        err = change_user_password(
            conn,
            user_id=user["id"],
            current_password=payload.current_password,
            new_password=payload.new_password,
            current_auth_header=authorization,
        )
        if err == "DEMO_ACCOUNT_PROTECTED":
            raise ApiError(
                403,
                "DEMO_ACCOUNT_PROTECTED",
                "Demo account password cannot be modified.",
            )
        if err == "INVALID_CURRENT_PASSWORD":
            raise ApiError(400, "INVALID_CURRENT_PASSWORD", "Current password is incorrect.")
        if err == "PASSWORD_WEAK":
            raise ApiError(
                400,
                "PASSWORD_WEAK",
                "New password must be at least 8 characters with uppercase, lowercase, digit, and special character.",
            )
        return {"ok": True}
    finally:
        conn.close()


@router.delete("/auth/account")
async def delete_account(
    payload: Optional[DeleteAccountRequest] = None,
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, bool]:
    conn = _get_db_conn()
    try:
        user, _ = _require_auth(conn, authorization)
        err = delete_user_account(
            conn,
            user_id=user["id"],
            password=payload.password if payload else None,
        )
        if err == "DEMO_ACCOUNT_PROTECTED":
            raise ApiError(
                403,
                "DEMO_ACCOUNT_PROTECTED",
                "Shared demo account cannot be deleted.",
            )
        if err == "INVALID_CURRENT_PASSWORD":
            raise ApiError(400, "INVALID_CURRENT_PASSWORD", "Password confirmation is incorrect.")
        return {"deleted": True}
    finally:
        conn.close()


@router.get("/auth/me")
async def get_me(authorization: Optional[str] = Header(default=None)) -> Dict[str, Any]:
    conn = _get_db_conn()
    try:
        user, profile = _require_auth(conn, authorization)
        return {
            "user": UserInfo(**user).model_dump(),
            "profile": UserProfileResponse(**profile).model_dump(),
        }
    finally:
        conn.close()


@router.get("/profile", response_model=UserProfileResponse)
async def get_profile(authorization: Optional[str] = Header(default=None)) -> UserProfileResponse:
    conn = _get_db_conn()
    try:
        _, profile = _require_auth(conn, authorization)
        return UserProfileResponse(**profile)
    finally:
        conn.close()


@router.put("/profile", response_model=UserProfileResponse)
async def save_profile(
    payload: UserProfilePayload,
    authorization: Optional[str] = Header(default=None),
) -> UserProfileResponse:
    conn = _get_db_conn()
    try:
        user, _ = _require_auth(conn, authorization)
        updated = update_user_profile(conn, user["id"], payload.model_dump())
        return UserProfileResponse(**updated)
    finally:
        conn.close()


# --- Product Catalog Search (23,675+ products) ---


@router.get("/products/search", response_model=ProductSearchResponse)
async def catalog_search(
    q: str = Query(default="", max_length=120),
    limit: int = Query(default=40, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    with_images_only: bool = Query(default=False),
    category_group: Optional[str] = Query(default=None),
) -> ProductSearchResponse:
    conn = _get_db_conn()
    try:
        rows, total_matches = search_products(
            conn,
            q,
            limit=limit,
            offset=offset,
            with_images_only=with_images_only,
            category_group=category_group,
        )
        return ProductSearchResponse(
            query=q,
            total_returned=len(rows),
            total_matches=total_matches,
            results=[ProductCatalogItem(**r) for r in rows],
        )
    finally:
        conn.close()


def _validate_proxy_image_url(raw_url: str) -> str:
    """Strictly validate an Open Beauty Facts image URL against SSRF & parser ambiguities."""
    clean_url = raw_url.strip()
    if any(ch in clean_url for ch in ("\\", "\r", "\n", "\t", "\x00")):
        raise ApiError(400, "INVALID_IMAGE_HOST", "Only Open Beauty Facts image URLs are allowed.")
    parsed = urlparse(clean_url)
    if (
        parsed.scheme != "https"
        or (parsed.hostname or "").lower() not in ALLOWED_PROXY_HOSTS
        or parsed.username is not None
        or parsed.password is not None
        or parsed.port is not None
        or not parsed.path.startswith("/")
        or ".." in parsed.path
    ):
        raise ApiError(400, "INVALID_IMAGE_HOST", "Only Open Beauty Facts image URLs are allowed.")
    return clean_url


@router.get("/products/image-proxy")
async def proxy_product_image(url: str = Query(..., min_length=10, max_length=600)) -> Response:
    """Safely proxy Open Beauty Facts product photos for Web/iOS Safari PWA (strict host allowlist)."""
    clean_url = _validate_proxy_image_url(url)

    if clean_url in state.product_img_cache:
        img_bytes, content_type = state.product_img_cache[clean_url]
        return Response(
            content=img_bytes,
            media_type=content_type,
            headers={"Cache-Control": "public, max-age=86400"},
        )

    try:
        with requests.get(
            clean_url,
            headers={"User-Agent": "BeautyMe/1.0 (Web PWA; Capstone Project)"},
            timeout=6.0,
            allow_redirects=False,
            stream=True,
        ) as resp:
            if resp.status_code != 200:
                raise ApiError(404, "IMAGE_NOT_FOUND", "Product image could not be fetched.")
            ctype = resp.headers.get("content-type", "image/jpeg").split(";")[0].strip().lower()
            if ctype not in ALLOWED_PROXY_CONTENT_TYPES:
                raise ApiError(400, "INVALID_IMAGE_CONTENT", "Upstream did not return a supported raster image.")

            cl_str = resp.headers.get("content-length")
            if cl_str and cl_str.isdigit() and int(cl_str) > MAX_PROXY_IMAGE_BYTES:
                raise ApiError(413, "IMAGE_TOO_LARGE", "Upstream product image exceeds size limit.")

            chunks: List[bytes] = []
            total = 0
            for chunk in resp.iter_content(chunk_size=65536):
                if not chunk:
                    continue
                total += len(chunk)
                if total > MAX_PROXY_IMAGE_BYTES:
                    raise ApiError(413, "IMAGE_TOO_LARGE", "Upstream product image exceeds size limit.")
                chunks.append(chunk)
            content = b"".join(chunks)

        if not content:
            raise ApiError(404, "IMAGE_NOT_FOUND", "Product image could not be fetched.")
        if len(state.product_img_cache) >= 600:
            state.product_img_cache.clear()
        state.product_img_cache[clean_url] = (content, ctype)
        return Response(
            content=content,
            media_type=ctype,
            headers={
                "Cache-Control": "public, max-age=86400",
                "Content-Disposition": "inline",
            },
        )
    except ApiError:
        raise
    except Exception as exc:
        raise ApiError(502, "IMAGE_PROXY_ERROR", "Upstream image fetch failed.") from exc


@router.get("/products/categories", response_model=ProductCategoriesResponse)
async def catalog_categories(
    with_images_only: bool = Query(default=True),
) -> ProductCategoriesResponse:
    conn = _get_db_conn()
    try:
        return ProductCategoriesResponse(
            counts=get_category_counts(conn, with_images_only=with_images_only)
        )
    finally:
        conn.close()


@router.get("/favorites/products", response_model=FavoriteProductsResponse)
async def get_favorite_products(
    authorization: Optional[str] = Header(default=None),
) -> FavoriteProductsResponse:
    conn = _get_db_conn()
    try:
        user, _ = _require_auth(conn, authorization)
        items = list_favorite_products(conn, user["id"])
        return FavoriteProductsResponse(
            items=[ProductCatalogItem(**r) for r in items]
        )
    finally:
        conn.close()


@router.post("/favorites/products")
async def save_favorite_product(
    payload: FavoriteProductRequest,
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, Any]:
    conn = _get_db_conn()
    try:
        user, _ = _require_auth(conn, authorization)
        add_favorite_product(conn, user["id"], payload.model_dump())
        return {"ok": True, "barcode": payload.barcode}
    finally:
        conn.close()


@router.delete("/favorites/products/{barcode}")
async def delete_favorite_product(
    barcode: str,
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, Any]:
    conn = _get_db_conn()
    try:
        user, _ = _require_auth(conn, authorization)
        removed = remove_favorite_product(conn, user["id"], barcode)
        return {"deleted": removed, "barcode": barcode}
    finally:
        conn.close()


# --- Scan History & Favorites ("My Cosmetic Wardrobe") ---


@router.get("/history", response_model=ScanHistoryListResponse)
async def get_history(
    favorites_only: bool = Query(default=False),
    limit: int = Query(default=30, ge=1, le=100),
    authorization: Optional[str] = Header(default=None),
) -> ScanHistoryListResponse:
    conn = _get_db_conn()
    try:
        user, _ = _require_auth(conn, authorization)
        rows = list_user_scans(conn, user["id"], favorites_only=favorites_only, limit=limit)
        return ScanHistoryListResponse(items=[ScanHistoryItem(**r) for r in rows])
    finally:
        conn.close()


@router.get("/history/{scan_id}", response_model=ScanDetailResponse)
async def get_history_detail(
    scan_id: int,
    authorization: Optional[str] = Header(default=None),
) -> ScanDetailResponse:
    conn = _get_db_conn()
    try:
        user, _ = _require_auth(conn, authorization)
        detail = get_user_scan_detail(conn, user["id"], scan_id)
        if detail is None:
            raise ApiError(404, "SCAN_NOT_FOUND", "Saved scan was not found.")
        return ScanDetailResponse(
            id=detail["id"],
            product_name=detail["product_name"],
            brands=detail["brands"],
            barcode=detail["barcode"],
            raw_text=detail["raw_text"],
            is_favorite=detail["is_favorite"],
            created_at=detail["created_at"],
            analysis=AnalyzeResponse(**detail["analysis"]),
        )
    finally:
        conn.close()


@router.patch("/history/{scan_id}/favorite")
async def toggle_history_favorite(
    scan_id: int,
    payload: FavoriteToggleRequest,
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, Any]:
    conn = _get_db_conn()
    try:
        user, _ = _require_auth(conn, authorization)
        ok = toggle_scan_favorite(conn, user["id"], scan_id, payload.is_favorite)
        if not ok:
            raise ApiError(404, "SCAN_NOT_FOUND", "Saved scan was not found.")
        return {"id": scan_id, "is_favorite": payload.is_favorite}
    finally:
        conn.close()


@router.delete("/history")
async def clear_history(
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, Any]:
    conn = _get_db_conn()
    try:
        user, _ = _require_auth(conn, authorization)
        count = clear_user_history(conn, user["id"])
        return {"deleted_count": count}
    finally:
        conn.close()


@router.delete("/history/{scan_id}")
async def remove_history_item(
    scan_id: int,
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, bool]:
    conn = _get_db_conn()
    try:
        user, _ = _require_auth(conn, authorization)
        ok = delete_user_scan(conn, user["id"], scan_id)
        if not ok:
            raise ApiError(404, "SCAN_NOT_FOUND", "Saved scan was not found.")
        return {"deleted": True}
    finally:
        conn.close()


# --- OCR Image Enhancement & Normalization ---


def _apply_local_clahe(img_pil: Image.Image) -> Image.Image:
    """Apply local tile-by-tile CLAHE in LAB space so curved bottle glare & shadows stay legible."""
    img_rgb = np.array(img_pil.convert("RGB"))
    lab = cv2.cvtColor(img_rgb, cv2.COLOR_RGB2LAB)
    l_chan, a_chan, b_chan = cv2.split(lab)
    clahe = cv2.createCLAHE(clipLimit=1.8, tileGridSize=(8, 8))
    l_eq = clahe.apply(l_chan)
    merged = cv2.merge((l_eq, a_chan, b_chan))
    out_rgb = cv2.cvtColor(merged, cv2.COLOR_LAB2RGB)
    blurred = cv2.GaussianBlur(out_rgb, (0, 0), 1.2)
    sharpened = cv2.addWeighted(out_rgb, 1.35, blurred, -0.35, 0)
    return Image.fromarray(sharpened)


def _extract_rapidocr_text(img_pil: Image.Image) -> str:
    """Run PaddleOCR v4 DBNet (RapidOCR) sorting detected boxes top-to-bottom, left-to-right."""
    if state.rapid_ocr is None:
        return ""
    img_bgr = cv2.cvtColor(np.array(img_pil.convert("RGB")), cv2.COLOR_RGB2BGR)
    res, _ = state.rapid_ocr(img_bgr)
    if not res:
        return ""

    items = []
    for box, txt, score in res:
        if not txt or float(score) < 0.35:
            continue
        ys = [pt[1] for pt in box]
        xs = [pt[0] for pt in box]
        y_c = sum(ys) / 4.0
        h = max(max(ys) - min(ys), 8.0)
        x_l = min(xs)
        items.append((y_c, x_l, h, txt.strip()))

    items.sort(key=lambda item: item[0])
    rows: List[List[Tuple[float, float, float, str]]] = []
    for it in items:
        if not rows:
            rows.append([it])
        else:
            prev_y = sum(x[0] for x in rows[-1]) / len(rows[-1])
            prev_h = sum(x[2] for x in rows[-1]) / len(rows[-1])
            if abs(it[0] - prev_y) <= 0.65 * prev_h:
                rows[-1].append(it)
            else:
                rows.append([it])

    lines = []
    for r in rows:
        r.sort(key=lambda x: x[1])
        lines.append(" ".join(x[3] for x in r))
    return "\n".join(lines)


def _decode_safe_image(b64_payload: str) -> Image.Image:
    """Decode base64 image with strict byte & pixel limits (blocks decompression bombs)."""
    raw_bytes = base64.b64decode(b64_payload, validate=True)
    if not raw_bytes or len(raw_bytes) > MAX_UPLOAD_IMAGE_BYTES:
        raise ValueError("Image exceeds 5 MB limit.")
    img = Image.open(io.BytesIO(raw_bytes))
    img = ImageOps.exif_transpose(img)
    w, h = img.size
    if w <= 0 or h <= 0 or (w * h) > 25_000_000:
        raise ValueError("Image resolution exceeds safe limits.")
    if max(w, h) > MAX_IMAGE_DIMENSION:
        scale = MAX_IMAGE_DIMENSION / float(max(w, h))
        img = img.resize(
            (max(1, int(w * scale)), max(1, int(h * scale))),
            resample=Image.Resampling.LANCZOS,
        )
    return img


@router.post("/ocr/enhance", response_model=OcrEnhanceResponse)
async def enhance_ocr_image(payload: OcrEnhanceRequest) -> OcrEnhanceResponse:
    """Enhance a cropped cosmetic label image using local CLAHE (preserving curved highlights/shadows)."""
    try:
        img = _decode_safe_image(payload.image_base64)

        w, h = img.size
        if w < 1400 and w > 0:
            scale = min(2.0, 1600.0 / w)
            img = img.resize(
                (int(w * scale), int(h * scale)),
                resample=Image.Resampling.LANCZOS,
            )

        enhanced = _apply_local_clahe(img)
        out_buf = io.BytesIO()
        enhanced.save(out_buf, format="JPEG", quality=95)
        encoded = base64.b64encode(out_buf.getvalue()).decode("ascii")
        return OcrEnhanceResponse(image_base64=encoded)
    except Exception as exc:
        raise ApiError(400, "IMAGE_ENHANCE_ERROR", "Failed to process the uploaded image.") from exc


@router.get("/barcode/{code}", response_model=BarcodeLookupResponse)
async def lookup_barcode(code: str) -> BarcodeLookupResponse:
    """Look up product INCI ingredients from local SQLite cache, Open Beauty Facts, Open Food Facts, and Open Products Facts."""
    clean_code = re.sub(r"[^0-9A-Za-z]", "", code.strip())
    if not clean_code:
        return BarcodeLookupResponse(found=False, barcode=code)

    conn = _get_db_conn()
    try:
        row = conn.execute(
            "SELECT product_name, brands, ingredients_text, source FROM product_barcodes WHERE barcode = ?",
            (clean_code,),
        ).fetchone()
        if row is not None and row["ingredients_text"]:
            resolved = state.ocr_matcher.resolve_tokens(row["ingredients_text"])
            matched_count = sum(1 for _, inci in resolved if inci is not None)
            normalized_items = [
                inci if inci is not None else orig for orig, inci in resolved
            ]
            return BarcodeLookupResponse(
                found=True,
                barcode=clean_code,
                product_name=row["product_name"],
                brands=row["brands"],
                ingredients_text=", ".join(normalized_items),
                total_count=len(resolved),
                matched_count=matched_count,
                source=row["source"] or "Local Barcode DB",
            )
    finally:
        conn.close()

    headers = {"User-Agent": "BeautyMe-Capstone/1.1"}
    fields = "product_name,product_name_tr,brands,ingredients_text,ingredients_text_en,ingredients_text_tr,ingredients_text_de,ingredients_text_fr,ingredients,image_front_small_url,image_small_url,main_category_en"
    sources = [
        ("Open Beauty Facts", f"https://world.openbeautyfacts.org/api/v2/product/{clean_code}.json?fields={fields}"),
        ("Open Food Facts", f"https://world.openfoodfacts.org/api/v2/product/{clean_code}.json?fields={fields}"),
        ("Open Products Facts", f"https://world.openproductsfacts.org/api/v2/product/{clean_code}.json?fields={fields}"),
    ]

    for source_name, url in sources:
        try:
            resp = requests.get(url, headers=headers, timeout=6.0)
            if resp.status_code != 200:
                continue
            data = resp.json()
            if data.get("status") != 1 or not data.get("product"):
                continue

            prod = data["product"]
            raw_ing = (
                prod.get("ingredients_text_en")
                or prod.get("ingredients_text")
                or prod.get("ingredients_text_tr")
                or prod.get("ingredients_text_de")
                or prod.get("ingredients_text_fr")
                or ""
            ).strip()

            if not raw_ing and isinstance(prod.get("ingredients"), list):
                parts = [
                    str(item.get("text", "")).strip()
                    for item in prod["ingredients"]
                    if isinstance(item, dict) and item.get("text")
                ]
                raw_ing = ", ".join(parts)

            if not raw_ing:
                pname = (prod.get("product_name") or "").strip()
                pbrand = (prod.get("brands") or "").split(",")[0].strip()
                if len(pname) >= 4:
                    conn_bridge = _get_db_conn()
                    try:
                        like_q = f"%{pname}%"
                        bridge_row = conn_bridge.execute(
                            """
                            SELECT ingredients_text FROM product_barcodes
                            WHERE product_name LIKE ? AND LENGTH(ingredients_text) > 15
                            LIMIT 1
                            """,
                            (like_q,),
                        ).fetchone()
                        if bridge_row is None and pbrand and len(pname.split()) >= 2:
                            short_name = " ".join(pname.split()[:2])
                            bridge_row = conn_bridge.execute(
                                """
                                SELECT ingredients_text FROM product_barcodes
                                WHERE brands LIKE ? AND product_name LIKE ? AND LENGTH(ingredients_text) > 15
                                LIMIT 1
                                """,
                                (f"%{pbrand}%", f"%{short_name}%"),
                            ).fetchone()
                        if bridge_row is not None:
                            raw_ing = bridge_row["ingredients_text"]
                    finally:
                        conn_bridge.close()

            if not raw_ing:
                continue

            resolved = state.ocr_matcher.resolve_tokens(raw_ing)
            matched_count = sum(1 for _, inci in resolved if inci is not None)
            normalized_items = [
                inci if inci is not None else orig for orig, inci in resolved
            ]
            norm_text = ", ".join(normalized_items)

            conn_save = _get_db_conn()
            try:
                conn_save.execute(
                    """
                    INSERT OR IGNORE INTO product_barcodes (barcode, product_name, brands, ingredients_text, source)
                    VALUES (?, ?, ?, ?, ?)
                    """,
                    (
                        clean_code,
                        prod.get("product_name") or None,
                        prod.get("brands") or None,
                        norm_text,
                        source_name,
                    ),
                )
                conn_save.commit()
            finally:
                conn_save.close()

            return BarcodeLookupResponse(
                found=True,
                barcode=clean_code,
                product_name=prod.get("product_name") or None,
                brands=prod.get("brands") or None,
                ingredients_text=norm_text,
                total_count=len(resolved),
                matched_count=matched_count,
                source=source_name,
            )
        except Exception:
            continue

    return BarcodeLookupResponse(found=False, barcode=clean_code)


@router.post("/barcode/register", response_model=BarcodeLookupResponse)
async def register_barcode(payload: BarcodeRegisterRequest) -> BarcodeLookupResponse:
    """Save a newly scanned barcode + OCR ingredient list into the local SQLite database."""
    clean_code = re.sub(r"[^0-9A-Za-z]", "", payload.barcode.strip())
    resolved = state.ocr_matcher.resolve_tokens(payload.raw_text)
    if not clean_code or not resolved:
        return BarcodeLookupResponse(found=False, barcode=payload.barcode)

    matched_count = sum(1 for _, inci in resolved if inci is not None)
    normalized_items = [inci if inci is not None else orig for orig, inci in resolved]
    norm_text = ", ".join(normalized_items)

    conn = _get_db_conn()
    try:
        existing = conn.execute(
            "SELECT source FROM product_barcodes WHERE barcode = ?",
            (clean_code,),
        ).fetchone()
        if existing is not None and (existing["source"] or "") != "User / Local DB":
            raise ApiError(
                409,
                "BARCODE_PROTECTED",
                "Verified catalog barcode entries cannot be overwritten.",
            )

        if existing is None:
            conn.execute(
                """
                INSERT INTO product_barcodes (barcode, product_name, brands, ingredients_text, source)
                VALUES (?, ?, ?, ?, ?)
                """,
                (
                    clean_code,
                    payload.product_name or "Kaydedilen Ürün",
                    payload.brands,
                    norm_text,
                    "User / Local DB",
                ),
            )
        else:
            conn.execute(
                """
                UPDATE product_barcodes
                SET product_name = ?, brands = ?, ingredients_text = ?
                WHERE barcode = ? AND source = 'User / Local DB'
                """,
                (
                    payload.product_name or "Kaydedilen Ürün",
                    payload.brands,
                    norm_text,
                    clean_code,
                ),
            )
        conn.commit()
    finally:
        conn.close()

    return BarcodeLookupResponse(
        found=True,
        barcode=clean_code,
        product_name=payload.product_name or "Kaydedilen Ürün",
        brands=payload.brands,
        ingredients_text=norm_text,
        total_count=len(resolved),
        matched_count=matched_count,
        source="User / Local DB",
    )


@router.post("/ocr/normalize", response_model=OcrNormalizeResponse)
async def normalize_ocr_text(payload: OcrNormalizeRequest) -> OcrNormalizeResponse:
    """Fuse on-device ML Kit text + server-side PaddleOCR v4 (RapidOCR) against 24k CosIng INCI names."""
    primary_resolved = state.ocr_matcher.resolve_tokens(
        payload.raw_text, drop_unmatched_ocr_noise=True
    )
    seen_matched: set[str] = {
        inci for _, inci in primary_resolved if inci is not None
    }
    combined_resolved: List[Tuple[str, Optional[str]]] = list(primary_resolved)

    if payload.image_base64:
        try:
            img = _decode_safe_image(payload.image_base64)
            rapid_raw = _extract_rapidocr_text(img)
            if rapid_raw:
                for orig, inci in state.ocr_matcher.resolve_tokens(
                    rapid_raw, drop_unmatched_ocr_noise=True
                ):
                    if inci is not None and inci not in seen_matched:
                        seen_matched.add(inci)
                        combined_resolved.append((orig, inci))
        except Exception:
            pass

    verified_incis = [inci for _, inci in combined_resolved if inci is not None]
    if not verified_incis:
        return OcrNormalizeResponse(
            normalized_text="",
            total_count=0,
            matched_count=0,
            unmatched_count=0,
        )

    return OcrNormalizeResponse(
        normalized_text=", ".join(verified_incis),
        total_count=len(verified_incis),
        matched_count=len(verified_incis),
        unmatched_count=0,
    )


# --- Core Ingredient Analysis & Comparison Endpoints ---


@router.post("/analyze", response_model=AnalyzeResponse)
async def analyze_ingredients(
    payload: AnalyzeRequest,
    authorization: Optional[str] = Header(default=None),
) -> AnalyzeResponse:
    conn = _get_db_conn()
    try:
        auth = authenticate_token(conn, authorization)
        active_profile: Optional[Dict[str, Any]] = None
        if payload.profile_override is not None:
            active_profile = payload.profile_override.model_dump()
        elif auth is not None:
            active_profile = auth[1]

        response, _ = _run_analysis_pipeline(
            conn=conn,
            raw_text=payload.raw_text,
            top_k_shap=payload.top_k_shap,
            shap_endpoints_limit=payload.shap_endpoints_limit,
            active_profile=active_profile,
        )

        if auth is not None and payload.save_to_history:
            user_dict, _ = auth
            scan_id = save_user_scan(
                conn=conn,
                user_id=user_dict["id"],
                raw_text=payload.raw_text,
                response_dict=response.model_dump(),
                product_name=payload.product_name,
                brands=payload.brands,
                barcode=payload.barcode,
            )
            response.summary.scan_id = scan_id

        return response
    finally:
        conn.close()


def _summarize_for_compare(
    name: str, res: AnalyzeResponse
) -> ComparedProductMetrics:
    in_domain = 0
    high_sig = 0
    mod_high_sig = 0
    nr_peak = 0.0
    sr_peak = 0.0
    incis: List[str] = []

    for ing in res.ingredients:
        incis.append(ing.inci_name or ing.input_name.upper())
        if not ing.predictions:
            continue
        if ing.applicability_domain and ing.applicability_domain.in_domain:
            in_domain += 1
        top_p = ing.predictions[0]
        if top_p.probability >= 0.70:
            high_sig += 1
        elif top_p.probability >= 0.45:
            mod_high_sig += 1
        for p in ing.predictions:
            if p.target.startswith("NR-") and p.probability > nr_peak:
                nr_peak = p.probability
            elif p.target.startswith("SR-") and p.probability > sr_peak:
                sr_peak = p.probability

    analyzed = max(res.summary.analyzed_count, 1)
    pers = res.summary.personalized
    return ComparedProductMetrics(
        name=name,
        total_parsed=res.summary.total_parsed,
        analyzed_count=res.summary.analyzed_count,
        unmapped_count=res.summary.unmapped_count,
        in_domain_count=in_domain,
        in_domain_ratio=round(in_domain / analyzed, 3),
        compatibility_score=pers.compatibility_score if pers else 100,
        verdict_level=pers.verdict_level if pers else "suitable",
        allergy_hits_count=pers.allergy_hits_count if pers else 0,
        avoid_hits_count=pers.avoid_hits_count if pers else 0,
        high_signal_count=high_sig,
        moderate_high_count=mod_high_sig,
        nr_peak_probability=round(nr_peak, 4),
        sr_peak_probability=round(sr_peak, 4),
        pathway_peaks=res.summary.pathway_peaks,
        function_breakdown=res.summary.function_breakdown,
        ingredients_inci=incis,
    )


@router.post("/compare", response_model=CompareResponse)
async def compare_products(
    payload: CompareRequest,
    authorization: Optional[str] = Header(default=None),
) -> CompareResponse:
    """Compare two cosmetic formulations side-by-side under the user's personal profile."""
    conn = _get_db_conn()
    try:
        auth = authenticate_token(conn, authorization)
        active_profile: Optional[Dict[str, Any]] = None
        if payload.profile_override is not None:
            active_profile = payload.profile_override.model_dump()
        elif auth is not None:
            active_profile = auth[1]

        res_a, _ = _run_analysis_pipeline(
            conn=conn,
            raw_text=payload.product_a.raw_text,
            top_k_shap=3,
            shap_endpoints_limit=1,
            active_profile=active_profile,
        )
        res_b, _ = _run_analysis_pipeline(
            conn=conn,
            raw_text=payload.product_b.raw_text,
            top_k_shap=3,
            shap_endpoints_limit=1,
            active_profile=active_profile,
        )

        m_a = _summarize_for_compare(payload.product_a.name.strip(), res_a)
        m_b = _summarize_for_compare(payload.product_b.name.strip(), res_b)

        set_a = set(m_a.ingredients_inci)
        set_b = set(m_b.ingredients_inci)
        shared = sorted(set_a & set_b)
        only_a = [x for x in m_a.ingredients_inci if x not in set_b]
        only_b = [x for x in m_b.ingredients_inci if x not in set_a]

        # Transparent winner determination: personalized fit first, then fewer Tox21 high-signal flags
        key_a = (m_a.compatibility_score, -m_a.allergy_hits_count, -m_a.high_signal_count, -m_a.nr_peak_probability)
        key_b = (m_b.compatibility_score, -m_b.allergy_hits_count, -m_b.high_signal_count, -m_b.nr_peak_probability)

        if key_a > key_b:
            pick = "A"
            reason_en = (
                f"{m_a.name} aligns better with your profile ({m_a.compatibility_score}% fit "
                f"vs {m_b.compatibility_score}%) with {m_a.high_signal_count} high-signal compound(s)."
            )
            reason_tr = (
                f"{m_a.name} profilinizle daha uyumlu (%{m_a.compatibility_score} uyum "
                f"ve %{m_b.compatibility_score} karşısında, {m_a.high_signal_count} yüksek sinyalli bileşen)."
            )
        elif key_b > key_a:
            pick = "B"
            reason_en = (
                f"{m_b.name} aligns better with your profile ({m_b.compatibility_score}% fit "
                f"vs {m_a.compatibility_score}%) with {m_b.high_signal_count} high-signal compound(s)."
            )
            reason_tr = (
                f"{m_b.name} profilinizle daha uyumlu (%{m_b.compatibility_score} uyum "
                f"ve %{m_a.compatibility_score} karşısında, {m_b.high_signal_count} yüksek sinyalli bileşen)."
            )
        else:
            pick = "tie"
            reason_en = "Both formulations achieved identical personalized compatibility and Tox21 signal profiles."
            reason_tr = "Her iki ürün de profilinizle ve Tox21 sinyal profiliyle eşit uyum puanı aldı."

        return CompareResponse(
            product_a=m_a,
            product_b=m_b,
            shared_ingredients=shared,
            only_a_ingredients=only_a,
            only_b_ingredients=only_b,
            recommended_pick=pick,
            summary_reason_en=reason_en,
            summary_reason_tr=reason_tr,
        )
    finally:
        conn.close()


app.include_router(router)

# Serve Flutter Web / iOS Safari PWA on '/' when compiled build is available
for _web_dir in (BACKEND_DIR / "web_dist", BACKEND_DIR.parent / "mobile_app" / "build" / "web"):
    if _web_dir.exists() and (_web_dir / "index.html").exists():
        app.mount("/", StaticFiles(directory=str(_web_dir), html=True), name="web_pwa")
        break
