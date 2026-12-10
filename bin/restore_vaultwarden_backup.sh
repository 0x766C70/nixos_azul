#!/usr/bin/env bash
# Restore the vaultwarden snapshot pushed by maison into /var/lib/vaultwarden.
#
# Usage:
#   sudo bin/restore_vaultwarden_backup.sh              # restore latest snapshot
#   sudo bin/restore_vaultwarden_backup.sh --dry-run    # verify only, no changes
#
# Source : /home/vlp/backup_maison/vaultwarden/ (plain directory on azul's
# disk since the USB LUKS backup was dropped - too fragile across reboots;
# maison pushes a crash-consistent sqlite3 .backup snapshot there every
# night at 23:00). No mounting step needed.
#
# This is the "azul takes over" step: run it, then start the standby service:
#   sudo systemctl start vaultwarden
# Health check afterwards: curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:8222/alive
set -euo pipefail

SRC="/home/vlp/backup_maison/vaultwarden"
STAGING="/var/lib/vaultwarden-standby"
DST="/var/lib/vaultwarden"
DRY_RUN=0
[ "${1:-}" = "--dry-run" ] && DRY_RUN=1

# Prefer the hourly-staged copy (already integrity-checked by
# vaultwarden-sync.timer); fall back to the raw maison backup.
if [ -f "$STAGING/db.sqlite3" ]; then
  SRC="$STAGING"
  echo "Using staged snapshot $STAGING"
else
  echo "No staged snapshot, using $SRC directly"
fi

[ -f "$SRC/db.sqlite3" ] || { echo "ERROR: no db.sqlite3 in $SRC (maison has not pushed a snapshot yet, or the backup dir moved)" >&2; exit 1; }

# Integrity check of the snapshot before touching anything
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
