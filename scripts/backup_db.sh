#!/usr/bin/env bash
# FR-SEC-02: compressed PostgreSQL backup with retention. Run from cron, e.g. daily at 02:00:
#   0 2 * * * DATABASE_URL=postgresql://... BACKUP_DIR=/var/backups/hishabai /opt/hishabai/scripts/backup_db.sh
# Restore (into an EMPTY database):  pg_restore --no-owner -d "$DATABASE_URL" <file.dump>
set -euo pipefail
: "${DATABASE_URL:?set DATABASE_URL (postgresql://user:pass@host/db)}"
BACKUP_DIR="${BACKUP_DIR:-./backups}"
KEEP_DAYS="${KEEP_DAYS:-14}"
mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"
file="$BACKUP_DIR/hishabai-$(date -u +%Y%m%dT%H%M%SZ).dump"
# psycopg-style URLs (postgresql+psycopg://) are not understood by pg_dump.
pg_dump --format=custom --no-owner --file="$file" "${DATABASE_URL/+psycopg/}"
pg_restore --list "$file" > /dev/null  # fails the job if the archive is unreadable
find "$BACKUP_DIR" -name 'hishabai-*.dump' -mtime +"$KEEP_DAYS" -delete
echo "backup ok: $file"
