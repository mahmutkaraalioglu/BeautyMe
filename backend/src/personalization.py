"""Personalized allergy, skin profile, endocrine check, and formulation summary engine."""

from __future__ import annotations

from typing import Any, Dict, List, Optional, Tuple


EU_FRAGRANCE_ALLERGENS: set[str] = {
    "PARFUM",
    "FRAGRANCE",
    "AROMA",
    "LINALOOL",
    "LIMONENE",
    "CITRONELLOL",
    "GERANIOL",
    "HEXYL CINNAMAL",
    "BENZYL SALICYLATE",
    "COUMARIN",
    "EUGENOL",
    "CITRAL",
    "ALPHA-ISOMETHYL IONONE",
    "BENZYL ALCOHOL",
    "BENZYL BENZOATE",
    "ISOEUGENOL",
    "CINNAMAL",
    "CINNAMYL ALCOHOL",
    "ANISE ALCOHOL",
    "FARNESOL",
    "HYDROXYCITRONELLAL",
    "AMYL CINNAMAL",
    "BUTYLPHENYL METHYLPROPIONAL",
    "LINALYL ACETATE",
}

SULFATE_SURFACTANTS: set[str] = {
    "SODIUM LAURYL SULFATE",
    "SODIUM LAURETH SULFATE",
    "AMMONIUM LAURYL SULFATE",
    "AMMONIUM LAURETH SULFATE",
    "SODIUM COCO-SULFATE",
    "TEA-LAURYL SULFATE",
}

DRYING_ALCOHOLS: set[str] = {
    "ALCOHOL DENAT.",
    "ALCOHOL",
    "ISOPROPYL ALCOHOL",
    "SD ALCOHOL 40",
    "SD ALCOHOL 40-B",
    "SD ALCOHOL 3-A",
    "METHANOL",
}

CHEMICAL_UV_FILTERS: set[str] = {
    "HOMOSALATE",
    "ETHYLHEXYL METHOXYCINNAMATE",
    "OCTINOXATE",
    "OCTOCRYLENE",
    "BUTYL METHOXYDIBENZOYLMETHANE",
    "AVOBENZONE",
    "BENZOPHENONE-3",
    "OXYBENZONE",
    "ETHYLHEXYL SALICYLATE",
    "OCTISALATE",
    "PHENYLBENZIMIDAZOLE SULFONIC ACID",
    "ENSULIZOLE",
    "ETHYLHEXYL TRIAZONE",
    "BIS-ETHYLHEXYLOXYPHENOL METHOXYPHENYL TRIAZINE",
    "DIETHYLAMINO HYDROXYBENZOYL HEXYL BENZOATE",
    "ISOAMYL P-METHOXYCINNAMATE",
}

FORMALDEHYDE_RELEASERS: set[str] = {
    "DMDM HYDANTOIN",
    "IMIDAZOLIDINYL UREA",
    "DIAZOLIDINYL UREA",
    "QUATERNIUM-15",
    "2-BROMO-2-NITROPROPANE-1,3-DIOL",
    "BRONOPOL",
    "SODIUM HYDROXYMETHYLGLYCINATE",
}

ACNE_COMEDOGENIC: set[str] = {
    "ISOPROPYL MYRISTATE",
    "ISOPROPYL PALMITATE",
    "ISOPROPYL ISOSTEARATE",
    "COCOS NUCIFERA OIL",
    "COCOS NUCIFERA",
    "COCONUT OIL",
    "MYRISTYL MYRISTATE",
    "ETHYLHEXYL PALMITATE",
    "LANOLIN",
    "ACETYLATED LANOLIN",
    "OLEIC ACID",
    "LAURIC ACID",
    "STEARIC ACID",
    "BUTYL STEARATE",
    "WHEAT GERM OIL",
}

SENSITIVE_IRRITANTS: set[str] = {
    "METHYLISOTHIAZOLINONE",
    "METHYLCHLOROISOTHIAZOLINONE",
    "MENTHOL",
    "CAMPHOR",
    "MENTHA PIPERITA OIL",
    "CITRUS LIMON PEEL OIL",
    "CITRUS AURANTIUM DULCIS PEEL OIL",
    "EUCALYPTUS GLOBULUS LEAF OIL",
    "SODIUM LAURYL SULFATE",
    "ALCOHOL DENAT.",
}

