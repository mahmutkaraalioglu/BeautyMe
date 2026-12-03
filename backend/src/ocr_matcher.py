"""OCR-resilient CosIng ingredient parser, sliding-window n-gram extractor, and fuzzy matcher."""

from __future__ import annotations

import difflib
import re
import sqlite3
from typing import Dict, List, Optional, Tuple


def compact_key(text: str) -> str:
    """Strip all non-alphanumeric characters for space/punctuation-insensitive lookup."""
    return re.sub(r"[^A-Z0-9]", "", text.upper())


def ocr_skeleton(compact: str) -> str:
    """Map visually confusable tiny-font OCR characters to a canonical skeleton."""
    table = str.maketrans(
        {
            "0": "O",
            "1": "I",
            "L": "I",
            "5": "S",
            "V": "Y",
            "8": "B",
        }
    )
    return compact.translate(table)


SHORT_OCR_ALIASES: Dict[str, str] = {
    "AQUE": "AQUA",
    "AOUA": "AQUA",
    "AGUA": "AQUA",
    "AOUE": "AQUA",
    "HATER": "AQUA",
    "WATER": "AQUA",
    "EAU": "AQUA",
    "PARFUN": "PARFUM",
    "PARFUMN": "PARFUM",
    "PARTUM": "PARFUM",
    "P4RFUM": "PARFUM",
    "FRAGRANCE": "PARFUM",
    "FARUSRGRANGE": "PARFUM",
    "URE4": "UREA",
    "TAIK": "TALC",
    "MIKA": "MICA",
    "ENILLIN": "VANILLIN",
    "ANILLIN": "VANILLIN",
    "XONTHOTGUM": "XANTHAN GUM",
    "XONTHANGUM": "XANTHAN GUM",
    "XANTHAN": "XANTHAN GUM",
    "XANTHANSN": "XANTHAN GUM",
    "XANTHANSAN": "XANTHAN GUM",
    "XAANTHANSN": "XANTHAN GUM",
    "BENZYLAICONDS": "BENZYL ALCOHOL",
    "BENZYLALCONOL": "BENZYL ALCOHOL",
    "UNALYLACETOTE": "LINALYL ACETATE",
    "LINALYLACETOTE": "LINALYL ACETATE",
    "PATHEWO": "PANTHENOL",
    "RRPANTHENOL": "PANTHENOL",
    "PANTHENO": "PANTHENOL",
    "PHENCKYETHAN": "PHENOXYETHANOL",
    "PENOVSTHANO": "PHENOXYETHANOL",
    "PHENOYETHA": "PHENOXYETHANOL",
    "ETHYLHEXYLGYCEN": "ETHYLHEXYLGLYCERIN",
    "AUURONCACID": "HYALURONIC ACID",
    "ALURONCAC": "HYALURONIC ACID",
    "MEHOXCNNABMATE": "ETHYLHEXYL METHOXYCINNAMATE",
    "BSETHYUHELOYPHENOLMETHO": "BIS-ETHYLHEXYLOXYPHENOL METHOXYPHENYL TRIAZINE",
    "ETYUYLYPENDLME": "BIS-ETHYLHEXYLOXYPHENOL METHOXYPHENYL TRIAZINE",
    "DIETHYAINDHYONGYROBEATE": "DIETHYLAMINO HYDROXYBENZOYL HEXYL BENZOATE",
    "CAMELLIASINENSISLEAF": "CAMELLIA SINENSIS LEAF EXTRACT",
    "ONCAPRYLMGARSON": "DICAPRYLYL CARBONATE",
    "ONCAPR": "DICAPRYLYL CARBONATE",
    "MRSTATE": "ISOPROPYL MYRISTATE",
    "STEAFATE": "GLYCERYL STEARATE",
}

MULTI_WORD_SUFFIXES: set[str] = {
    "ACID", "GUM", "EXTRACT", "OIL", "ALCOHOL", "STEARATE", "PALMITATE",
    "BENZOATE", "SULFATE", "OXIDE", "HYALURONATE", "ACETATE", "GLYCOL",
    "CARBONATE", "TRIAZINE", "TRIAZONE", "CINNAMATE", "SALICYLATE",
    "BUTTER", "WAX", "WATER", "POWDER", "COPOLYMER", "CROSSPOLYMER",
    "GLUCOSIDE", "HYDROXIDE", "CHLORIDE", "PHOSPHATE", "EDTA", "LEAF", "SEED",
}

