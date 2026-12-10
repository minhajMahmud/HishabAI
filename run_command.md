## Easy Cross-Platform Run (Windows / Linux / macOS)

### Option 1: One-command Backend (Docker or Local Python auto-detect)
```bash
python run.py
```
*(Or force local Python without Docker: `python run.py --local`)*

### Option 2: Frontend (Flutter Web)
```bash
python run.py --frontend
```

---

/// first frontend
cd /data2/HishabAI/frontend/flutter_app
flutter run -d web-server --web-port 5050 --dart-define=API_BASE_URL=http://localhost:8000
/// second frontend
cd /data2/HishabAI/frontend/flutter_app
flutter run -d chrome --web-port 5050 --dart-define=API_BASE_URL=http://localhost:8000
               
Backend
cd /data2/HishabAI/backend
PYTHONPATH=.:.. .venv/bin/alembic upgrade head
PYTHONPATH=.:.. .venv/bin/uvicorn app.main:app --reload --port 8000
