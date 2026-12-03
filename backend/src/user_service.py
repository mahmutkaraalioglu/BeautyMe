"""User authentication, personal skin/allergy profiles, scan history, and catalog queries."""

from __future__ import annotations

import hashlib
import hmac
import json
import re
import secrets
import sqlite3
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional, Tuple


DEFAULT_AVOID_GROUPS: List[str] = []
DEFAULT_SKIN_CONCERNS: List[str] = []
DEFAULT_ALLERGIES: List[str] = []


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat()


def _is_strong_password(password: str) -> bool:
    return (
        len(password) >= 8
        and bool(re.search(r"[A-Z]", password))
        and bool(re.search(r"[a-z]", password))
        and bool(re.search(r"[0-9]", password))
        and bool(re.search(r"[^A-Za-z0-9]", password))
    )


def _hash_password(password: str, salt: Optional[str] = None) -> str:
    salt_hex = salt or secrets.token_hex(16)
    dk = hashlib.pbkdf2_hmac(
        "sha256", password.encode("utf-8"), salt_hex.encode("utf-8"), 120_000
    )
    return f"{salt_hex}${dk.hex()}"


def _verify_password(password: str, stored_hash: str) -> bool:
    if "$" not in stored_hash:
        return False
    salt_hex, _ = stored_hash.split("$", 1)
    candidate = _hash_password(password, salt=salt_hex)
    return hmac.compare_digest(candidate, stored_hash)


