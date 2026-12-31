"""HishabAI FastAPI entry point. Routers live in app/api/ and are included here."""
import logging
import sys
from pathlib import Path

# ai_services/ sits at the repo root; without this the server needs PYTHONPATH=.:.. to start.
sys.path.append(str(Path(__file__).resolve().parents[2]))

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.staticfiles import StaticFiles
from fastapi.responses import RedirectResponse

from app.api import (admin, ai, auth, backup, customer_portal, customers, direct_payments, merchant_portal, products, reports, shops,
                     transactions)
from app.config.settings import APP_VERSION, get_settings
from app.core.errors import install_error_handlers
from app.middleware.security import SecurityHeadersMiddleware

logging.basicConfig(level=logging.INFO)


def create_app() -> FastAPI:
    settings = get_settings()
    settings.validate_secrets()
    app = FastAPI(title="HishabAI API", version=APP_VERSION,
                  docs_url=None if settings.is_production or settings.web_dir else "/docs", redoc_url=None)
    install_error_handlers(app)
    app.add_middleware(SecurityHeadersMiddleware, https_only=settings.is_production)
    if settings.cors_origins:
        app.add_middleware(CORSMiddleware, allow_origins=settings.cors_origins, allow_methods=["*"],
                           allow_headers=["Authorization", "Content-Type"])
    for router in (auth.router, shops.router, customers.customers, customers.suppliers, products.router,
                   transactions.router, transactions.payments_router, reports.router, ai.router,
                   customer_portal.router, merchant_portal.router, admin.router, backup.router,
                   direct_payments.router):
        app.include_router(router, prefix="/api/v1")

    if settings.backup_scheduler_enabled and settings.app_env != "test":
        @app.on_event("startup")
        def _backups() -> None:
            # Automatic backups run here, in the server: they do not need the app to be open.
            from app.database.session import get_session_factory
            from app.services.backup import start_scheduler
            start_scheduler(get_session_factory())

    if settings.app_env != "test":
        @app.on_event("startup")
        def _warm_whisper() -> None:
            # Loading the speech model takes seconds; do it once in the background, not on the first entry.
            import threading
            from ai_services.transcription.whisper import warm
            threading.Thread(target=warm, args=(settings.whisper_model, settings.whisper_device), daemon=True).start()

    @app.get("/health")
    def health() -> dict:
        return {"status": "ok"}

    if settings.web_dir:
        # Same origin as the API: no CORS and no LAN IP baked into the build. Mounted last so /api wins.
        # Compressed: main.dart.js and canvaskit.wasm shrink to about a third. Only the web files, not the API.
        app.mount("/", GZipMiddleware(StaticFiles(directory=settings.web_dir, html=True), minimum_size=1024),
                  name="web")
    elif not settings.is_production:
        # Opening the bare URL in a browser should land on the API docs, not a 404.
        @app.get("/", include_in_schema=False)
        def root() -> RedirectResponse:
            return RedirectResponse("/docs")

    return app


app = create_app()
