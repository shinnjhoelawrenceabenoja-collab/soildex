import base64
import hashlib
import hmac
import json
import os
import re
import secrets
from datetime import datetime
from pathlib import Path
import time
from typing import Literal, Optional
from uuid import UUID

from fastapi import Depends, FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
import joblib
import pandas as pd
import psycopg
from pydantic import BaseModel, Field, field_validator

app = FastAPI(title="SoilDex API")


@app.get("/")
def health_check():
    return {"status": "ok", "service": "SoilDex API"}


# Allow your Flutter Web/Mobile app to connect without browser security blocks
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

# Load the saved brain once when the server starts
bundle = joblib.load(Path(__file__).with_name("soil_rating_model.joblib"))
model = bundle["model"]
feature_columns = bundle["feature_columns"]

# Map specific user-selected crops to your dataset's 3 categories
CROP_TO_CATEGORY = {
    # Cereals
    "rice": "cereal",
    "palay": "cereal",
    "maize": "cereal",
    "corn": "cereal",
    "mais": "cereal",
    "wheat": "cereal",
    "sorghum": "cereal",
    "batad": "cereal",  # Native sorghum
    "adlai": "cereal",  # Job's tears (heirloom grain)
    # Legumes & Tree/Pod Crops
    "soybean": "legume",
    "chickpea": "legume",
    "lentil": "legume",
    "beans": "legume",
    "mung bean": "legume",
    "munggo": "legume",
    "string beans": "legume",
    "sitaw": "legume",
    "winged bean": "legume",
    "sigarilyas": "legume",
    "hyacinth bean": "legume",
    "bataw": "legume",
    "lima bean": "legume",
    "patani": "legume",
    "pigeon pea": "legume",
    "kadyos": "legume",
    "peanut": "legume",
    "mani": "legume",
    "cacao": "legume",
    "kakaw": "legume",
    # Vegetables (including traditional root crops and gourds)
    "tomato": "vegetable",
    "kamatis": "vegetable",
    "lettuce": "vegetable",
    "potato": "vegetable",
    "patatas": "vegetable",
    "carrot": "vegetable",
    "eggplant": "vegetable",
    "talong": "vegetable",
    "bitter gourd": "vegetable",
    "ampalaya": "vegetable",
    "squash": "vegetable",
    "kalabasa": "vegetable",
    "bottle gourd": "vegetable",
    "upo": "vegetable",
    "sponge gourd": "vegetable",
    "patola": "vegetable",
    "okra": "vegetable",
    "water spinach": "vegetable",
    "kangkong": "vegetable",
    "bok choy": "vegetable",
    "pechay": "vegetable",
    "malunggay": "vegetable",
    "moringa": "vegetable",
    "taro": "vegetable",
    "gabi": "vegetable",
    "sweet potato": "vegetable",
    "kamote": "vegetable",
    "cassava": "vegetable",
    "kamoteng kahoy": "vegetable",
    "purple yam": "vegetable",
    "ube": "vegetable",
    # Direct category pass-throughs
    "cereal": "cereal",
    "legume": "legume",
    "vegetable": "vegetable",
}


# Define the exact JSON data Flutter will send
class SoilInput(BaseModel):
    ph: float
    moisture: float
    ec: float
    temperature: float
    plant: Optional[str] = None  # Optional! Leave empty/null for general rating


class AnalysisLogInput(BaseModel):
    id: UUID
    scanned_at: datetime
    crop_name: str = Field(min_length=1, max_length=100)
    ph: float = Field(ge=0, le=14)
    ec: float = Field(ge=0, le=20)
    moisture: float = Field(ge=0, le=100)
    temperature: float = Field(ge=-10, le=60)
    visual_soil_class: str = Field(max_length=100)
    latitude: Optional[float] = Field(default=None, ge=-90, le=90)
    longitude: Optional[float] = Field(default=None, ge=-180, le=180)


class RegistrationInput(BaseModel):
    full_name: str = Field(min_length=2, max_length=120)
    email: str = Field(min_length=3, max_length=254)
    password: str = Field(min_length=8, max_length=128)
    role: Literal["user"] = "user"

    @field_validator("full_name")
    @classmethod
    def validate_full_name(cls, value: str) -> str:
        clean_value = " ".join(value.split())
        if len(clean_value) < 2:
            raise ValueError("Enter your full name.")
        return clean_value

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        clean_value = value.strip().lower()
        if not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", clean_value):
            raise ValueError("Enter a valid email address.")
        return clean_value


