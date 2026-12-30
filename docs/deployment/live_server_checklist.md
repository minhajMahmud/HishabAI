# HishabAI — Live Server Hosting Checklist

- **Code:** branch `master`. Database at Alembic head `0010`.
- **Checked against the dev PC:** 2026-12-30.
- **Database schema:** `docs/database/schema.md`.

All AI runs on the server itself. No outside AI service (OpenAI, Claude, Gemini, Google, AWS, Azure) is used.

## 1. Server

| Item | Value |
|---|---|
| Minimum | 4 CPU cores, 8 GB RAM, 40 GB SSD |
| Recommended | 16 GB RAM if the vision model is on |
| GPU | Optional. Whisper uses CUDA if found, otherwise CPU. |
| OS | Ubuntu 24.04 LTS or Debian 12 |
| Domain | A domain name pointing to the server (DNS A record) |
| HTTPS | TLS certificate (Let's Encrypt) |

## 2. AI models (download once)

| Model | Size | Use | Setting |
|---|---|---|---|
| `SayedShaun/bengali-whisper-medium-ct2` | ~775 MB | Voice to text (Bangla) | `WHISPER_MODEL` |
| `qwen2.5:1.5b` | 986 MB | Fills in voice/memo text the rules cannot read | `OLLAMA_MODEL` |
| `qwen2.5vl:3b` | 3.2 GB | Reads memo photos Tesseract cannot | `OCR_VISION_MODEL` |
| Tesseract `ben` + `eng` | — | OCR of memo photos and PDFs | `OCR_LANGUAGES=ben+eng` |

- **Whisper:** downloads from Hugging Face on the first voice request, so the server needs internet once. To avoid a slow first request, download it ahead of time:
  ```bash
  python -c "from huggingface_hub import snapshot_download; snapshot_download('SayedShaun/bengali-whisper-medium-ct2')"
  ```
  Do not use Whisper `tiny` or `small`: they cannot read Bangla.
- **Ollama models:** `ollama pull qwen2.5:1.5b` and `ollama pull qwen2.5vl:3b`.
- **Tesseract languages:** `apt install tesseract-ocr-ben tesseract-ocr-eng`.

## 3. Software

"Dev PC" is the version the project was tested with. On the server, use the same major version or newer.

| Software | Dev PC | Server |
|---|---|---|
| Python | 3.12.10 (venv) | 3.12 or 3.13 (Docker image: `python:3.13-slim`) |
| PostgreSQL | — (dev uses SQLite) | 16 |
| Ollama | 0.40.3 | 0.40 or newer |
| Tesseract OCR | 5.4.0 | 5.x with `ben` + `eng` |
| FFmpeg | 9.0.2 | any recent version |
| Poppler (`pdftoppm`, for PDF memos) | 26.09.0 | any recent version |
| Nginx or Caddy | — | HTTPS reverse proxy |
| Docker | — (not installed) | optional: `Dockerfile`, `docker-compose.yml` |
| Flutter (to build the app) | 3.50.2 | 3.50.x |

```bash
apt install tesseract-ocr tesseract-ocr-ben tesseract-ocr-eng poppler-utils ffmpeg postgresql nginx
```

## 4. Python packages

Run `pip install -r backend/requirements.txt`. The file pins the exact versions tested on the dev PC:

| Package | Version |
|---|---|
| fastapi | 0.166.0 |
| uvicorn[standard] | 0.56.0 |
| SQLAlchemy | 2.1.10 |
| psycopg[binary] | 3.3.10 |
| alembic | 1.20.1 |
| pydantic | 2.14.4 |
| pydantic-settings | 2.16.4 |
| python-dotenv | 1.2.4 |
| python-multipart | 0.0.34 |
| faster-whisper | 1.2.1 |
| ctranslate2 | 4.9.2 |
| huggingface_hub | 2.6.0 |
| numpy | 2.5.5 |
| imageio-ffmpeg | 0.8.2 |

## 5. Settings (`backend/.env`)

Never commit this file, and never put it in the app. Every value below is read from `backend/.env`, including the AI settings. A real environment variable (systemd, Docker) overrides the same name in the file.

```env
APP_ENV=production
DATABASE_URL=postgresql+psycopg://<user>:<strong password>@127.0.0.1:5432/hishabai
JWT_SECRET=<48+ random characters: python3 -c "import secrets; print(secrets.token_urlsafe(48))">
JWT_EXPIRE_MINUTES=60
SESSION_IDLE_MINUTES=30
CORS_ORIGINS=["https://app.example.com"]
UPLOAD_DIR=/var/lib/hishabai/uploads
WHISPER_MODEL=SayedShaun/bengali-whisper-medium-ct2
WHISPER_DEVICE=auto
TESSERACT_CMD=tesseract
OCR_LANGUAGES=ben+eng
OLLAMA_BASE_URL=http://127.0.0.1:11434
OLLAMA_MODEL=qwen2.5:1.5b
OLLAMA_ENABLED=true
OCR_VISION_ENABLED=true
OCR_VISION_MODEL=qwen2.5vl:3b
SHOP_TIMEZONE=Asia/Dhaka
```

- **`JWT_SECRET`:** the server refuses to start if it is shorter than 32 characters.
- **`CORS_ORIGINS`:** list only the web app's own HTTPS address. Never use `"*"`.

`docker-compose.yml` is for development only. Do not use it on the live server as it is:

- it uses `WHISPER_MODEL=tiny`, CORS `"*"`, a dev password and a dev secret;
- it does not pull `qwen2.5vl:3b`;
- it opens port 8000 on all network interfaces.

## 6. Network and security

- **Firewall:** open only ports 80 and 443. Keep the firewall on.
- **Local only:** keep PostgreSQL (5432) and Ollama (11434) on 127.0.0.1. Ollama has no login.
- **Backend:** run it on 127.0.0.1:8000, reachable only through the reverse proxy.
- **Proxy headers:** the proxy must send `X-Forwarded-Proto: https`. In production the backend refuses plain HTTP, except `/health`.
- **Proxy limits:**
  - `client_max_body_size 20m`, because memo photos go up to 10 MB and audio up to 15 MB.
  - `proxy_read_timeout 200s`, because AI requests can take up to 180 s.
- **Endpoints:** do not expose any admin or debug endpoints.

## 7. First start

1. Install the software (section 3) and pull the models (section 2).
2. Create the PostgreSQL database and user.
3. Write `backend/.env` (section 5).
4. Create the tables:
   ```bash
   cd backend && alembic upgrade head
   ```
5. Create the admin account:
   ```bash
   cd backend && python -m app.cli create-admin --name "Full Name" --mobile 01XXXXXXXXX
   ```
6. Start the backend as a systemd service:
   ```bash
   uvicorn app.main:app --host 127.0.0.1 --port 8000
   ```
7. Open `https://<your domain>/health` and check that it answers.
8. Build the Android app:
   ```bash
   flutter build apk --dart-define=API_BASE_URL=https://<your domain>
   ```
   For the web app, run `flutter build web --dart-define=API_BASE_URL=https://<your domain>`. Then add its address to `CORS_ORIGINS`.
