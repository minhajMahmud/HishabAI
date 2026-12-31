from starlette.middleware.base import BaseHTTPMiddleware
from starlette.requests import Request
from starlette.responses import JSONResponse, Response

from app.core.errors import error_body


class SecurityHeadersMiddleware(BaseHTTPMiddleware):
    """Adds standard headers; in production rejects plain-HTTP requests (TLS terminates at the proxy)."""

    def __init__(self, app, https_only: bool = False):
        super().__init__(app)
        self.https_only = https_only

    async def dispatch(self, request: Request, call_next) -> Response:
        forwarded = request.headers.get("x-forwarded-proto", request.url.scheme)
        if self.https_only and forwarded != "https" and request.url.path != "/health":
            return JSONResponse(error_body("ERR-SEC-002"), status_code=403)
        response = await call_next(request)
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["X-Frame-Options"] = "DENY"
        # API data (money, people) is never stored by the browser. The web app's own files are kept and
        # revalidated by ETag (304), so a refresh does not download ~12 MB again; a rebuild changes the ETag.
        response.headers["Cache-Control"] = "no-store" if request.url.path.startswith(("/api/", "/docs", "/openapi")) \
            or request.url.path == "/health" else "no-cache"
        if self.https_only:
            response.headers["Strict-Transport-Security"] = "max-age=31536000"
        return response
