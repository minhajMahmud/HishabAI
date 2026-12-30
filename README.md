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

Start here: [system documentation](docs/architecture/system_documentation.md) (architecture, portals, recent changes) and [project structure](docs/architecture/project_structure.md).

---

## Prerequisites

- **Python** 3.11+ (with `venv`)
- **Flutter SDK** (3.50+ / Dart 3.14+)
- **System binaries** (for local AI/OCR): `tesseract-ocr` (with `ben` + `eng` traineddata) and `ffmpeg`

---

## 1. Backend Setup & Run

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

## Run on One PC and Access from Other Devices

Full step-by-step guide: [lan_connection.md](lan_connection.md).

One Ubuntu PC runs everything; phones and laptops on the same Wi-Fi open the app in their browser (no APK, no Flutter).
The backend serves the Flutter web build and the API from one address, so there is no CORS setup and no IP baked into
the build: if the PC's IP changes, nothing needs rebuilding.

**First time on the host PC**

```bash
python3 run.py --local        # creates backend/.venv and backend/.env, runs migrations; stop with Ctrl+C
```

**Start**

```bash
./scripts/start-lan.sh            # prints e.g. http://192.168.1.28:8000
./scripts/start-lan.sh --https    # same, over HTTPS with a self-signed certificate (needed for voice recording)
./scripts/start-lan.sh --rebuild  # force a fresh web build (it rebuilds automatically when lib/ or web/ changed)
PORT=9000 ./scripts/start-lan.sh  # another port
```

The script checks dependencies and the port, finds the LAN IP, builds the web app if needed
(`flutter build web --dart-define=API_BASE_URL=/`), runs `alembic upgrade head`, and starts uvicorn on `0.0.0.0`.

**Stop:** press `Ctrl+C` in that terminal.

**Allow phones through the firewall (once, LAN only; do not disable ufw):**

```bash
sudo ufw allow from 192.168.1.0/24 to any port 8000 proto tcp   # use the subnet and port the script prints
```

**On each phone:** join the same Wi-Fi, open the printed URL (e.g. `http://192.168.1.28:8000`), register or log in.
With `--https`, the browser warns about the certificate once: tap *Advanced* > *Proceed*.

**Good to know**

- Each browser keeps its own local copy of its shop data (SQLite in the browser) and syncs it to the host.
- The microphone (voice entry, invoice voice explanation) only works over HTTPS or on `localhost`; on plain
  `http://<IP>` phones can still type, take/upload invoice photos and PDFs.
- `/docs` (API explorer) is switched off in this mode. Secrets stay in `backend/.env` on the host; the web build contains
  no secrets (it only knows "call the server this page came from").
- PostgreSQL and Ollama ports in `docker-compose.yml` are bound to `127.0.0.1`, so LAN devices cannot reach them.
- This is for a trusted private network only. For internet access use a real domain, a proper TLS certificate,
  `APP_ENV=production`, and a production deployment.

**Troubleshooting**

| Problem | Fix |
|---|---|
| `port 8000 is already in use` | Stop the program shown, or `PORT=9000 ./scripts/start-lan.sh` |
| Works on the PC, not on the phone | Same Wi-Fi? (guest networks often isolate devices) · run the `ufw allow` line · check the IP the script printed |
| Phone shows an old version | `./scripts/start-lan.sh --rebuild`, then reload the page |
| Voice button shows an error on the phone | Use `--https` |
| `backend virtualenv missing` / `.env missing` | Run `python3 run.py --local` once |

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
- [Google Drive Backup](file:///data2/HishabAI/docs/deployment/google_drive_backup.md)
- [UI Design System](file:///data2/HishabAI/docs/ui/design_system.md)
- [Implementation Roadmap](file:///data2/HishabAI/docs/development/implementation_roadmap.md)