# Known non-ingredient noise words from headers/packaging
NOISE_WORDS: set[str] = {
    "INGREDIENTS",
    "INGREDIENT",
    "ICINDEKILER",
    "INCI",
    "GDEKLERNGREDIENTSALE",
    "CONTAINS",
    "MAY",
    "CONTAIN",
    "AND",
    "WATER",  # handled if standalone, but stripped when glued to header
}


def parse_raw_tokens(raw_text: str) -> List[str]:
    """Split comma/newline/semicolon/dot-separated ingredient text into unique tokens."""
    if not raw_text or not raw_text.strip():
        return []

    cleaned_input = re.split(
        r"\b(?:art\.?\s*-\s*no|art\s+no|www\.|http|beiersdorf|made\s+in)\b",
        raw_text,
        flags=re.IGNORECASE,
    )[0]

    # Strip glued header prefixes like "GDEKLERNGREDIENTsALE " or "İÇİNDEKİLER/INGREDIENTS:"
    cleaned_input = re.sub(
        r"^[A-Za-zİıÇçĞğÖöŞşÜü/\-\s]*?(?:ingredients|[iİI][çÇc][iİI]ndek[iİI]ler)[A-Za-z]{0,4}\s*[:\-\.]?\s*",
        "",
        cleaned_input,
        flags=re.IGNORECASE,
    )

    protected = re.sub(r"\bDENAT\.", "DENAT__DOT__", cleaned_input, flags=re.IGNORECASE)
    raw_tokens = re.split(
        r"(?!(?<=\d),(?=\d)),|[;\n\r]+|(?<=[A-Za-z\)])\.\s+(?=[A-Za-z\(])|(?<=[A-Za-z\)])\.\s*(?=\()",
        protected,
    )
    seen = set()
    cleaned: List[str] = []
    for tok in raw_tokens:
        t = tok.replace("DENAT__DOT__", "DENAT.")
        t = re.sub(r"[*®™]+", "", t)
        t = re.sub(r"\s+", " ", t.strip().strip(".,:;()[]"))
        if not t or t in ("+/-", "[+/-]") or re.fullmatch(r"[\d\s\-/\.%]+", t):
            continue
        if len(compact_key(t)) < 3:
            continue
        key = t.upper()
        if key not in seen:
            seen.add(key)
            cleaned.append(t)
    return cleaned


