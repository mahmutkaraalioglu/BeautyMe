"""Pydantic request and response schemas for CosmeticXAI API."""

from __future__ import annotations

from typing import Dict, List, Optional

from pydantic import BaseModel, Field


class HealthResponse(BaseModel):
    status: str
    models_loaded: int
    cosing_entries_count: int
    products_count: int = 0
    api_version: str = "1.1.0"


class IngredientSearchItem(BaseModel):
    inci_name: str
    cas_number: Optional[str] = None
    has_structure: bool


class IngredientSearchResponse(BaseModel):
    query: str
    results: List[IngredientSearchItem]


# --- User Auth & Personal Profile Schemas ---


class UserProfilePayload(BaseModel):
    full_name: Optional[str] = Field(default=None, max_length=120)
    age_group: str = Field(default="25-34", max_length=32)
    skin_type: str = Field(default="normal", max_length=32)
    skin_concerns: List[str] = Field(default_factory=list, max_length=50)
    allergies: List[str] = Field(default_factory=list, max_length=100)
    avoid_groups: List[str] = Field(default_factory=list, max_length=50)
    notes: str = Field(default="", max_length=1000)


class UserProfileResponse(UserProfilePayload):
    updated_at: Optional[str] = None


class UserInfo(BaseModel):
    id: int
    username: str
    email: Optional[str] = None
    full_name: Optional[str] = None
    is_demo: bool = False
    created_at: str


class RegisterRequest(BaseModel):
    username: str = Field(..., min_length=3, max_length=40)
    email: Optional[str] = Field(default=None, max_length=254)
    password: str = Field(..., min_length=1, max_length=128)
    full_name: Optional[str] = Field(default=None, max_length=120)
    profile: Optional[UserProfilePayload] = None


class LoginRequest(BaseModel):
    identifier: str = Field(..., min_length=1, max_length=254, description="Username or email address.")
    password: str = Field(..., min_length=1, max_length=128)


class AuthResponse(BaseModel):
    token: str
    user: UserInfo
    profile: UserProfileResponse


class ChangePasswordRequest(BaseModel):
    current_password: str = Field(..., min_length=1, max_length=128)
    new_password: str = Field(..., min_length=1, max_length=128)


class DeleteAccountRequest(BaseModel):
    password: Optional[str] = Field(default=None, max_length=128)


# --- Analysis & Personalization Schemas ---


class PersonalAlert(BaseModel):
    severity: str  # critical | warning | caution
    category: str  # allergy | avoid_group | skin_type | endocrine
    code: str
    matched_rule: str
    message_en: str
    message_tr: str


class PersonalizedHighlight(BaseModel):
    severity: str  # critical | warning | caution | ok | info
    message_en: str
    message_tr: str


class PersonalizedSummary(BaseModel):
    profile_active: bool = False
    skin_type: str = "normal"
    compatibility_score: int = 100
    verdict_level: str = "suitable"  # suitable | caution | avoid
    allergy_hits_count: int = 0
    avoid_hits_count: int = 0
    skin_concern_hits_count: int = 0
    highlights: List[PersonalizedHighlight] = Field(default_factory=list)


class AnalyzeRequest(BaseModel):
    raw_text: str = Field(..., max_length=20000, description="Comma or newline separated INCI ingredient list.")
    top_k_shap: int = Field(default=5, ge=1, le=20)
    shap_endpoints_limit: int = Field(
        default=3,
        ge=1,
        le=12,
        description="Compute local SHAP attributions for the top N highest-signal endpoints.",
    )
    product_name: Optional[str] = Field(default=None, max_length=200)
    brands: Optional[str] = Field(default=None, max_length=200)
    barcode: Optional[str] = Field(default=None, max_length=64)
    save_to_history: bool = True
    profile_override: Optional[UserProfilePayload] = None


class RegulatoryInfo(BaseModel):
    functions: List[str] = Field(default_factory=list)
    eu_cosing_note: str


class ApplicabilityDomainInfo(BaseModel):
    in_domain: bool
    max_tanimoto_similarity: float
    confidence_level: str
    warning_message: Optional[str] = None


class ShapContribution(BaseModel):
    feature: str
    feature_label: str
    value: float
    shap_value: float


class PredictionItem(BaseModel):
    target: str
    target_description: str
    probability: float
    signal_level: str
    threshold: float
    base_value: Optional[float] = None
    shap_contributions: List[ShapContribution] = Field(default_factory=list)


class IngredientResult(BaseModel):
    input_name: str
    inci_name: Optional[str] = None
    cas_number: Optional[str] = None
    status: str
    canonical_smiles: Optional[str] = None
    regulatory_info: Optional[RegulatoryInfo] = None
    applicability_domain: Optional[ApplicabilityDomainInfo] = None
    predictions: Optional[List[PredictionItem]] = None
    reason: Optional[str] = None
    personal_alerts: List[PersonalAlert] = Field(default_factory=list)