class LoginInput(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    password: str = Field(min_length=1, max_length=128)

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        clean_value = value.strip().lower()
        if not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", clean_value):
            raise ValueError("Enter a valid email address.")
        return clean_value


class AuthenticatedUser(BaseModel):
    user_id: UUID
    full_name: str
    email: str
    role: str


def _grade(matches: int) -> str:
    return {4: "S", 3: "A", 2: "B", 1: "C", 0: "D"}[matches]


def _general_grade(data: AnalysisLogInput) -> str:
    points = sum(
        (
            2 if 6.0 <= data.ph <= 7.0 else 1 if 5.5 <= data.ph <= 7.5 else 0,
            2 if 0.2 <= data.ec <= 1.2 else 1 if data.ec <= 2.0 else 0,
            2
            if 25 <= data.moisture <= 60
            else 1 if 15 <= data.moisture <= 80 else 0,
            2
            if 24 <= data.temperature <= 32
            else 1 if 18 <= data.temperature <= 36 else 0,
        )
    )
    return (
        "S"
        if points >= 8
        else "A"
        if points >= 6
        else "B"
        if points >= 4
        else "C"
        if points >= 2
        else "D"
    )


def _database_url() -> str:
    url = os.getenv("SOILDEX_DATABASE_URL")
    if not url:
        raise HTTPException(
            status_code=503,
            detail="SOILDEX_DATABASE_URL is not configured.",
        )
    return url


def _psycopg_connect():
    return psycopg.connect(_database_url())


def _password_hash(password: str, salt: Optional[bytes] = None) -> str:
    salt = salt or secrets.token_bytes(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode(), salt, 310_000)
    return f"pbkdf2_sha256${salt.hex()}${digest.hex()}"


def _password_matches(password: str, stored_hash: str) -> bool:
    try:
        algorithm, salt_hex, digest_hex = stored_hash.split("$", 2)
        if algorithm != "pbkdf2_sha256":
            return False
        candidate = _password_hash(password, bytes.fromhex(salt_hex)).split("$", 2)[2]
    except (ValueError, TypeError):
        return False
    return hmac.compare_digest(candidate, digest_hex)


def _auth_secret() -> bytes:
    secret = os.getenv("SOILDEX_AUTH_SECRET", "")
    if len(secret) < 32:
        raise HTTPException(
            status_code=503,
            detail="SOILDEX_AUTH_SECRET must be set to at least 32 characters.",
        )
    return secret.encode()


def _issue_access_token(user_id: UUID) -> str:
    payload = json.dumps(
        {"sub": str(user_id), "exp": int(time.time()) + 43_200},
        separators=(",", ":"),
    ).encode()
    encoded_payload = base64.urlsafe_b64encode(payload).rstrip(b"=").decode()
    signature = hmac.new(
        _auth_secret(), encoded_payload.encode(), hashlib.sha256
    ).digest()
    encoded_signature = base64.urlsafe_b64encode(signature).rstrip(b"=").decode()
    return f"{encoded_payload}.{encoded_signature}"


def _unauthorized() -> HTTPException:
    return HTTPException(
        status_code=401,
        detail="Invalid or expired access token.",
        headers={"WWW-Authenticate": "Bearer"},
    )


def get_current_user(
    authorization: Optional[str] = Header(default=None),
) -> AuthenticatedUser:
    if authorization is None or not authorization.startswith("Bearer "):
        raise _unauthorized()

    try:
        encoded_payload, encoded_signature = authorization[7:].split(".", 1)
        expected = hmac.new(
            _auth_secret(), encoded_payload.encode(), hashlib.sha256
        ).digest()
        supplied = base64.urlsafe_b64decode(
            encoded_signature + "=" * (-len(encoded_signature) % 4)
        )
        if not hmac.compare_digest(expected, supplied):
            raise _unauthorized()
        payload = json.loads(
            base64.urlsafe_b64decode(
                encoded_payload + "=" * (-len(encoded_payload) % 4)
            )
        )
        user_id = UUID(payload["sub"])
        if int(payload["exp"]) <= int(time.time()):
            raise _unauthorized()
    except HTTPException:
        raise
    except (ValueError, KeyError, TypeError, json.JSONDecodeError):
        raise _unauthorized()

    with _psycopg_connect() as connection:
        with connection.cursor() as cursor:
            cursor.execute(
                """
                SELECT u.user_id, u.full_name, u.email, r.role_name
                FROM users AS u
                JOIN roles AS r ON r.role_id = u.role_id
                WHERE u.user_id = %s
                """,
                (user_id,),
            )
            row = cursor.fetchone()
    if row is None:
        raise _unauthorized()
    return AuthenticatedUser(
        user_id=row[0],
        full_name=row[1],
        email=row[2],
        role=row[3],
    )


def _auth_response(user: AuthenticatedUser) -> dict:
    return {
        "access_token": _issue_access_token(user.user_id),
        "token_type": "bearer",
        "user": {
            "id": str(user.user_id),
            "name": user.full_name,
            "email": user.email,
            "role": user.role,
        },
    }


@app.post("/auth/register", status_code=201)
def register_user(data: RegistrationInput):
    _auth_secret()
    try:
        with _psycopg_connect() as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    """
                    INSERT INTO users (role_id, full_name, email, password_hash)
                    SELECT role_id, %s, %s, %s
                    FROM roles
                    WHERE role_name = %s
                    RETURNING user_id
                    """,
                    (
                        data.full_name,
                        data.email,
                        _password_hash(data.password),
                        data.role,
                    ),
                )
                row = cursor.fetchone()
                if row is None:
                    raise HTTPException(
                        status_code=500, detail="The selected role is unavailable."
                    )
    except psycopg.errors.UniqueViolation:
        raise HTTPException(
            status_code=409, detail="An account with this email already exists."
        )

    user = AuthenticatedUser(
        user_id=row[0],
        full_name=data.full_name,
        email=data.email,
        role=data.role,
    )
    return _auth_response(user)