ENDOCRINE_TARGETS: set[str] = {
    "NR-ER",
    "NR-ER-LBD",
    "NR-AR",
    "NR-AR-LBD",
    "NR-Aromatase",
}


def _is_pure_fragrance(funcs: List[str], inci_upper: str) -> bool:
    """Identify true fragrance/perfuming substances without misclassifying functional solvents like Glycerin."""
    if inci_upper in EU_FRAGRANCE_ALLERGENS:
        return True
    if any(k in inci_upper for k in ("PARFUM", "FRAGRANCE", "AROMA")):
        return True
    if not funcs:
        return False
    upper_funcs = {f.upper().strip() for f in funcs if f}
    if "PERFUMING" not in upper_funcs and "FRAGRANCE" not in upper_funcs:
        return False
    # Exclude multi-purpose humectants/solvents/surfactants (e.g., Glycerin has HUMECTANT + PERFUMING in CosIng)
    non_fragrance_roles = {
        "HUMECTANT",
        "SOLVENT",
        "EMULSIFYING",
        "SURFACTANT",
        "CLEANSING",
        "VISCOSITY CONTROLLING",
        "SKIN CONDITIONING",
        "EMOLLIENT",
        "PRESERVATIVE",
        "ANTIOXIDANT",
        "UV ABSORBER",
        "UV FILTER",
    }
    return not bool(upper_funcs & non_fragrance_roles)


def _categorize_functions(funcs: List[str], inci_upper: str) -> str:
    """Group EU CosIng functions into clean high-level formulation buckets."""
    joined = " ".join(f.upper() for f in funcs)
    if any(k in joined for k in ("UV ABSORBER", "UV FILTER", "LIGHT STABILIZER")) or inci_upper in CHEMICAL_UV_FILTERS:
        return "UV Filter"
    if "PRESERVATIVE" in joined or "PARABEN" in inci_upper or inci_upper in ("PHENOXYETHANOL", "BENZYL ALCOHOL"):
        return "Preservative"
    if any(k in joined for k in ("HUMECTANT", "MOISTURISING")) or inci_upper in ("GLYCERIN", "SODIUM HYALURONATE", "PANTHENOL", "UREA"):
        return "Humectant"
    if _is_pure_fragrance(funcs, inci_upper):
        return "Fragrance"
    if any(k in joined for k in ("SURFACTANT", "EMULSIFYING", "CLEANSING", "FOAMING")):
        return "Surfactant"
    if "ANTIOXIDANT" in joined or inci_upper in ("TOCOPHEROL", "TOCOPHERYL ACETATE", "ASCORBIC ACID", "NIACINAMIDE"):
        return "Antioxidant / Active"
    if any(k in joined for k in ("EMOLLIENT", "SKIN CONDITIONING")) and "AQUA" not in inci_upper:
        return "Emollient"
    if "SOLVENT" in joined or inci_upper == "AQUA":
        return "Solvent"
    return "Other / Stabilizer"


def _matches_allergen(
    allergen_raw: str, inci_upper: str, input_upper: str, funcs: List[str]
) -> bool:
    allergen = allergen_raw.strip().upper()
    if not allergen:
        return False

    # Family expansion if the user enters a family keyword like FRAGRANCE or PARABEN
    if allergen in ("FRAGRANCE", "PARFUM", "PERFUME", "PARFUM / FRAGRANCE", "ESANS"):
        if _is_pure_fragrance(funcs, inci_upper):
            return True
    if allergen in ("PARABEN", "PARABENS"):
        if "PARABEN" in inci_upper:
            return True
    if allergen in ("SULFATE", "SULFATES", "SLS", "SLES"):
        if inci_upper in SULFATE_SURFACTANTS:
            return True
    if allergen in ("SILICONE", "SILICONES"):
        if inci_upper.endswith("METHICONE") or inci_upper.endswith("SILOXANE"):
            return True
    if allergen == inci_upper or allergen == input_upper:
        return True
    if len(allergen) >= 4 and (allergen in inci_upper or allergen in input_upper):
        return True
    return False


