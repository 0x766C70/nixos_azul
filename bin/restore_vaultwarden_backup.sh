#!/usr/bin/env bash
# restore manuel du snapshot vaultwarden de maison → /var/lib/vaultwarden (--dry-run possible)
set -euo pipefail

SRC="/home/vlp/backup_maison/vaultwarden"
STAGING="/var/lib/vaultwarden-standby"
DST="/var/lib/vaultwarden"
DRY_RUN=0
[ "${1:-}" = "--dry-run" ] && DRY_RUN=1

if [ -f "$STAGING/db.sqlite3" ]; then
  SRC="$STAGING"
  echo "Using staged snapshot $STAGING"
else
  echo "No staged snapshot, using $SRC directly"
fi

[ -f "$SRC/db.sqlite3" ] || { echo "ERROR: no db.sqlite3 in $SRC (maison has not pushed a snapshot yet, or the backup dir moved)" >&2; exit 1; }

if command -v sqlite3 >/dev/null 2>&1; then
  sqlite3 "file:$SRC/db.sqlite3?mode=ro" "PRAGMA integrity_check;" | grep -q "ok" \
    || { echo "ERROR: snapshot db.sqlite3 failed integrity_check" >&2; exit 1; }
  echo "integrity_check: ok"
else
  echo "WARNING: sqlite3 not available, skipping integrity_check" >&2
fi

echo "Snapshot: $SRC ($(stat -c '%y' "$SRC/db.sqlite3" | cut -d. -f1))"
[ "$DRY_RUN" = 1 ] && { echo "dry-run: no changes made"; exit 0; }

systemctl stop vaultwarden 2>/dev/null || true
mkdir -p "$DST"
rsync -a --delete "$SRC/" "$DST/"
chown -R vaultwarden:vaultwarden "$DST"
echo "Restored into $DST — start with: sudo systemctl start vaultwarden"