@app.post("/auth/login")
def login_user(data: LoginInput):
    _auth_secret()
    with _psycopg_connect() as connection:
        with connection.cursor() as cursor:
            cursor.execute(
                """
                SELECT u.user_id, u.full_name, u.email, u.password_hash,
                       r.role_name
                FROM users AS u
                JOIN roles AS r ON r.role_id = u.role_id
                WHERE lower(u.email) = %s
                """,
                (data.email,),
            )
            row = cursor.fetchone()
    if row is None or not _password_matches(data.password, row[3]):
        raise HTTPException(status_code=401, detail="Email or password is incorrect.")
    user = AuthenticatedUser(
        user_id=row[0],
        full_name=row[1],
        email=row[2],
        role=row[4],
    )
    return _auth_response(user)


@app.get("/auth/me")
def get_me(user: AuthenticatedUser = Depends(get_current_user)):
    return {
        "id": str(user.user_id),
        "name": user.full_name,
        "email": user.email,
        "role": user.role,
    }


def predict_for_category(data: SoilInput, category: str) -> float:
    row = pd.DataFrame([{
        "soil_ph": data.ph,
        "soil_moisture_pct": data.moisture,
        "salinity_ec": data.ec,
        "soil_temp_c": data.temperature,
        "plant_category_cereal": 1 if category == "cereal" else 0,
        "plant_category_legume": 1 if category == "legume" else 0,
        "plant_category_vegetable": 1 if category == "vegetable" else 0,
    }])[feature_columns]
    score = float(model.predict(row)[0])
    return round(score * 100, 1)  # Convert 0.0-1.0 to 0-100%


def score_to_grade(score: float) -> str:
    if score >= 85:
        return "A"
    elif score >= 70:
        return "B"
    elif score >= 50:
        return "C"
    else:
        return "D"


def build_remediation_tip(data: SoilInput) -> str:
    tips = []

    if data.ph < 5.5:
        tips.append("Soil is acidic; consider agricultural lime and re-test pH.")
    elif data.ph > 7.5:
        tips.append("Soil is alkaline; organic matter or compost can help buffer pH.")

    if data.moisture < 30:
        tips.append("Moisture is low; consider irrigation or mulching to retain water.")
    elif data.moisture > 80:
        tips.append("Moisture is very high; check drainage to avoid waterlogging.")

    if data.ec > 2.0:
        tips.append("Salinity (EC) is elevated; leaching with clean water may help.")

    if data.temperature > 35:
        tips.append("Soil temperature is high; surface mulch can help cool the root zone.")
    elif data.temperature < 15:
        tips.append("Soil temperature is cool; germination or growth may slow down.")

    if not tips:
        return "Sensor readings look balanced within general ranges; maintain regular monitoring."

    return " ".join(tips)


