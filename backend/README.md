# HishabAI backend

FastAPI + SQLAlchemy + Alembic. The API is documented in `docs/api/api_reference.md`, the schema in `docs/database/schema.md`, and the design choices in ADR-009.

## Run locally

Follow these steps in order:

1. Make sure the system tools are installed: `tesseract` (with `ben` and `eng` language data) and `ffmpeg`.
2. Set up the environment and run the migrations:

   ```bash
   cd backend
   python3 -m venv .venv && .venv/bin/pip install -r requirements-dev.txt
   cp ../.env.example .env        # then set JWT_SECRET and DATABASE_URL
   .venv/bin/alembic upgrade head
   ```

3. Start the server:

   ```bash
   PYTHONPATH=.:.. .venv/bin/uvicorn app.main:app --reload
   ```

`PYTHONPATH` includes `..` so the backend can import `ai_services`.

The first voice request downloads the Whisper weights (~0.5 GB for `small`).

The Flutter app uses this server when built with `--dart-define=API_BASE_URL=http://<host>:8000`. Use `10.0.2.2` instead of `<host>` on the Android emulator.

## Admin accounts
There is no public admin registration (Amendment A1, AR-ADM-01). Create an admin on the server:

```bash
PYTHONPATH=.:.. .venv/bin/python -m app.cli create-admin --name "Full Name" --mobile 01XXXXXXXXX
```

The command asks for the password twice without echoing it. It never accepts the password as an argument. It also writes an `admin.provision` audit entry.

## Tests
```bash
.venv/bin/python -m pytest                      # in-memory SQLite, no models needed
RUN_MODEL_TESTS=1 .venv/bin/python -m pytest -m models   # real Tesseract on a fixture image
```
Tests use SQLite. Production targets PostgreSQL; row locks and Postgres-specific SQL are not exercised by these tests.

## Backups
`scripts/backup_db.sh` runs `pg_dump` with retention; see the header of that script for the cron line and the restore command.