class AnalyzeSummary(BaseModel):
    total_parsed: int
    analyzed_count: int
    unmapped_count: int
    disclaimer: str
    personalized: Optional[PersonalizedSummary] = None
    function_breakdown: Dict[str, int] = Field(default_factory=dict)
    pathway_peaks: Dict[str, float] = Field(default_factory=dict)
    scan_id: Optional[int] = None


class AnalyzeResponse(BaseModel):
    summary: AnalyzeSummary
    ingredients: List[IngredientResult]


# --- Catalog, History & Product Comparison Schemas ---


class ProductCatalogItem(BaseModel):
    barcode: str
    product_name: str
    brands: Optional[str] = None
    ingredients_text: str
    ingredient_count: int
    source: Optional[str] = None
    image_url: Optional[str] = None
    category: Optional[str] = None


class ProductSearchResponse(BaseModel):
    query: str
    total_returned: int
    total_matches: int = 0
    results: List[ProductCatalogItem]


class ScanHistoryItem(BaseModel):
    id: int
    product_name: Optional[str] = None
    brands: Optional[str] = None
    barcode: Optional[str] = None
    raw_text: str
    compatibility_score: Optional[int] = None
    verdict_level: Optional[str] = None
    allergy_hits: int = 0
    analyzed_count: int = 0
    total_parsed: int = 0
    is_favorite: bool = False
    created_at: str


class ScanHistoryListResponse(BaseModel):
    items: List[ScanHistoryItem]


class ScanDetailResponse(BaseModel):
    id: int
    product_name: Optional[str] = None
    brands: Optional[str] = None
    barcode: Optional[str] = None
    raw_text: str
    is_favorite: bool = False
    created_at: str
    analysis: AnalyzeResponse


class FavoriteProductRequest(BaseModel):
    barcode: str = Field(..., min_length=1, max_length=64)
    product_name: str = Field(..., min_length=1, max_length=200)
    brands: Optional[str] = Field(default=None, max_length=200)
    ingredients_text: str = Field(..., min_length=1, max_length=20000)
    image_url: Optional[str] = Field(default=None, max_length=600)
    category: Optional[str] = Field(default=None, max_length=200)


class FavoriteProductsResponse(BaseModel):
    items: List[ProductCatalogItem]


class ProductCategoriesResponse(BaseModel):
    counts: Dict[str, int]


class FavoriteToggleRequest(BaseModel):
    is_favorite: bool


class CompareProductInput(BaseModel):
    name: str = Field(..., min_length=1, max_length=120)
    raw_text: str = Field(..., min_length=1, max_length=20000)


class CompareRequest(BaseModel):
    product_a: CompareProductInput
    product_b: CompareProductInput
    profile_override: Optional[UserProfilePayload] = None


class ComparedProductMetrics(BaseModel):
    name: str
    total_parsed: int
    analyzed_count: int
    unmapped_count: int
    in_domain_count: int
    in_domain_ratio: float
    compatibility_score: int
    verdict_level: str
    allergy_hits_count: int
    avoid_hits_count: int
    high_signal_count: int
    moderate_high_count: int
    nr_peak_probability: float
    sr_peak_probability: float
    pathway_peaks: Dict[str, float] = Field(default_factory=dict)
    function_breakdown: Dict[str, int] = Field(default_factory=dict)
    ingredients_inci: List[str] = Field(default_factory=list)


class CompareResponse(BaseModel):
    product_a: ComparedProductMetrics
    product_b: ComparedProductMetrics
    shared_ingredients: List[str] = Field(default_factory=list)
    only_a_ingredients: List[str] = Field(default_factory=list)
    only_b_ingredients: List[str] = Field(default_factory=list)
    recommended_pick: str  # "A" | "B" | "tie"
    summary_reason_en: str
    summary_reason_tr: str


# --- OCR & Barcode Schemas ---


class OcrNormalizeRequest(BaseModel):
    raw_text: str = Field(default="", max_length=20000)
    image_base64: Optional[str] = Field(default=None, max_length=7500000)


class OcrNormalizeResponse(BaseModel):
    normalized_text: str
    total_count: int
    matched_count: int
    unmatched_count: int


class OcrEnhanceRequest(BaseModel):
    image_base64: str = Field(..., min_length=1, max_length=7500000)


class OcrEnhanceResponse(BaseModel):
    image_base64: str


class BarcodeLookupResponse(BaseModel):
    found: bool
    barcode: str
    product_name: Optional[str] = None
    brands: Optional[str] = None
    ingredients_text: str = ""
    total_count: int = 0
    matched_count: int = 0
    source: Optional[str] = None


class BarcodeRegisterRequest(BaseModel):
    barcode: str = Field(..., min_length=1, max_length=64)
    product_name: Optional[str] = Field(default=None, max_length=200)
    brands: Optional[str] = Field(default=None, max_length=200)
    raw_text: str = Field(..., min_length=1, max_length=20000)
