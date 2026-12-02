# SoilDex

SoilDex is an offline-first Flutter soil-diagnostic prototype for Cabadbaran
City. The current build supports manual entry of pH, electrical conductivity,
moisture, and temperature; provisional general and crop-relative grades; local
scan storage; and retryable synchronization to the FastAPI service.

## Run the Flutter app

```powershell
flutter pub get
flutter run -d chrome --dart-define=SOILDEX_API_URL=http://localhost:8000
```

For an Android emulator, set the API URL to
`http://10.0.2.2:8000`. Physical devices need the development computer's LAN
address. Scans are retained locally when the API is unavailable and sync is
retried when connectivity returns or the dashboard's sync button is used.

## Run the API and database

This machine currently has PostgreSQL 18.6 running on `localhost:5432` (the
study document specifies PostgreSQL 16). The local `soildex` database already
has PostGIS enabled. For a fresh database, create a database named `soildex`
in pgAdmin, enable the PostGIS extension, then run the SQL files in
`backend/migrations` in numeric order using that database's Query Tool. For an
existing SoilDex database, apply only `002_auth_roles.sql`.

Set up the backend virtual environment and apply the schema:

```powershell
cd backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
$env:SOILDEX_DATABASE_URL = "postgresql://user:password@localhost:5432/soildex"
$env:SOILDEX_AUTH_SECRET = (python -c "import secrets; print(secrets.token_urlsafe(48))")
psql $env:SOILDEX_DATABASE_URL -f migrations/001_initial.sql
psql $env:SOILDEX_DATABASE_URL -f migrations/002_auth_roles.sql
uvicorn main:app --reload
```

The PostgreSQL service is installed and running. Python 3.13.17 is on the
current Windows user's PATH. If `psql` is not available, run the migration
files in pgAdmin's Query Tool while connected to `soildex`.

The API provides `POST /auth/register`, `POST /auth/login`, and `GET /auth/me`.
Passwords are stored as salted PBKDF2 hashes. Registration creates the `user`
role only; an administrator must assign `agronomist` or `admin` to approved
accounts in pgAdmin. Authenticated `POST /analysis-logs` stores each reading
under its owner, and `GET /analysis-logs` returns the user's own readings (or
all readings to agronomists/admins). `GET /mao/heatmap` is restricted to those
elevated roles and returns cluster centroids and counts only; DBSCAN excludes
clusters with fewer than five observations instead of exposing farm locations.

To assign an approved account an elevated role in pgAdmin, update the role by
email in the Query Tool:

```sql
UPDATE users
SET role_id = (SELECT role_id FROM roles WHERE role_name = 'agronomist')
WHERE lower(email) = lower('approved@example.com');
```

Use `admin` instead of `agronomist` only for trusted administrators.

Run the Flutter app with the same API URL and set a strong, private
`SOILDEX_AUTH_SECRET` for the backend. Do not commit either database credentials
or the signing secret. On Android emulator use `http://10.0.2.2:8000`; physical
devices need the development computer's LAN address.

## Current study constraints

* Crop tolerance values are provisional ranges and are seeded as unverified.
  MAO/agronomist validation is required before research or field use.
* Manual sensor entry is the main path and remains available without Bluetooth.
  The optional BLE testing switch checks adapter state, scans, and connects to
  nearby devices, but does not read soil values because the probe's GATT service
  and characteristic protocol are not defined yet. The image CNN is also not
  configured; SoilDex never infers texture from moisture.
* Remediation guidance is qualitative. Quantitative amendment doses require
  validated local crop/soil baselines and laboratory-specific inputs; SoilDex
  does not invent a dose.
* Authentication and role-gated log access are implemented for testing.
  Production still needs HTTPS, account recovery/administration, validated
  crop baselines, and a dedicated MAO web dashboard.
* The existing `/rate-soil` endpoint is retained for compatibility with the
  starter model; the offline Flutter diagnostic flow does not use it.

## Checks

```powershell
flutter analyze
flutter test
```