@app.post("/rate-soil")
def rate_soil(data: SoilInput):
    category_scores = {
        cat: predict_for_category(data, cat)
        for cat in ["cereal", "legume", "vegetable"]
    }
    general_score = round(sum(category_scores.values()) / len(category_scores), 1)
    general_grade = score_to_grade(general_score)
    tip = build_remediation_tip(data)

    # MODE 1: User selected a specific plant
    if data.plant and data.plant.strip():
        clean_plant = data.plant.strip().lower()
        category = CROP_TO_CATEGORY.get(clean_plant)

        if not category:
            return {
                "error": (
                    f"Unknown plant '{data.plant}'. Supported:"
                    f" {list(CROP_TO_CATEGORY.keys())}"
                )
            }

        score = category_scores[category]

        return {
            "mode": "plant_specific",
            "plant": data.plant,
            "category_used": category,
            "rating_percent": score,
            "grade": score_to_grade(score),
            "general_rating_percent": general_score,
            "general_grade": general_grade,
            "status": (
                "Optimal"
                if score >= 75
                else ("Moderate" if score >= 50 else "Poor")
            ),
            "remediation_tip": tip,
        }

    # MODE 2: General soil quality (no plant chosen)
    best_category = max(category_scores, key=category_scores.get)

    return {
        "mode": "general",
        "rating_percent": general_score,
        "grade": general_grade,
        "general_rating_percent": general_score,
        "general_grade": general_grade,
        "best_suited_for": best_category,
        "breakdown": category_scores,
        "status": (
            "Optimal"
            if general_score >= 75
            else ("Moderate" if general_score >= 50 else "Poor")
        ),
        "remediation_tip": tip,
    }


@app.post("/analysis-logs", status_code=201)
def create_analysis_log(
    data: AnalysisLogInput,
    user: AuthenticatedUser = Depends(get_current_user),
):
    if (data.latitude is None) != (data.longitude is None):
        raise HTTPException(
            status_code=422,
            detail="Latitude and longitude must be supplied together.",
        )

    with _psycopg_connect() as connection:
        with connection.cursor() as cursor:
            cursor.execute(
                """
                SELECT crop_id, ph_min, ph_max, ec_max,
                       moisture_min, moisture_max, temperature_min,
                       temperature_max, baseline_source, is_verified
                FROM phil_crops
                WHERE lower(crop_name) = lower(%s)
                """,
                (data.crop_name,),
            )
            crop = cursor.fetchone()
            if crop is None:
                raise HTTPException(
                    status_code=422,
                    detail=f"No local baseline for crop '{data.crop_name}'.",
                )

            (
                crop_id,
                ph_min,
                ph_max,
                ec_max,
                moisture_min,
                moisture_max,
                temp_min,
                temp_max,
                baseline_source,
                baseline_is_verified,
            ) = crop
            crop_matches = sum(
                (
                    ph_min <= data.ph <= ph_max,
                    data.ec <= ec_max,
                    moisture_min <= data.moisture <= moisture_max,
                    temp_min <= data.temperature <= temp_max,
                )
            )
            crop_grade = _grade(crop_matches)
            ph_delta = data.ph - ((ph_min + ph_max) / 2)
            ec_delta = data.ec - ec_max

            cursor.execute(
                """
                INSERT INTO analysis_logs (
                    analysis_id, user_id, scanned_at, soil_ph, salinity_ec, moisture_pct,
                    soil_temp_c, visual_soil_class, general_grade, geom
                )
                VALUES (
                    %s, %s, %s, %s, %s, %s, %s, %s, %s,
                    CASE
                        WHEN %s::double precision IS NULL THEN NULL
                        ELSE ST_SetSRID(ST_MakePoint(%s, %s), 4326)
                    END
                )
                ON CONFLICT (analysis_id) DO NOTHING
                """,
                (
                    data.id,
                    user.user_id,
                    data.scanned_at,
                    data.ph,
                    data.ec,
                    data.moisture,
                    data.temperature,
                    data.visual_soil_class,
                    _general_grade(data),
                    data.longitude,
                    data.longitude,
                    data.latitude,
                ),
            )
            cursor.execute(
                "SELECT user_id FROM analysis_logs WHERE analysis_id = %s",
                (data.id,),
            )
            existing_user = cursor.fetchone()
            if existing_user is None or existing_user[0] != user.user_id:
                raise HTTPException(
                    status_code=409,
                    detail="This analysis ID is already associated with another account.",
                )
            cursor.execute(
                """
                INSERT INTO crop_suitability (
                    analysis_id, crop_id, ph_delta, ec_delta,
                    crop_relative_grade, suitability_percent
                )
                VALUES (%s, %s, %s, %s, %s, %s)
                ON CONFLICT (analysis_id, crop_id) DO NOTHING
                """,
                (
                    data.id,
                    crop_id,
                    ph_delta,
                    ec_delta,
                    crop_grade,
                    crop_matches * 25,
                ),
            )

    return {
        "id": str(data.id),
        "general_grade": _general_grade(data),
        "crop_relative_grade": crop_grade,
        "ph_delta": round(ph_delta, 3),
        "ec_delta": round(ec_delta, 3),
        "baseline_source": baseline_source,
        "baseline_is_verified": baseline_is_verified,
        "synced": True,
    }