def ensure_user_tables(conn: sqlite3.Connection) -> None:
    """Create user, session, profile, and scan-history tables if missing."""
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS users (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            username TEXT UNIQUE NOT NULL COLLATE NOCASE,
            email TEXT UNIQUE COLLATE NOCASE,
            full_name TEXT,
            password_hash TEXT NOT NULL,
            is_demo INTEGER DEFAULT 0,
            created_at TEXT NOT NULL
        )
        """
    )
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS user_sessions (
            token TEXT PRIMARY KEY,
            user_id INTEGER NOT NULL,
            created_at TEXT NOT NULL,
            expires_at TEXT NOT NULL,
            FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
        )
        """
    )
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS user_profiles (
            user_id INTEGER PRIMARY KEY,
            full_name TEXT,
            age_group TEXT,
            skin_type TEXT NOT NULL DEFAULT 'normal',
            skin_concerns_json TEXT NOT NULL DEFAULT '[]',
            allergies_json TEXT NOT NULL DEFAULT '[]',
            avoid_groups_json TEXT NOT NULL DEFAULT '[]',
            notes TEXT,
            updated_at TEXT NOT NULL,
            FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
        )
        """
    )
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS user_scans (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL,
            product_name TEXT,
            brands TEXT,
            barcode TEXT,
            raw_text TEXT NOT NULL,
            compatibility_score INTEGER,
            verdict_level TEXT,
            allergy_hits INTEGER DEFAULT 0,
            analyzed_count INTEGER DEFAULT 0,
            total_parsed INTEGER DEFAULT 0,
            response_json TEXT NOT NULL,
            is_favorite INTEGER DEFAULT 0,
            created_at TEXT NOT NULL,
            FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
        )
        """
    )
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_user_scans_user_created ON user_scans(user_id, created_at DESC)"
    )
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS user_favorite_products (
            user_id INTEGER NOT NULL,
            barcode TEXT NOT NULL,
            product_name TEXT NOT NULL,
            brands TEXT,
            ingredients_text TEXT NOT NULL,
            image_url TEXT,
            category TEXT,
            created_at TEXT NOT NULL,
            PRIMARY KEY (user_id, barcode),
            FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
        )
        """
    )
    conn.commit()


def classify_category_group(
    product_name: Optional[str], category: Optional[str], ingredients_text: Optional[str] = None
) -> str:
    """Classify a cosmetic product into one of 7 clean storefront categories."""
    blob = f"{product_name or ''} {category or ''}".lower()
    if any(k in blob for k in ("sunscreen", "spf", "sun ", "güneş", "solaire", "solar", "anthelios", "suncare", "sun care", "uv ")):
        return "sunscreen"
    if any(k in blob for k in ("shampoo", "şampuan", "conditioner", "hair", "cheveux", "saç", "capillaire", "after-shampoo")):
        return "haircare"
    if any(k in blob for k in ("deodorant", "déodorant", "antiperspirant", "anti-transpirant", "parfum", "perfume", "eau de", "cologne", "body mist", "deo ")):
        return "deodorant"
    if any(k in blob for k in ("foundation", "mascara", "lipstick", "lip gloss", "lip balm", "lip ", "lèvres", "eyeliner", "blush", "concealer", "makeup", "maquillage", "pencil", "eye shadow", "powder", "bb cream", "cc cream", "nail polish", "vernis")):
        return "makeup"
    if any(k in blob for k in ("cleanser", "micellar", "micellaire", "shower gel", "gel douche", "soap", "savon", "face wash", "foaming", "toner", "tonic", "temizleyici", "scrub", "peeling", "exfoliat", "wet-wipes", "wipes", "toothpaste", "mouthwash", "dentifrice")):
        return "cleanser"
    if any(k in blob for k in ("hand cream", "crème mains", "el kremi", "body lotion", "body milk", "body butter", "lait corps", "corps", "vücut", "foot cream", "massage oil", "body oil")):
        return "body"
    return "skincare"


def ensure_product_category_groups(conn: sqlite3.Connection) -> None:
    """Ensure category_group column exists and is populated for all products."""
    existing_cols = {
        r[1] for r in conn.execute("PRAGMA table_info(product_barcodes)").fetchall()
    }
    if "category_group" not in existing_cols:
        conn.execute("ALTER TABLE product_barcodes ADD COLUMN category_group TEXT")

    missing = conn.execute(
        "SELECT COUNT(*) FROM product_barcodes WHERE category_group IS NULL OR category_group = ''"
    ).fetchone()[0]
    if missing > 0:
        rows = conn.execute(
            "SELECT barcode, product_name, category FROM product_barcodes WHERE category_group IS NULL OR category_group = ''"
        ).fetchall()
        updates = [
            (classify_category_group(r[1], r[2]), r[0])
            for r in rows
        ]
        conn.executemany(
            "UPDATE product_barcodes SET category_group = ? WHERE barcode = ?",
            updates,
        )
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_product_cat_group ON product_barcodes(category_group)"
    )
    conn.commit()


def list_favorite_products(
    conn: sqlite3.Connection, user_id: int
) -> List[Dict[str, Any]]:
    rows = conn.execute(
        """
        SELECT barcode, product_name, brands, ingredients_text, image_url, category
        FROM user_favorite_products
        WHERE user_id = ?
        ORDER BY created_at DESC
        """,
        (user_id,),
    ).fetchall()
    return [
        {
            "barcode": r["barcode"],
            "product_name": r["product_name"],
            "brands": r["brands"],
            "ingredients_text": r["ingredients_text"],
            "ingredient_count": len(
                [p for p in (r["ingredients_text"] or "").split(",") if p.strip()]
            ),
            "source": "Favorite",
            "image_url": r["image_url"],
            "category": r["category"],
        }
        for r in rows
    ]


def add_favorite_product(
    conn: sqlite3.Connection, user_id: int, item: Dict[str, Any]
) -> None:
    conn.execute(
        """
        INSERT OR REPLACE INTO user_favorite_products (
            user_id, barcode, product_name, brands, ingredients_text, image_url, category, created_at
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        """,
        (
            user_id,
            item["barcode"],
            item["product_name"],
            item.get("brands"),
            item["ingredients_text"],
            item.get("image_url"),
            item.get("category"),
            _utc_now_iso(),
        ),
    )
    conn.commit()


def remove_favorite_product(
    conn: sqlite3.Connection, user_id: int, barcode: str
) -> bool:
    cur = conn.execute(
        "DELETE FROM user_favorite_products WHERE user_id = ? AND barcode = ?",
        (user_id, barcode),
    )
    conn.commit()
    return cur.rowcount > 0


def get_category_counts(
    conn: sqlite3.Connection, with_images_only: bool = True
) -> Dict[str, int]:
    ensure_product_category_groups(conn)
    img_filter = (
        "AND image_url IS NOT NULL AND image_url != ''"
        if with_images_only
        else ""
    )
    rows = conn.execute(
        f"""
        SELECT category_group, COUNT(*)
        FROM product_barcodes
        WHERE product_name IS NOT NULL AND TRIM(product_name) != ''
          AND LENGTH(ingredients_text) > 15 {img_filter}
        GROUP BY category_group
        """
    ).fetchall()
    counts = {str(r[0]): int(r[1]) for r in rows if r[0]}
    counts["all"] = sum(counts.values())
    return counts


def _row_to_profile(row: Optional[sqlite3.Row], user_row: sqlite3.Row) -> Dict[str, Any]:
    if row is None:
        return {
            "full_name": user_row["full_name"] or user_row["username"],
            "age_group": "25-34",
            "skin_type": "normal",
            "skin_concerns": list(DEFAULT_SKIN_CONCERNS),
            "allergies": list(DEFAULT_ALLERGIES),
            "avoid_groups": list(DEFAULT_AVOID_GROUPS),
            "notes": "",
            "updated_at": user_row["created_at"],
        }
    return {
        "full_name": row["full_name"] or user_row["full_name"] or user_row["username"],
        "age_group": row["age_group"] or "25-34",
        "skin_type": row["skin_type"] or "normal",
        "skin_concerns": json.loads(row["skin_concerns_json"] or "[]"),
        "allergies": json.loads(row["allergies_json"] or "[]"),
        "avoid_groups": json.loads(row["avoid_groups_json"] or "[]"),
        "notes": row["notes"] or "",
        "updated_at": row["updated_at"],
    }


def _row_to_user(user_row: sqlite3.Row) -> Dict[str, Any]:
    return {
        "id": int(user_row["id"]),
        "username": user_row["username"],
        "email": user_row["email"],
        "full_name": user_row["full_name"],
        "is_demo": bool(user_row["is_demo"]),
        "created_at": user_row["created_at"],
    }


def _extract_bearer_token(auth_header: Optional[str]) -> Optional[str]:
    if not auth_header:
        return None
    parts = auth_header.strip().split(" ", 1)
    token = (
        parts[1].strip()
        if len(parts) == 2 and parts[0].lower() == "bearer"
        else auth_header.strip()
    )
    return token or None


def _create_session(conn: sqlite3.Connection, user_id: int) -> str:
    token = secrets.token_urlsafe(32)
    now = datetime.now(timezone.utc).replace(microsecond=0)
    expires = now + timedelta(days=90)
    # Periodically prune expired tokens so user_sessions stays clean
    conn.execute("DELETE FROM user_sessions WHERE expires_at < ?", (now.isoformat(),))
    conn.execute(
        "INSERT INTO user_sessions (token, user_id, created_at, expires_at) VALUES (?, ?, ?, ?)",
        (token, user_id, now.isoformat(), expires.isoformat()),
    )
    conn.commit()
    return token


def register_user(
    conn: sqlite3.Connection,
    username: str,
    password: str,
    email: Optional[str] = None,
    full_name: Optional[str] = None,
    profile_data: Optional[Dict[str, Any]] = None,
) -> Tuple[Optional[Dict[str, Any]], Optional[str]]:
    """Register a new user + profile. Returns (auth_payload, error_message)."""
    clean_user = username.strip()
    if len(clean_user) < 3 or len(clean_user) > 40 or not re.fullmatch(r"[A-Za-z0-9_.-]+", clean_user):
        return None, "USERNAME_INVALID"

    clean_email: Optional[str] = None
    if email and email.strip():
        clean_email = email.strip().lower()
        if "@" not in clean_email or "." not in clean_email.split("@")[-1]:
            return None, "EMAIL_INVALID"

    if not _is_strong_password(password):
        return None, "PASSWORD_WEAK"

    existing = conn.execute(
        "SELECT id FROM users WHERE LOWER(username) = LOWER(?)", (clean_user,)
    ).fetchone()
    if existing is not None:
        return None, "USERNAME_EXISTS"

    if clean_email:
        existing_email = conn.execute(
            "SELECT id FROM users WHERE LOWER(email) = LOWER(?)", (clean_email,)
        ).fetchone()
        if existing_email is not None:
            return None, "EMAIL_EXISTS"

    now = _utc_now_iso()
    pw_hash = _hash_password(password)
    clean_name = (full_name or "").strip() or clean_user

    cur = conn.execute(
        """
        INSERT INTO users (username, email, full_name, password_hash, is_demo, created_at)
        VALUES (?, ?, ?, ?, 0, ?)
        """,
        (clean_user, clean_email, clean_name, pw_hash, now),
    )
    user_id = int(cur.lastrowid)

    prof = profile_data or {}
    allergies = sorted(
        {a.strip().upper() for a in prof.get("allergies", []) if isinstance(a, str) and a.strip()}
    )
    skin_concerns = [
        str(c).strip() for c in prof.get("skin_concerns", []) if str(c).strip()
    ]
    avoid_groups = [
        str(g).strip() for g in prof.get("avoid_groups", []) if str(g).strip()
    ]

    conn.execute(
        """
        INSERT INTO user_profiles (
            user_id, full_name, age_group, skin_type,
            skin_concerns_json, allergies_json, avoid_groups_json, notes, updated_at
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        """,
        (
            user_id,
            clean_name,
            prof.get("age_group") or "25-34",
            prof.get("skin_type") or "normal",
            json.dumps(skin_concerns),
            json.dumps(allergies),
            json.dumps(avoid_groups),
            prof.get("notes") or "",
            now,
        ),
    )
    conn.commit()

    token = _create_session(conn, user_id)
    user_row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    prof_row = conn.execute("SELECT * FROM user_profiles WHERE user_id = ?", (user_id,)).fetchone()
    return {
        "token": token,
        "user": _row_to_user(user_row),
        "profile": _row_to_profile(prof_row, user_row),
    }, None


def login_user(
    conn: sqlite3.Connection, identifier: str, password: str
) -> Tuple[Optional[Dict[str, Any]], Optional[str]]:
    """Authenticate by username OR email + password."""
    clean_id = identifier.strip()
    if not clean_id or not password:
        return None, "INVALID_CREDENTIALS"

    user_row = conn.execute(
        """
        SELECT * FROM users
        WHERE LOWER(username) = LOWER(?)
           OR (email IS NOT NULL AND LOWER(email) = LOWER(?))
        """,
        (clean_id, clean_id),
    ).fetchone()

    if user_row is None or not _verify_password(password, user_row["password_hash"]):
        return None, "INVALID_CREDENTIALS"

    token = _create_session(conn, int(user_row["id"]))
    prof_row = conn.execute(
        "SELECT * FROM user_profiles WHERE user_id = ?", (user_row["id"],)
    ).fetchone()
    return {
        "token": token,
        "user": _row_to_user(user_row),
        "profile": _row_to_profile(prof_row, user_row),
    }, None


def login_or_create_demo_user(conn: sqlite3.Connection) -> Dict[str, Any]:
    """Return an active session for a pre-configured sensitive-skin demo account."""
    demo_username = "demo_zeynep"
    user_row = conn.execute(
        "SELECT * FROM users WHERE LOWER(username) = LOWER(?)", (demo_username,)
    ).fetchone()

    if user_row is None:
        now = _utc_now_iso()
        cur = conn.execute(
            """
            INSERT INTO users (username, email, full_name, password_hash, is_demo, created_at)
            VALUES (?, ?, ?, ?, 1, ?)
            """,
            (
                demo_username,
                "zeynep@cosmeticxai.app",
                "Zeynep Kaya (Demo)",
                _hash_password(secrets.token_urlsafe(24)),
                now,
            ),
        )
        user_id = int(cur.lastrowid)
        conn.execute(
            """
            INSERT INTO user_profiles (
                user_id, full_name, age_group, skin_type,
                skin_concerns_json, allergies_json, avoid_groups_json, notes, updated_at
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                user_id,
                "Zeynep Kaya",
                "25-34",
                "sensitive",
                json.dumps(["rosacea_redness", "acne_prone"]),
                json.dumps(["LIMONENE", "METHYLPARABEN", "LINALOOL"]),
                json.dumps(["parabens", "fragrance", "sulfates"]),
                "Hassas cilt ve paraben/esans alerjisi olan örnek profil",
                now,
            ),
        )
        conn.commit()
        user_row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()

    token = _create_session(conn, int(user_row["id"]))
    prof_row = conn.execute(
        "SELECT * FROM user_profiles WHERE user_id = ?", (user_row["id"],)
    ).fetchone()
    return {
        "token": token,
        "user": _row_to_user(user_row),
        "profile": _row_to_profile(prof_row, user_row),
    }


def authenticate_token(
    conn: sqlite3.Connection, auth_header: Optional[str]
) -> Optional[Tuple[Dict[str, Any], Dict[str, Any]]]:
    """Resolve Bearer token into (user_dict, profile_dict) or None."""
    if not auth_header:
        return None
    parts = auth_header.strip().split(" ", 1)
    token = parts[1].strip() if len(parts) == 2 and parts[0].lower() == "bearer" else auth_header.strip()
    if not token:
        return None

    sess = conn.execute(
        "SELECT user_id, expires_at FROM user_sessions WHERE token = ?", (token,)
    ).fetchone()
    if sess is None:
        return None

    try:
        if datetime.fromisoformat(sess["expires_at"]) < datetime.now(timezone.utc):
            conn.execute("DELETE FROM user_sessions WHERE token = ?", (token,))
            conn.commit()
            return None
    except ValueError:
        pass

    user_row = conn.execute("SELECT * FROM users WHERE id = ?", (sess["user_id"],)).fetchone()
    if user_row is None:
        return None
    prof_row = conn.execute(
        "SELECT * FROM user_profiles WHERE user_id = ?", (user_row["id"],)
    ).fetchone()
    return _row_to_user(user_row), _row_to_profile(prof_row, user_row)


def logout_token(conn: sqlite3.Connection, auth_header: Optional[str]) -> None:
    if not auth_header:
        return
    parts = auth_header.strip().split(" ", 1)
    token = parts[1].strip() if len(parts) == 2 and parts[0].lower() == "bearer" else auth_header.strip()
    if token:
        conn.execute("DELETE FROM user_sessions WHERE token = ?", (token,))
        conn.commit()


def change_user_password(
    conn: sqlite3.Connection,
    user_id: int,
    current_password: str,
    new_password: str,
    current_auth_header: Optional[str] = None,
) -> Optional[str]:
    """Verify current password, enforce strong password policy, update hash, and revoke other sessions."""
    user_row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    if user_row is None:
        return "USER_NOT_FOUND"
    if bool(user_row["is_demo"]):
        return "DEMO_ACCOUNT_PROTECTED"
    if not _verify_password(current_password, user_row["password_hash"]):
        return "INVALID_CURRENT_PASSWORD"
    if not _is_strong_password(new_password):
        return "PASSWORD_WEAK"
    new_hash = _hash_password(new_password)
    conn.execute("UPDATE users SET password_hash = ? WHERE id = ?", (new_hash, user_id))
    keep_token = _extract_bearer_token(current_auth_header)
    if keep_token:
        conn.execute(
            "DELETE FROM user_sessions WHERE user_id = ? AND token != ?",
            (user_id, keep_token),
        )
    else:
        conn.execute("DELETE FROM user_sessions WHERE user_id = ?", (user_id,))
    conn.commit()
    return None


def clear_user_history(conn: sqlite3.Connection, user_id: int) -> int:
    cur = conn.execute("DELETE FROM user_scans WHERE user_id = ?", (user_id,))
    conn.commit()
    return int(cur.rowcount)


def delete_user_account(
    conn: sqlite3.Connection,
    user_id: int,
    password: Optional[str] = None,
) -> Optional[str]:
    """Permanently delete a user and all associated profile, scans, favorites, and sessions."""
    user_row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    if user_row is None:
        return "USER_NOT_FOUND"
    if bool(user_row["is_demo"]):
        return "DEMO_ACCOUNT_PROTECTED"
    if not password or not _verify_password(password, user_row["password_hash"]):
        return "INVALID_CURRENT_PASSWORD"

    conn.execute("DELETE FROM user_sessions WHERE user_id = ?", (user_id,))
    conn.execute("DELETE FROM user_scans WHERE user_id = ?", (user_id,))
    conn.execute("DELETE FROM user_favorite_products WHERE user_id = ?", (user_id,))
    conn.execute("DELETE FROM user_profiles WHERE user_id = ?", (user_id,))
    conn.execute("DELETE FROM users WHERE id = ?", (user_id,))
    conn.commit()
    return None


def update_user_profile(
    conn: sqlite3.Connection, user_id: int, updates: Dict[str, Any]
) -> Dict[str, Any]:
    """Persist personal skin & allergy profile settings for the authenticated user."""
    user_row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    if user_row is None:
        raise ValueError("User not found")

    now = _utc_now_iso()
    full_name = (updates.get("full_name") or user_row["full_name"] or user_row["username"]).strip()
    allergies = sorted(
        {
            str(a).strip().upper()
            for a in updates.get("allergies", [])
            if str(a).strip()
        }
    )
    skin_concerns = [
        str(c).strip() for c in updates.get("skin_concerns", []) if str(c).strip()
    ]
    avoid_groups = [
        str(g).strip() for g in updates.get("avoid_groups", []) if str(g).strip()
    ]
    skin_type = (updates.get("skin_type") or "normal").strip().lower()
    age_group = (updates.get("age_group") or "25-34").strip()
    notes = (updates.get("notes") or "").strip()

    conn.execute("UPDATE users SET full_name = ? WHERE id = ?", (full_name, user_id))
    conn.execute(
        """
        INSERT INTO user_profiles (
            user_id, full_name, age_group, skin_type,
            skin_concerns_json, allergies_json, avoid_groups_json, notes, updated_at
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(user_id) DO UPDATE SET
            full_name = excluded.full_name,
            age_group = excluded.age_group,
            skin_type = excluded.skin_type,
            skin_concerns_json = excluded.skin_concerns_json,
            allergies_json = excluded.allergies_json,
            avoid_groups_json = excluded.avoid_groups_json,
            notes = excluded.notes,
            updated_at = excluded.updated_at
        """,
        (
            user_id,
            full_name,
            age_group,
            skin_type,
            json.dumps(skin_concerns),
            json.dumps(allergies),
            json.dumps(avoid_groups),
            notes,
            now,
        ),
    )
    conn.commit()
    user_row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    prof_row = conn.execute("SELECT * FROM user_profiles WHERE user_id = ?", (user_id,)).fetchone()
    return _row_to_profile(prof_row, user_row)


def save_user_scan(
    conn: sqlite3.Connection,
    user_id: int,
    raw_text: str,
    response_dict: Dict[str, Any],
    product_name: Optional[str] = None,
    brands: Optional[str] = None,
    barcode: Optional[str] = None,
) -> int:
    """Save an analyzed scan to the user's history table."""
    summary = response_dict.get("summary") or {}
    pers = summary.get("personalized") or {}
    now = _utc_now_iso()
    cur = conn.execute(
        """
        INSERT INTO user_scans (
            user_id, product_name, brands, barcode, raw_text,
            compatibility_score, verdict_level, allergy_hits,
            analyzed_count, total_parsed, response_json, is_favorite, created_at
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?)
        """,
        (
            user_id,
            (product_name or "").strip() or None,
            (brands or "").strip() or None,
            (barcode or "").strip() or None,
            raw_text.strip(),
            pers.get("compatibility_score"),
            pers.get("verdict_level"),
            pers.get("allergy_hits_count", 0),
            summary.get("analyzed_count", 0),
            summary.get("total_parsed", 0),
            json.dumps(response_dict),
            now,
        ),
    )
    conn.commit()
    return int(cur.lastrowid)


def list_user_scans(
    conn: sqlite3.Connection,
    user_id: int,
    favorites_only: bool = False,
    limit: int = 30,
) -> List[Dict[str, Any]]:
    where_clause = "user_id = ? AND is_favorite = 1" if favorites_only else "user_id = ?"
    rows = conn.execute(
        f"""
        SELECT id, product_name, brands, barcode, raw_text,
               compatibility_score, verdict_level, allergy_hits,
               analyzed_count, total_parsed, is_favorite, created_at
        FROM user_scans
        WHERE {where_clause}
        ORDER BY id DESC
        LIMIT ?
        """,
        (user_id, limit),
    ).fetchall()
    return [
        {
            "id": int(r["id"]),
            "product_name": r["product_name"],
            "brands": r["brands"],
            "barcode": r["barcode"],
            "raw_text": r["raw_text"],
            "compatibility_score": r["compatibility_score"],
            "verdict_level": r["verdict_level"],
            "allergy_hits": int(r["allergy_hits"] or 0),
            "analyzed_count": int(r["analyzed_count"] or 0),
            "total_parsed": int(r["total_parsed"] or 0),
            "is_favorite": bool(r["is_favorite"]),
            "created_at": r["created_at"],
        }
        for r in rows
    ]


def get_user_scan_detail(
    conn: sqlite3.Connection, user_id: int, scan_id: int
) -> Optional[Dict[str, Any]]:
    row = conn.execute(
        "SELECT * FROM user_scans WHERE id = ? AND user_id = ?", (scan_id, user_id)
    ).fetchone()
    if row is None:
        return None
    return {
        "id": int(row["id"]),
        "product_name": row["product_name"],
        "brands": row["brands"],
        "barcode": row["barcode"],
        "raw_text": row["raw_text"],
        "is_favorite": bool(row["is_favorite"]),
        "created_at": row["created_at"],
        "analysis": json.loads(row["response_json"]),
    }


def toggle_scan_favorite(
    conn: sqlite3.Connection, user_id: int, scan_id: int, is_favorite: bool
) -> bool:
    cur = conn.execute(
        "UPDATE user_scans SET is_favorite = ? WHERE id = ? AND user_id = ?",
        (1 if is_favorite else 0, scan_id, user_id),
    )
    conn.commit()
    return cur.rowcount > 0


def delete_user_scan(conn: sqlite3.Connection, user_id: int, scan_id: int) -> bool:
    cur = conn.execute(
        "DELETE FROM user_scans WHERE id = ? AND user_id = ?", (scan_id, user_id)
    )
    conn.commit()
    return cur.rowcount > 0


def search_products(
    conn: sqlite3.Connection,
    query: str,
    limit: int = 40,
    offset: int = 0,
    with_images_only: bool = False,
    category_group: Optional[str] = None,
) -> Tuple[List[Dict[str, Any]], int]:
    """Search or browse the 23k+ SQLite product_barcodes catalog with photos, categories & pagination."""
    ensure_product_category_groups(conn)
    existing_cols = {
        r[1] for r in conn.execute("PRAGMA table_info(product_barcodes)").fetchall()
    }
    has_img_col = "image_url" in existing_cols
    has_cat_col = "category" in existing_cols
    img_select = "image_url" if has_img_col else "NULL AS image_url"
    cat_select = "category" if has_cat_col else "NULL AS category"
    img_order = (
        "CASE WHEN image_url IS NOT NULL AND image_url != '' THEN 0 ELSE 1 END,"
        if has_img_col
        else ""
    )
    brand_order = "CASE WHEN brands IS NOT NULL AND TRIM(brands) != '' THEN 0 ELSE 1 END,"

    where_clauses: List[str] = [
        "product_name IS NOT NULL",
        "TRIM(product_name) != ''",
        "LENGTH(ingredients_text) > 15",
    ]
    base_params: List[Any] = []

    if with_images_only and has_img_col:
        where_clauses.append("image_url IS NOT NULL AND image_url != ''")

    if category_group and category_group.strip().lower() not in ("", "all"):
        where_clauses.append("category_group = ?")
        base_params.append(category_group.strip().lower())

    tokens = [t.strip() for t in re.split(r"\s+", query.strip()) if len(t.strip()) >= 2]
    for tok in tokens[:4]:
        where_clauses.append(
            "(COALESCE(brands, '') || ' ' || COALESCE(product_name, '') || ' ' || COALESCE(category, '')) LIKE ?"
        )
        base_params.append(f"%{tok}%")

    where_sql = " AND ".join(where_clauses)
    total_row = conn.execute(
        f"SELECT COUNT(*) FROM product_barcodes WHERE {where_sql}",
        base_params,
    ).fetchone()
    total_matches = int(total_row[0]) if total_row else 0

    if tokens:
        first_tok = tokens[0]
        params = list(base_params) + [f"{first_tok}%", f"{first_tok}%", limit, offset]
        rows = conn.execute(
            f"""
            SELECT barcode, product_name, brands, ingredients_text, source, {img_select}, {cat_select}
            FROM product_barcodes
            WHERE {where_sql}
            ORDER BY
                {img_order}
                {brand_order}
                CASE WHEN source LIKE 'Curated%' OR source LIKE 'User%' THEN 0 ELSE 1 END,
                CASE WHEN COALESCE(brands, '') LIKE ? OR COALESCE(product_name, '') LIKE ? THEN 0 ELSE 1 END,
                LENGTH(product_name) ASC
            LIMIT ? OFFSET ?
            """,
            params,
        ).fetchall()
    else:
        params = list(base_params) + [limit, offset]
        rows = conn.execute(
            f"""
            SELECT barcode, product_name, brands, ingredients_text, source, {img_select}, {cat_select}
            FROM product_barcodes
            WHERE {where_sql}
            ORDER BY
                {img_order}
                {brand_order}
                CASE WHEN source LIKE 'Curated%' OR source LIKE 'User%' THEN 0 ELSE 1 END,
                CASE WHEN LENGTH(ingredients_text) BETWEEN 60 AND 1200 THEN 0 ELSE 1 END,
                LENGTH(ingredients_text) ASC
            LIMIT ? OFFSET ?
            """,
            params,
        ).fetchall()

    results: List[Dict[str, Any]] = []
    for r in rows:
        ing_text = r["ingredients_text"] or ""
        ing_count = len([p for p in ing_text.split(",") if p.strip()])
        results.append(
            {
                "barcode": r["barcode"],
                "product_name": r["product_name"] or "Cosmetic Product",
                "brands": r["brands"],
                "ingredients_text": ing_text,
                "ingredient_count": ing_count,
                "source": r["source"],
                "image_url": r["image_url"],
                "category": r["category"],
            }
        )
    return results, total_matches