class CosIngOcrMatcher:
    """In-memory multi-tier matcher & sliding-window extractor over ~24k CosIng INCI entries."""

    def __init__(self) -> None:
        self.exact_set: set[str] = set()
        self.compact_to_inci: Dict[str, str] = {}
        self.compact_has_struct: Dict[str, bool] = {}
        self.compact_by_len: Dict[int, List[str]] = {}
        self.skeleton_to_compacts: Dict[str, List[str]] = {}
        self.common_compacts: List[str] = []

    def load_from_sqlite(self, conn: sqlite3.Connection) -> int:
        rows = conn.execute(
            "SELECT inci_name, has_structure, functions_json FROM cosing_ingredients"
        ).fetchall()

        self.exact_set.clear()
        self.compact_to_inci.clear()
        self.compact_has_struct.clear()
        self.compact_by_len.clear()
        self.skeleton_to_compacts.clear()
        self.common_compacts.clear()

        for inci_name, has_struct, funcs_json in rows:
            self.exact_set.add(inci_name)
            comp = compact_key(inci_name)
            if not comp:
                continue
            has_s = bool(has_struct)
            if comp not in self.compact_to_inci or (
                has_s and not self.compact_has_struct.get(comp, False)
            ):
                self.compact_to_inci[comp] = inci_name
                self.compact_has_struct[comp] = has_s
            if has_s or (funcs_json and funcs_json != "[]"):
                if has_s:
                    self.common_compacts.append(comp)

        for comp in self.compact_to_inci:
            self.compact_by_len.setdefault(len(comp), []).append(comp)
            skel = ocr_skeleton(comp)
            self.skeleton_to_compacts.setdefault(skel, []).append(comp)

        return len(rows)

    def _expand_variants(self, token: str) -> List[str]:
        norm = re.sub(r"\s+", " ", token.upper()).strip()
        variants = [norm]
        if "(" in norm and ")" in norm:
            outer = re.sub(r"\s*\([^)]*\)", "", norm).strip()
            inners = re.findall(r"\(([^)]*)\)", norm)
            if outer:
                variants.append(outer)
            for inner in inners:
                if inner.strip():
                    variants.append(inner.strip())
        if "/" in norm:
            for part in norm.split("/"):
                p = part.strip()
                if p:
                    variants.append(p)
        return variants

    def match_single(
        self,
        token: str,
        allow_truncated_prefix: bool = False,
        min_fuzzy_override: Optional[float] = None,
    ) -> Optional[str]:
        """Match a single ingredient token using exact -> compact -> skeleton -> fuzzy."""
        variants = self._expand_variants(token)

        # Tier 1: Exact & short OCR aliases
        for v in variants:
            comp_v = compact_key(v)
            if v in SHORT_OCR_ALIASES and SHORT_OCR_ALIASES[v] in self.exact_set:
                return SHORT_OCR_ALIASES[v]
            if comp_v in SHORT_OCR_ALIASES and SHORT_OCR_ALIASES[comp_v] in self.exact_set:
                return SHORT_OCR_ALIASES[comp_v]
            if v in self.exact_set:
                return v

        # Tier 2: Compact (ignores spaces, dots, colons, hyphens — e.g. CETEARETH- 15 -> CETEARETH-15)
        for v in variants:
            comp = compact_key(v)
            if comp in self.compact_to_inci:
                return self.compact_to_inci[comp]

        # Tier 3: Exact OCR-skeleton match (e.g. CAPRVIVI GLYCOL -> CAPRYLYL GLYCOL)
        for v in variants:
            comp = compact_key(v)
            if len(comp) < 6:
                continue
            skel = ocr_skeleton(comp)
            cands = self.skeleton_to_compacts.get(skel)
            if cands:
                best_comp = max(
                    cands,
                    key=lambda c: (
                        difflib.SequenceMatcher(None, comp, c).ratio()
                        + (0.04 if self.compact_has_struct.get(c, False) else 0.0)
                    ),
                )
                if difflib.SequenceMatcher(None, comp, best_comp).ratio() >= 0.65:
                    return self.compact_to_inci[best_comp]

        # Tier 4: Combined raw + OCR-skeleton fuzzy match
        for v in variants:
            comp = compact_key(v)
            matched = self._fuzzy_match_compact(
                comp,
                allow_truncated_prefix=allow_truncated_prefix,
                min_score_override=min_fuzzy_override,
            )
            if matched:
                return matched

        return None

    def _fuzzy_match_compact(
        self,
        comp: str,
        allow_truncated_prefix: bool = False,
        min_score_override: Optional[float] = None,
    ) -> Optional[str]:
        q_len = len(comp)
        if q_len < 6 or not self.compact_by_len:
            return None

        q_skel = ocr_skeleton(comp)
        prefix2 = q_skel[:2]
        prefix6 = q_skel[:6]
        suffix3 = q_skel[-3:]
        mid4 = q_skel[q_len // 3 : q_len // 3 + 4] if q_len >= 10 else ""

        default_min = 0.77 if q_len >= 12 else (0.82 if q_len >= 9 else 0.87)
        min_score = min_score_override if min_score_override is not None else default_min
        max_delta = 9 if q_len >= 14 else (5 if q_len >= 10 else 3)

        best_inci: Optional[str] = None
        best_score = 0.0

        for length in range(max(5, q_len - max_delta), q_len + max_delta + 1):
            for cand in self.compact_by_len.get(length, ()):
                c_skel = ocr_skeleton(cand)
                if not (
                    c_skel.startswith(prefix2)
                    or c_skel.endswith(suffix3)
                    or (mid4 and mid4 in c_skel)
                ):
                    continue

                raw_r = difflib.SequenceMatcher(None, comp, cand).ratio()
                skel_r = difflib.SequenceMatcher(None, q_skel, c_skel).ratio()
                score = 0.40 * raw_r + 0.60 * skel_r

                if q_len >= 14 and c_skel.startswith(prefix6) and c_skel.endswith(suffix3):
                    score += 0.06

                if self.compact_has_struct.get(cand, False):
                    score += 0.025

                if score >= min_score and score > best_score:
                    best_score = score
                    best_inci = self.compact_to_inci[cand]

        if best_inci:
            return best_inci

        if allow_truncated_prefix and q_len >= 8:
            best_pref_score = 0.0
            for cand in self.common_compacts:
                if len(cand) < q_len or len(cand) > q_len + 6:
                    continue
                c_skel = ocr_skeleton(cand)
                if not (c_skel.startswith(prefix2) or c_skel.endswith(suffix3)):
                    continue
                pref_ratio = difflib.SequenceMatcher(
                    None, q_skel, c_skel[: min(len(c_skel), q_len + 2)]
                ).ratio()
                if pref_ratio >= 0.83 and pref_ratio > best_pref_score:
                    best_pref_score = pref_ratio
                    best_inci = self.compact_to_inci[cand]

        return best_inci

    def _extract_sliding_window(self, multi_word_token: str) -> List[Tuple[str, str]]:
        """Greedy sliding-window n-gram extractor for comma-less curved-bottle OCR chunks.

        When OCR misses commas on a curved bottle (e.g. 'MrSTATE PHENCKYETHAN GLYCERIN
        STEAFATE CETEARETH- 15'), slides 4-word -> 3-word -> 2-word -> 1-word windows
        across the chunk to recover every valid CosIng ingredient inside it.
        """
        raw_words = [
            w.strip(".,:;()[]-")
            for w in multi_word_token.split()
            if w.strip(".,:;()[]-")
        ]
        # Merge hyphen-number splits like ["CETEARETH", "15"] -> ["CETEARETH-15"]
        words: List[str] = []
        i = 0
        while i < len(raw_words):
            if (
                i + 1 < len(raw_words)
                and raw_words[i + 1].isdigit()
                and len(raw_words[i]) >= 3
            ):
                words.append(f"{raw_words[i]}-{raw_words[i + 1]}")
                i += 2
            else:
                words.append(raw_words[i])
                i += 1

        found: List[Tuple[str, str]] = []
        n = len(words)
        idx = 0
        while idx < n:
            w_comp = compact_key(words[idx])
            if not w_comp or w_comp in NOISE_WORDS:
                idx += 1
                continue

            matched_here: Optional[Tuple[str, str, int]] = None
            # If current word is already an exact single-word ingredient (e.g. GLYCERIN, CARBOMER)
            # and the next word is not a chemical compound suffix, take the 1-word match immediately.
            next_comp = compact_key(words[idx + 1]) if (idx + 1 < n) else ""
            if (
                words[idx].upper() in self.exact_set
                and len(w_comp) >= 6
                and next_comp not in MULTI_WORD_SUFFIXES
            ):
                matched_here = (words[idx], words[idx].upper(), 1)
            else:
                # Try longest window first (4 -> 3 -> 2 -> 1 words)
                for win in (4, 3, 2, 1):
                    if idx + win > n:
                        continue
                    phrase = " ".join(words[idx : idx + win])
                    p_comp = compact_key(phrase)
                    if len(p_comp) < 4:
                        continue

                    min_ov = 0.84 if (win == 1 and len(p_comp) < 9) else None
                    m = self.match_single(
                        phrase,
                        allow_truncated_prefix=(len(p_comp) >= 9),
                        min_fuzzy_override=min_ov,
                    )
                    if m:
                        matched_here = (phrase, m, win)
                        break

            if matched_here:
                found.append((matched_here[0], matched_here[1]))
                idx += matched_here[2]
            else:
                idx += 1

        return found

    def resolve_tokens(
        self, raw_text: str, drop_unmatched_ocr_noise: bool = False
    ) -> List[Tuple[str, Optional[str]]]:
        """Parse raw text and resolve each token, using sliding-window recovery on multi-word chunks."""
        raw_tokens = parse_raw_tokens(raw_text)
        resolved: List[Tuple[str, Optional[str]]] = []
        seen_inci: set[str] = set()

        for tok in raw_tokens:
            words = tok.split()
            # Only attempt single-ingredient match if chunk has <= 4 words;
            # 5+ word chunks are almost always comma-less glued OCR lines.
            matched = self.match_single(tok) if len(words) <= 4 else None
            if matched:
                if matched not in seen_inci:
                    seen_inci.add(matched)
                    resolved.append((tok, matched))
                continue

            # Sliding-window multi-ingredient extraction for comma-less / glued OCR chunks
            if len(words) >= 2:
                sub_matches = self._extract_sliding_window(tok)
                if sub_matches:
                    for sub_raw, sub_inci in sub_matches:
                        if sub_inci not in seen_inci:
                            seen_inci.add(sub_inci)
                            resolved.append((sub_raw, sub_inci))
                    continue

            if not drop_unmatched_ocr_noise:
                resolved.append((tok, None))

        return resolved
