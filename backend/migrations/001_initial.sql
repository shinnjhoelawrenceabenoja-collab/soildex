CREATE EXTENSION IF NOT EXISTS postgis;

CREATE TABLE roles (
    role_id SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    role_name TEXT NOT NULL UNIQUE
);

INSERT INTO roles (role_name)
VALUES ('user'), ('agronomist'), ('admin')
ON CONFLICT (role_name) DO NOTHING;

CREATE TABLE users (
    user_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    role_id SMALLINT NOT NULL REFERENCES roles(role_id),
    full_name TEXT NOT NULL,
    email TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX users_email_lower_idx ON users (lower(email));

CREATE TABLE phil_crops (
    crop_id SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    crop_name TEXT NOT NULL UNIQUE,
    ph_min DOUBLE PRECISION NOT NULL,
    ph_max DOUBLE PRECISION NOT NULL,
    ec_max DOUBLE PRECISION NOT NULL,
    moisture_min DOUBLE PRECISION NOT NULL,
    moisture_max DOUBLE PRECISION NOT NULL,
    temperature_min DOUBLE PRECISION NOT NULL,
    temperature_max DOUBLE PRECISION NOT NULL,
    baseline_source TEXT NOT NULL,
    is_verified BOOLEAN NOT NULL DEFAULT FALSE,
    CHECK (ph_min BETWEEN 0 AND 14 AND ph_max BETWEEN 0 AND 14),
    CHECK (ph_min <= ph_max),
    CHECK (ec_max >= 0),
    CHECK (moisture_min >= 0 AND moisture_max <= 100),
    CHECK (moisture_min <= moisture_max),
    CHECK (temperature_min >= -10 AND temperature_max <= 60),
    CHECK (temperature_min <= temperature_max)
);

CREATE TABLE analysis_logs (
    analysis_id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(user_id),
    scanned_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    soil_ph DOUBLE PRECISION NOT NULL CHECK (soil_ph BETWEEN 0 AND 14),
    salinity_ec DOUBLE PRECISION NOT NULL CHECK (salinity_ec BETWEEN 0 AND 20),
    moisture_pct DOUBLE PRECISION NOT NULL CHECK (moisture_pct BETWEEN 0 AND 100),
    soil_temp_c DOUBLE PRECISION NOT NULL CHECK (soil_temp_c BETWEEN -10 AND 60),
    visual_soil_class TEXT NOT NULL,
    general_grade CHAR(1) NOT NULL CHECK (general_grade IN ('S', 'A', 'B', 'C', 'D')),
    geom GEOMETRY(Point, 4326)
);

CREATE TABLE crop_suitability (
    analysis_id UUID NOT NULL REFERENCES analysis_logs(analysis_id) ON DELETE CASCADE,
    crop_id SMALLINT NOT NULL REFERENCES phil_crops(crop_id),
    ph_delta DOUBLE PRECISION NOT NULL,
    ec_delta DOUBLE PRECISION NOT NULL,
    crop_relative_grade CHAR(1) NOT NULL
        CHECK (crop_relative_grade IN ('S', 'A', 'B', 'C', 'D')),
    suitability_percent SMALLINT NOT NULL CHECK (suitability_percent BETWEEN 0 AND 100),
    PRIMARY KEY (analysis_id, crop_id)
);

CREATE INDEX analysis_logs_geom_gist ON analysis_logs USING GIST (geom);
CREATE INDEX analysis_logs_scanned_at_idx ON analysis_logs (scanned_at DESC);
CREATE INDEX crop_suitability_crop_id_idx ON crop_suitability (crop_id);

INSERT INTO phil_crops (
    crop_name, ph_min, ph_max, ec_max, moisture_min, moisture_max,
    temperature_min, temperature_max, baseline_source, is_verified
)
VALUES
    ('Paddy Rice', 5.5, 6.5, 1.5, 40, 80, 18, 36,
     'Provisional study range; requires local MAO verification.', FALSE),
    ('Cacao', 6.0, 7.0, 1.5, 25, 55, 18, 36,
     'Provisional study range; requires local MAO verification.', FALSE),
    ('Banana', 5.5, 7.0, 1.5, 30, 60, 18, 36,
     'Provisional study range; requires local MAO verification.', FALSE)
ON CONFLICT (crop_name) DO NOTHING;
