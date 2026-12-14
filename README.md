# HishabAI

AI-assisted, offline-first digital bookkeeping and business management platform for Bangladeshi small and medium-sized businesses (Bangla voice entry, invoice OCR, digital khata, inventory, cash flow, and role-based portals).

## Project Structure

| Directory | Purpose |
|---|---|
| `frontend/flutter_app/` | Flutter app (feature-first clean architecture, Material 3, Bangla & English) |
| `backend/app/` | FastAPI server: auth, RBAC, bookkeeping APIs, sync, admin, and AI orchestration |
| `ai_services/` | Local AI services: Bangla STT (`faster-whisper`), transaction parser, OCR (`tesseract`), and BI |
| `database/` | Alembic migrations (`0001`–`0004`), seeds, and schema documentation |
| `docs/` | SRS (`docs/SRS.pdf`), role/RBAC analysis, UI specs, API reference, and roadmap |
| `scripts/`, `infrastructure/` | Backup script (`scripts/backup_db.sh`) and deployment config |

Start here for architecture details: [docs/architecture/project_structure.md](docs/architecture/project_structure.md).

---

## Prerequisites

- **Python** 3.11+ (with `venv`)
- **Flutter SDK** (3.50+ / Dart 3.14+)
- **System binaries** (for local AI/OCR): `tesseract-ocr` (with `ben` + `eng` traineddata) and `ffmpeg`

---

## 1. Backend Setup & Run

### Run with Docker Compose

Requires Docker Desktop with Compose. From the repository root, copy `.env.example` to `.env`, replace `JWT_SECRET` with a random value of at least 32 characters, then start the Flutter Web frontend, API, and PostgreSQL:

```bash
docker compose up --build
```

Compose applies database migrations before starting the API. Open the frontend at `http://localhost:5050`; the API is at `http://localhost:8000` and its health check at `http://localhost:8000/health`. Uploaded files, PostgreSQL data, and downloaded Whisper models are stored in named Docker volumes. To stop the services, press `Ctrl+C`; run `docker compose down` to stop them, or `docker compose down -v` to also delete the stored data.

The Compose setup is for local development; it does not include TLS or an Ollama service. Ollama-backed enrichment is disabled by default and can be enabled by setting `OLLAMA_ENABLED=true` and configuring a reachable `OLLAMA_BASE_URL` in `.env`.

### Run without Docker

```bash
cd /data2/HishabAI/backend
python3 -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
```

1. **Configure environment (`backend/.env`):**
   Ensure `DATABASE_URL` (e.g. `sqlite:///./dev.db` for local dev or PostgreSQL URL) and `JWT_SECRET` (at least 32 characters) are set.
2. **Apply database migrations:**
   ```bash
   cd /data2/HishabAI/backend
   .venv/bin/alembic upgrade head
   ```
3. **Provision a Platform Admin account** (admins cannot register from the UI):
   ```bash
   cd /data2/HishabAI/backend
   .venv/bin/python -m app.cli create-admin --name "Platform Admin" --mobile 01880129372
   ```
   *(Password must be 8–128 characters with uppercase, lowercase, a digit, and a special character.)*
4. **Start the FastAPI server:**
   `PYTHONPATH=/data2/HishabAI` is required so `backend` can import `ai_services/`. Use `--host 0.0.0.0` so Android emulators and local devices can connect:
   ```bash
   cd /data2/HishabAI/backend
   PYTHONPATH=/data2/HishabAI .venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
   ```
   Verify health: `curl http://127.0.0.1:8000/health` → `{"status":"ok"}`.

---

## 2. Flutter App Run

Pass `--dart-define=API_BASE_URL=...` to connect Flutter to the running backend:

- **Linux Desktop / Chrome:**
  ```bash
  cd /data2/HishabAI/frontend/flutter_app
  flutter run -d linux --dart-define=API_BASE_URL=http://127.0.0.1:8000
  ```
- **Android Emulator** (`10.0.2.2` maps to your host machine's `127.0.0.1`):
  ```bash
  cd /data2/HishabAI/frontend/flutter_app
  flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
  ```
- **Physical Android Device** (same Wi-Fi network):
  ```bash
  cd /data2/HishabAI/frontend/flutter_app
  flutter run --dart-define=API_BASE_URL=http://<YOUR_PC_LOCAL_IP>:8000
  ```
- **Offline / Mock Mode** (no backend required; in-memory auth & demo AI):
  ```bash
  cd /data2/HishabAI/frontend/flutter_app
  flutter run
  ```

---

## 3. Account Roles & Access

| Role | How to Access |
|---|---|
| **Merchant / Shop Owner** | Tap **Create account** on Login → select **I run a shop** → register → complete **Shop Setup**. |
| **Shop Worker** | Owner adds the worker in **More → Workers** to generate an 8-digit one-time invite code. Worker taps **Have an invitation code?** on Login, enters mobile + code + new password. |
| **Platform Admin** | Provisioned via `python -m app.cli create-admin` (above), then log in on Login screen. |
| **Customer** *(prototype)* | Tap **Create account** → **I'm a customer** → verify mobile with the 6-digit OTP printed in the `uvicorn` terminal (or `123456` in mock mode). |

---

## 4. Running Tests

- **Backend (`pytest`):**
  ```bash
  cd /data2/HishabAI/backend
  .venv/bin/pytest
  ```
- **Flutter (`flutter analyze` & `flutter test`):**
  ```bash
  cd /data2/HishabAI/frontend/flutter_app
  flutter analyze
  flutter test
  ```

---

## 5. Key Documentation

- [SRS & Role Amendment](file:///data2/HishabAI/docs/requirements/srs_amendment_roles.md)
- [Role Analysis & RBAC](file:///data2/HishabAI/docs/requirements/role_analysis_and_access_control.md)
- [API Reference](file:///data2/HishabAI/docs/api/api_reference.md)
- [Database Schema](file:///data2/HishabAI/docs/database/schema.md)
- [UI Design System](file:///data2/HishabAI/docs/ui/design_system.md)
- [Implementation Roadmap](file:///data2/HishabAI/docs/development/implementation_roadmap.md)
