"""Cross-platform launcher for HishabAI (Windows, Linux, macOS).

Usage:
  python run.py              # Auto-detect Docker (recommended) or fall back to local Python
  python run.py --local      # Force local Python venv (creates venv & .env if missing)
  python run.py --frontend   # Launch Flutter Web frontend on http://localhost:5050
"""
from __future__ import annotations

import argparse
import os
import platform
import shutil
import socket
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BACKEND = ROOT / "backend"
FRONTEND = ROOT / "frontend" / "flutter_app"


def _find_tesseract() -> str:
    found = shutil.which("tesseract")
    if found:
        return "tesseract"
    if platform.system() == "Windows":
        for drive in ("C", "B", "D"):
            candidate = Path(f"{drive}:/Program Files/Tesseract-OCR/tesseract.exe")
            if candidate.is_file():
                return str(candidate)
    return "tesseract"


def _ensure_local_env() -> None:
    env_file = BACKEND / ".env"
    if env_file.is_file():
        return
    tesseract = _find_tesseract()
    env_file.write_text(
        "\n".join([
            "APP_ENV=development",
            "DATABASE_URL=sqlite:///./dev.db",
            "JWT_SECRET=hishabai_local_dev_secret_key_9f8e7d6c5b4a3210abcdef1234567890",
            "JWT_EXPIRE_MINUTES=60",
            "SESSION_IDLE_MINUTES=30",
            "UPLOAD_DIR=uploads",
            "WHISPER_MODEL=tiny",
            "WHISPER_DEVICE=auto",
            f"TESSERACT_CMD={tesseract}",
            "OLLAMA_BASE_URL=http://localhost:11434",
            "OLLAMA_MODEL=qwen2.5:1.5b",
            "OLLAMA_ENABLED=true",
            'CORS_ORIGINS=["http://localhost:5050","http://127.0.0.1:5050","http://localhost:8080","*"]',
            "API_BASE_URL=http://127.0.0.1:8000",
        ]) + "\n",
        encoding="utf-8",
    )
    print(f"Created {env_file} (TESSERACT_CMD={tesseract})")


def _venv_python() -> Path:
    if platform.system() == "Windows":
        return BACKEND / ".venv" / "Scripts" / "python.exe"
    return BACKEND / ".venv" / "bin" / "python"


def _run_docker() -> int:
    print("Starting HishabAI stack via Docker Compose (db + ollama + backend)...")
    return subprocess.call(["docker", "compose", "up", "--build"], cwd=ROOT)


def _run_local_backend() -> int:
    _ensure_local_env()
    py = _venv_python()
    if not py.is_file():
        print("Creating backend virtual environment...")
        subprocess.check_call([sys.executable, "-m", "venv", str(BACKEND / ".venv")])
        subprocess.check_call([str(py), "-m", "pip", "install", "-r", "requirements.txt"], cwd=BACKEND)
    env = {**os.environ, "PYTHONPATH": f".{os.pathsep}.."}
    subprocess.check_call([str(py), "-m", "alembic", "upgrade", "head"], cwd=BACKEND, env=env)
    print("Starting FastAPI backend at http://127.0.0.1:8000 ...")
    return subprocess.call(
        [str(py), "-m", "uvicorn", "app.main:app", "--reload", "--port", "8000"],
        cwd=BACKEND,
        env=env,
    )


def _pick_web_port(preferred: tuple[int, ...] = (5050, 8080, 8088, 3000)) -> int:
    for port in preferred:
        try:
            with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
                s.bind(("0.0.0.0", port))
            return port
        except OSError:
            continue
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("0.0.0.0", 0))
        return int(s.getsockname()[1])


def _run_frontend() -> int:
    flutter = shutil.which("flutter")
    if not flutter and platform.system() == "Windows":
        candidate = Path("C:/flutter/bin/flutter.bat")
        if candidate.is_file():
            flutter = str(candidate)
    if not flutter:
        print("Error: 'flutter' not found in PATH.", file=sys.stderr)
        return 1
    port = _pick_web_port()
    print(f"Starting Flutter Web on http://localhost:{port} ...")
    return subprocess.call(
        [
            flutter,
            "run",
            "-d",
            "chrome",
            "--web-port",
            str(port),
            "--no-web-resources-cdn",
            "--dart-define=API_BASE_URL=http://127.0.0.1:8000",
        ],
        cwd=FRONTEND,
    )


def main() -> int:
    parser = argparse.ArgumentParser(description="Cross-platform HishabAI runner")
    parser.add_argument("--local", action="store_true", help="Run backend locally without Docker")
    parser.add_argument("--frontend", action="store_true", help="Run Flutter Web frontend")
    args = parser.parse_args()

    if args.frontend:
        return _run_frontend()
    if not args.local and shutil.which("docker"):
        code = subprocess.call(["docker", "info"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if code == 0:
            return _run_docker()
    return _run_local_backend()


if __name__ == "__main__":
    raise SystemExit(main())
