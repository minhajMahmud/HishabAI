"""HishabAI FastAPI entry point. Routers live in app/api/ and are included here."""
import logging
import sys
from pathlib import Path

# ai_services/ sits at the repo root; without this the server needs PYTHONPATH=.:.. to start.
sys.path.append(str(Path(__file__).resolve().parents[2]))

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api import admin, ai, auth, customer_portal, customers, products, reports, shops, stock_counts, transactions
from app.config.settings import get_settings
from app.core.errors import install_error_handlers
from app.middleware.security import SecurityHeadersMiddleware

logging.basicConfig(level=logging.INFO)


def create_app() -> FastAPI:
    settings = get_settings()
    settings.validate_secrets()
    app = FastAPI(title="HishabAI API", version="0.2.0",
                  docs_url=None if settings.is_production else "/docs", redoc_url=None)
    install_error_handlers(app)
    app.add_middleware(SecurityHeadersMiddleware, https_only=settings.is_production)
    if settings.cors_origins:
        app.add_middleware(CORSMiddleware, allow_origins=settings.cors_origins, allow_methods=["*"],
                           allow_headers=["Authorization", "Content-Type"])
    for router in (auth.router, shops.router, customers.customers, customers.suppliers, products.router,
                   stock_counts.router,
                   transactions.router, transactions.payments_router, reports.router, ai.router,
                   customer_portal.router, admin.router):
        app.include_router(router, prefix="/api/v1")

    @app.get("/health")
    def health() -> dict:
        return {"status": "ok"}

    return app


app = create_app()
