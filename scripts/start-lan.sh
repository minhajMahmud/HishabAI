#!/usr/bin/env bash
# Run HishabAI on this PC so phones/laptops on the same Wi-Fi can use it in a browser.
# One process: the FastAPI backend serves both /api/v1 and the Flutter web build (same origin, no CORS).
#
#   ./scripts/start-lan.sh            # http://<LAN-IP>:8000
#   ./scripts/start-lan.sh --https    # https://<LAN-IP>:8000 with a self-signed cert (needed for the microphone)
#   ./scripts/start-lan.sh --rebuild  # force a fresh Flutter web build
#   PORT=9000 ./scripts/start-lan.sh  # other port
# Stop: Ctrl+C.  For trusted private networks only; not for the internet.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKEND="$ROOT/backend"
FRONTEND="$ROOT/frontend/flutter_app"
WEB="$FRONTEND/build/web"
PORT="${PORT:-8000}"
HTTPS=0
REBUILD=0
for arg in "$@"; do
  case "$arg" in
    --https) HTTPS=1 ;;
    --rebuild) REBUILD=1 ;;
    -h|--help) sed -n 2,10p "$0"; exit 0 ;;
    *) echo "Unknown option: $arg (try --help)" >&2; exit 2 ;;
  esac
done

fail() { echo "ERROR: $*" >&2; exit 1; }

# 1. Dependencies
PY="$BACKEND/.venv/bin/python"
[ -x "$PY" ] || fail "backend virtualenv missing. Run once: python3 run.py --local (then Ctrl+C)."
[ -f "$BACKEND/.env" ] || fail "backend/.env missing. Run once: python3 run.py --local (then Ctrl+C)."
command -v flutter >/dev/null || [ -f "$WEB/.lan-build" ] || fail "flutter not in PATH and no web build exists."
[ "$HTTPS" = 0 ] || command -v openssl >/dev/null || fail "openssl is required for --https."

# 2. LAN address (the interface that holds the default route)
IP="$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p')"
[ -n "$IP" ] || fail "no LAN IPv4 address found. Is Wi-Fi/Ethernet connected?"
DEV="$(ip -4 route get 1.1.1.1 | sed -n 's/.* dev \([^ ]*\).*/\1/p')"
CIDR="$(ip -o -4 route show dev "$DEV" scope link 2>/dev/null | awk '{print $1; exit}')"

# 3. Port must be free
if ss -ltn "sport = :$PORT" | grep -q LISTEN; then
  fail "port $PORT is already in use:
$(ss -ltnp "sport = :$PORT" 2>/dev/null | tail -n +2)
Stop that program, or run: PORT=9000 $0"
fi

# 4. Flutter web build, calling the API on the same origin (API_BASE_URL=/). Rebuilt only when sources changed.
if [ "$REBUILD" = 1 ] || [ ! -f "$WEB/.lan-build" ] ||
   [ -n "$(find "$FRONTEND/lib" "$FRONTEND/web" "$FRONTEND/pubspec.yaml" -newer "$WEB/.lan-build" -print -quit)" ]; then
  command -v flutter >/dev/null || fail "flutter not in PATH; needed to (re)build the web app."
  echo "Building Flutter web app (takes a minute)..."
  (cd "$FRONTEND" && flutter build web --release --no-web-resources-cdn --dart-define=API_BASE_URL=/)
  touch "$WEB/.lan-build"
fi

# 5. Database migrations (existing method; never drops data)
(cd "$BACKEND" && PYTHONPATH=".:.." "$PY" -m alembic upgrade head)

# 6. Optional HTTPS: self-signed cert for this IP, kept on the host (gitignored), remade when the IP changes
SSL_ARGS=()
SCHEME=http
if [ "$HTTPS" = 1 ]; then
  CERT_DIR="$BACKEND/.lan-cert"
  mkdir -p "$CERT_DIR" && chmod 700 "$CERT_DIR"
  if [ "$(cat "$CERT_DIR/ip" 2>/dev/null)" != "$IP" ]; then
    openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj "/CN=HishabAI LAN" \
      -addext "subjectAltName=IP:$IP,IP:127.0.0.1,DNS:localhost" \
      -keyout "$CERT_DIR/key.pem" -out "$CERT_DIR/cert.pem" 2>/dev/null
    chmod 600 "$CERT_DIR/key.pem"
    echo "$IP" > "$CERT_DIR/ip"
  fi
  SSL_ARGS=(--ssl-keyfile "$CERT_DIR/key.pem" --ssl-certfile "$CERT_DIR/cert.pem")
  SCHEME=https
fi

cat <<EOF

  HishabAI is starting.
  On this PC:            $SCHEME://localhost:$PORT
  On phones (same Wi-Fi): $SCHEME://$IP:$PORT
EOF
[ "$HTTPS" = 1 ] && echo "  Phones will warn about the certificate: tap Advanced > Proceed (self-signed, LAN only)."
if command -v ufw >/dev/null; then
  echo "  If phones cannot connect and ufw is active, allow only your LAN on this port:"
  echo "    sudo ufw allow from ${CIDR:-$IP/24} to any port $PORT proto tcp"
fi
echo "  Stop: Ctrl+C"
echo

# 7. Serve. exec: Ctrl+C goes straight to uvicorn for a clean shutdown.
cd "$BACKEND"
export PYTHONPATH=".:.." WEB_DIR="$WEB"
exec "$PY" -m uvicorn app.main:app --host 0.0.0.0 --port "$PORT" "${SSL_ARGS[@]}"
