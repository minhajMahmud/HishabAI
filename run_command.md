frontnend
cd /data2/HishabAI/frontend/flutter_app
flutter run -d web-server --web-port 5050 --dart-define=API_BASE_URL=http://localhost:8000

Backend
cd /data2/HishabAI/backend
PYTHONPATH=.:.. .venv/bin/alembic upgrade head
PYTHONPATH=.:.. .venv/bin/uvicorn app.main:app --reload --port 8000

windows:
cd D:\HishabAI\backend
$env:PYTHONPATH = ".;.."
.\.venv\Scripts\alembic.exe upgrade head
.\.venv\Scripts\uvicorn.exe app.main:app --reload --port 8000