@app.get("/analysis-logs")
def list_analysis_logs(user: AuthenticatedUser = Depends(get_current_user)):
    with _psycopg_connect() as connection:
        with connection.cursor() as cursor:
            cursor.execute(
                """
                SELECT
                    a.analysis_id, a.scanned_at, a.soil_ph, a.salinity_ec,
                    a.moisture_pct, a.soil_temp_c, a.visual_soil_class,
                    a.general_grade, c.crop_name, s.crop_relative_grade
                FROM analysis_logs AS a
                LEFT JOIN crop_suitability AS s
                    ON s.analysis_id = a.analysis_id
                LEFT JOIN phil_crops AS c ON c.crop_id = s.crop_id
                WHERE (%s IN ('agronomist', 'admin') OR a.user_id = %s)
                ORDER BY a.scanned_at DESC
                LIMIT 500
                """,
                (user.role, user.user_id),
            )
            rows = cursor.fetchall()
    return [
        {
            "id": str(row[0]),
            "scanned_at": row[1].isoformat(),
            "ph": row[2],
            "ec": row[3],
            "moisture": row[4],
            "temperature": row[5],
            "visual_soil_class": row[6],
            "general_grade": row[7],
            "crop_name": row[8],
            "crop_relative_grade": row[9],
        }
        for row in rows
    ]


@app.get("/mao/heatmap")
def get_mao_heatmap(user: AuthenticatedUser = Depends(get_current_user)):
    if user.role not in {"agronomist", "admin"}:
        raise HTTPException(
            status_code=403, detail="Agronomist or admin access is required."
        )
    with _psycopg_connect() as connection:
        with connection.cursor() as cursor:
            cursor.execute(
                """
                WITH clustered AS (
                    SELECT
                        geom::geometry AS point,
                        general_grade,
                        ST_ClusterDBSCAN(
                            geom::geometry, eps := 0.003, minpoints := 5
                        ) OVER () AS cluster_id
                    FROM analysis_logs
                    WHERE geom IS NOT NULL
                )
                SELECT
                    cluster_id,
                    ST_X(ST_Centroid(ST_Collect(point))) AS longitude,
                    ST_Y(ST_Centroid(ST_Collect(point))) AS latitude,
                    count(*) AS sample_count,
                    count(*) FILTER (WHERE general_grade IN ('S', 'A')) AS healthy_count
                FROM clustered
                WHERE cluster_id IS NOT NULL
                GROUP BY cluster_id
                ORDER BY cluster_id
                """
            )
            clusters = cursor.fetchall()

    return {
        "type": "FeatureCollection",
        "features": [
            {
                "type": "Feature",
                "geometry": {
                    "type": "Point",
                    "coordinates": [longitude, latitude],
                },
                "properties": {
                    "sample_count": sample_count,
                    "healthy_count": healthy_count,
                },
            }
            for _, longitude, latitude, sample_count, healthy_count in clusters
        ],
    }