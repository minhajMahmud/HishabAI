"""Runtime configuration from environment variables / backend/.env. No secrets have defaults."""
from functools import lru_cache
from pathlib import Path

from dotenv import load_dotenv
from pydantic_settings import BaseSettings, SettingsConfigDict

ENV_FILE = Path(__file__).resolve().parents[2] / ".env"
# ai_services read os.environ (OLLAMA_*, OCR_*), so backend/.env must reach the process environment too.
# override=False: real environment variables (systemd, Docker, tests) still win over the file.
load_dotenv(ENV_FILE, override=False)


APP_VERSION = "0.2.0"


class Settings(BaseSettings):
    # Anchored to backend/ so the server finds .env whatever directory it is started from.
    model_config = SettingsConfigDict(env_file=ENV_FILE, extra="ignore")

    app_env: str = "development"
    database_url: str = "postgresql+psycopg://hishab:change_me@localhost:5432/hishabai"
    jwt_secret: str = ""
    jwt_expire_minutes: int = 60
    refresh_expire_days: int = 30
    # NFR-04.4 / AMB-17: inactivity limit before re-authentication.
    session_idle_minutes: int = 30
    password_reset_minutes: int = 15
    cors_origins: list[str] = []
    # LAN mode (scripts/start-lan.sh): serve the Flutter web build from this server, so phones use one origin.
    web_dir: Path | None = None
    # Day boundaries for reports and dashboards (Bangladesh).
    shop_timezone: str = "Asia/Dhaka"

    upload_dir: Path = Path("uploads")
    max_invoice_bytes: int = 10 * 1024 * 1024
    max_audio_bytes: int = 15 * 1024 * 1024
    max_invoice_pages: int = 10

    # Local AI models (ADR-009). Whisper weights download on first use.
    # Bangla fine-tune of Whisper medium (Apache-2.0, ~775 MB); stock "small" cannot read Bangla speech.
    whisper_model: str = "SayedShaun/bengali-whisper-medium-ct2"
    whisper_device: str = "auto"
    tesseract_cmd: str = "tesseract"
    ollama_base_url: str = "http://localhost:11434"
    ollama_model: str = "qwen2.5:1.5b"
    ollama_enabled: bool = True
    ai_timeout_seconds: int = 180
    # Google Drive backup (docs/deployment/google_drive_backup.md). Empty client id = the feature is off.
    google_client_id: str = ""
    google_client_secret: str = ""
    # Must match an "Authorized redirect URI" of the OAuth client, e.g. https://shop.example.com/api/v1/backup/google/callback
    # (Google accepts http only for localhost).
    google_redirect_uri: str = ""
    # Encrypts stored Google tokens and the server copy of each shop's backup key. Empty = derived from JWT_SECRET
    # (then changing JWT_SECRET means reconnecting Google and re-entering the backup password).
    backup_secret: str = ""
    # The scheduler runs inside the API process; tests and one-off tools turn it off.
    backup_scheduler_enabled: bool = True
    backup_scheduler_interval_seconds: int = 300

    @property
    def is_production(self) -> bool:
        return self.app_env == "production"

    def validate_secrets(self) -> None:
        if len(self.jwt_secret) < 32 or self.jwt_secret == "change_me":
            raise RuntimeError("JWT_SECRET must be set to a random value of at least 32 characters.")


@lru_cache
def get_settings() -> Settings:
    return Settings()