def _is_silicone(inci_upper: str) -> bool:
    return (
        inci_upper.endswith("METHICONE")
        or inci_upper.endswith("SILOXANE")
        or "DIMETHICONE" in inci_upper
    )


def evaluate_personalization(
    ingredients: List[Any],
    profile: Optional[Dict[str, Any]],
) -> Tuple[List[List[Dict[str, str]]], Dict[str, Any]]:
    """Evaluate per-ingredient alerts, formulation breakdown, pathway peaks, and compatibility score."""
    prof = profile or {}
    skin_type = str(prof.get("skin_type") or "normal").lower()
    skin_concerns = {str(c).lower() for c in (prof.get("skin_concerns") or [])}
    allergies = [str(a).strip() for a in (prof.get("allergies") or []) if str(a).strip()]
    avoid_groups = {str(g).lower() for g in (prof.get("avoid_groups") or [])}
    profile_active = bool(
        allergies
        or avoid_groups
        or skin_concerns
        or skin_type != "normal"
    )

    function_counts: Dict[str, int] = {}
    pathway_peaks: Dict[str, float] = {}
    per_ingredient_alerts: List[List[Dict[str, str]]] = []

    allergy_hits = 0
    avoid_hits = 0
    skin_concern_hits = 0
    high_ml_hits = 0
    mod_high_ml_hits = 0
    matched_allergen_names: List[str] = []
    matched_avoid_names: List[str] = []

    for ing in ingredients:
        # Support either Pydantic objects or dicts
        if hasattr(ing, "model_dump"):
            ing_dict = ing.model_dump()
        elif isinstance(ing, dict):
            ing_dict = ing
        else:
            ing_dict = ing.__dict__

        inci_upper = str(ing_dict.get("inci_name") or ing_dict.get("input_name") or "").upper()
        input_upper = str(ing_dict.get("input_name") or "").upper()
        reg = ing_dict.get("regulatory_info") or {}
        funcs = reg.get("functions") or []
        preds = ing_dict.get("predictions") or []
        ad = ing_dict.get("applicability_domain") or {}
        in_domain = bool(ad.get("in_domain", True))

        # 1. Track formulation breakdown & 12-pathway peak vector
        bucket = _categorize_functions(funcs, inci_upper)
        function_counts[bucket] = function_counts.get(bucket, 0) + 1

        max_prob_here = 0.0
        endocrine_peaks: List[Tuple[str, float]] = []
        for pred in preds:
            target = str(pred.get("target") or "")
            prob = float(pred.get("probability") or 0.0)
            if target:
                if prob > pathway_peaks.get(target, 0.0):
                    pathway_peaks[target] = round(prob, 4)
            if prob > max_prob_here:
                max_prob_here = prob
            if target in ENDOCRINE_TARGETS and prob >= 0.35:
                endocrine_peaks.append((target, prob))

        if preds and in_domain:
            if max_prob_here >= 0.70:
                high_ml_hits += 1
            elif max_prob_here >= 0.45:
                mod_high_ml_hits += 1

        alerts: List[Dict[str, str]] = []

        # 2. Declared personal allergies (CRITICAL)
        for allergen in allergies:
            if _matches_allergen(allergen, inci_upper, input_upper, funcs):
                allergy_hits += 1
                if inci_upper not in matched_allergen_names:
                    matched_allergen_names.append(inci_upper)
                alerts.append(
                    {
                        "severity": "critical",
                        "category": "allergy",
                        "code": "ALLERGY_MATCH",
                        "matched_rule": allergen.upper(),
                        "message_en": f"Matches your declared allergy ({allergen.upper()}).",
                        "message_tr": f"Bildirdiğiniz alerjiniz ({allergen.upper()}) ile eşleşiyor!",
                    }
                )
                break  # 1 allergy alert per ingredient is clear enough

        # 3. Free-From Avoid Groups (WARNING)
        avoid_checks = [
            (
                "parabens",
                "PARABEN" in inci_upper,
                "AVOID_PARABENS",
                "Paraben preference: Avoid parabens selected.",
                "Tercihiniz: Paraben içermeyen ürün seçiminize aykırı.",
            ),
            (
                "fragrance",
                _is_pure_fragrance(funcs, inci_upper),
                "AVOID_FRAGRANCE",
                "Fragrance preference: Fragrance/essential allergen detected.",
                "Tercihiniz: Parfüm ve esansiyel alerjenlerden kaçınma tercihinizle çakışıyor.",
            ),
            (
                "sulfates",
                inci_upper in SULFATE_SURFACTANTS,
                "AVOID_SULFATES",
                "Sulfate preference: Harsh sulfate surfactant detected.",
                "Tercihiniz: Sert sülfat (SLS/SLES) içermeme tercihinize aykırı.",
            ),
            (
                "drying_alcohols",
                inci_upper in DRYING_ALCOHOLS,
                "AVOID_DRYING_ALCOHOL",
                "Alcohol preference: Drying simple alcohol detected.",
                "Tercihiniz: Kurutucu alkollerden kaçınma tercihinize aykırı.",
            ),
            (
                "silicones",
                _is_silicone(inci_upper),
                "AVOID_SILICONES",
                "Silicone preference: Silicone polymer detected.",
                "Tercihiniz: Silikon içermeme tercihinize aykırı.",
            ),
            (
                "chemical_uv",
                inci_upper in CHEMICAL_UV_FILTERS,
                "AVOID_CHEMICAL_UV",
                "UV filter preference: Organic/chemical UV filter detected.",
                "Tercihiniz: Kimyasal UV filtresi içermeme tercihinize aykırı.",
            ),
            (
                "formaldehyde_releasers",
                inci_upper in FORMALDEHYDE_RELEASERS,
                "AVOID_FORMALDEHYDE",
                "Preservative preference: Formaldehyde-releasing preservative detected.",
                "Tercihiniz: Formaldehit salınımlı koruyuculardan kaçınma tercihinize aykırı.",
            ),
        ]
        for key, matched, code, msg_en, msg_tr in avoid_checks:
            if key in avoid_groups and matched:
                avoid_hits += 1
                if inci_upper not in matched_avoid_names:
                    matched_avoid_names.append(inci_upper)
                alerts.append(
                    {
                        "severity": "warning",
                        "category": "avoid_group",
                        "code": code,
                        "matched_rule": key,
                        "message_en": msg_en,
                        "message_tr": msg_tr,
                    }
                )

        # 4. Skin Type & Concerns (CAUTION / WARNING)
        if "acne_prone" in skin_concerns and inci_upper in ACNE_COMEDOGENIC:
            skin_concern_hits += 1
            alerts.append(
                {
                    "severity": "caution",
                    "category": "skin_type",
                    "code": "SKIN_ACNE_COMEDOGENIC",
                    "matched_rule": "acne_prone",
                    "message_en": "Acne-prone profile: May feel occlusive or comedogenic.",
                    "message_tr": "Akneye meyilli cilt profili: Gözenek tıkayıcı (komedojenik) etki gösterebilir.",
                }
            )

        if (
            skin_type in ("sensitive", "dry", "atopic")
            or "eczema_barrier" in skin_concerns
            or "rosacea_redness" in skin_concerns
        ):
            if (
                inci_upper in SENSITIVE_IRRITANTS
                or inci_upper in DRYING_ALCOHOLS
                or inci_upper in EU_FRAGRANCE_ALLERGENS
            ):
                # Avoid duplicating if fragrance avoid already warned loudly
                already_flagged = any(a["code"] == "AVOID_FRAGRANCE" for a in alerts)
                if not already_flagged:
                    skin_concern_hits += 1
                    alerts.append(
                        {
                            "severity": "caution",
                            "category": "skin_type",
                            "code": "SKIN_SENSITIVE_IRRITANT",
                            "matched_rule": skin_type,
                            "message_en": "Sensitive/dry skin profile: Potential barrier irritant or fragrance allergen.",
                            "message_tr": "Hassas/kuru cilt profili: Cilt bariyerini zorlayabilir veya tahriş/alerji tetikleyebilir.",
                        }
                    )

        # 5. Pregnancy / Hormonal Sensitivity + Tox21 Endocrine Receptors
        if (
            "pregnancy_nursing" in skin_concerns
            or "endocrine_focus" in skin_concerns
            or "endocrine_focus" in avoid_groups
        ) and endocrine_peaks:
            endocrine_peaks.sort(key=lambda x: x[1], reverse=True)
            top_ep, top_prob = endocrine_peaks[0]
            pct = int(round(top_prob * 100))
            skin_concern_hits += 1
            alerts.append(
                {
                    "severity": "warning",
                    "category": "endocrine",
                    "code": "ENDOCRINE_SENSITIVE_PATHWAY",
                    "matched_rule": top_ep,
                    "message_en": f"Pregnancy/Hormonal check: Tox21 {top_ep} signal at {pct}%.",
                    "message_tr": f"Hamilelik/Hormonal hassasiyet: Tox21 {top_ep} yolağında %{pct} sinyal öngörüldü.",
                }
            )

        per_ingredient_alerts.append(alerts)

    # Compute transparent 0-100 personalized compatibility score
    score = 100
    score -= allergy_hits * 35
    score -= avoid_hits * 15
    score -= skin_concern_hits * 10
    score -= high_ml_hits * 12
    score -= mod_high_ml_hits * 6
    score = max(0, min(100, score))

    if allergy_hits > 0 or score < 45:
        verdict_level = "avoid"
    elif score < 78 or avoid_hits > 0 or skin_concern_hits > 0:
        verdict_level = "caution"
    else:
        verdict_level = "suitable"

    highlights: List[Dict[str, str]] = []
    if allergy_hits > 0:
        joined = ", ".join(matched_allergen_names[:3])
        highlights.append(
            {
                "severity": "critical",
                "message_en": f"{allergy_hits} declared allergen match(es): {joined}",
                "message_tr": f"Profilinizde kayıtlı {allergy_hits} alerjen tespit edildi: {joined}",
            }
        )
    if avoid_hits > 0:
        joined = ", ".join(matched_avoid_names[:3])
        highlights.append(
            {
                "severity": "warning",
                "message_en": f"{avoid_hits} free-from preference conflict(s): {joined}",
                "message_tr": f"Kaçınma tercihlerinize uymayan {avoid_hits} bileşen: {joined}",
            }
        )
    if skin_concern_hits > 0:
        highlights.append(
            {
                "severity": "caution",
                "message_en": f"{skin_concern_hits} skin/hormonal sensitivity note(s) flagged.",
                "message_tr": f"Cilt tipi veya hormonal hassasiyetiniz için {skin_concern_hits} dikkat notu eklendi.",
            }
        )
    if not highlights:
        if profile_active:
            highlights.append(
                {
                    "severity": "ok",
                    "message_en": "No conflicts found with your allergies, skin type, or free-from filters.",
                    "message_tr": "Kayıtlı alerjileriniz, cilt tipiniz ve tercihlerinizle hiçbir çakışma bulunmadı.",
                }
            )
        else:
            highlights.append(
                {
                    "severity": "info",
                    "message_en": "Complete your Skin & Allergy profile to unlock personalized alerts.",
                    "message_tr": "Kişisel uyarılar için Cilt Profili ve Alerjen formunuzu doldurabilirsiniz.",
                }
            )

    summary_personalization = {
        "profile_active": profile_active,
        "skin_type": skin_type,
        "compatibility_score": score,
        "verdict_level": verdict_level,
        "allergy_hits_count": allergy_hits,
        "avoid_hits_count": avoid_hits,
        "skin_concern_hits_count": skin_concern_hits,
        "highlights": highlights,
        "function_breakdown": function_counts,
        "pathway_peaks": pathway_peaks,
    }
    return per_ingredient_alerts, summary_personalization
