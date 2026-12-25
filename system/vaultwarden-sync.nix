# sync horaire du snapshot vaultwarden de maison (staging + hot-swap si hash changé)
{ pkgs, ... }:
let
  src = "/home/vlp/backup_maison/vaultwarden";
  staging = "/var/lib/vaultwarden-standby";
  live = "/var/lib/vaultwarden";

  syncScript = pkgs.writeShellApplication {
    name = "vaultwarden-sync";
    runtimeInputs = [
      pkgs.python3
      pkgs.rsync
      pkgs.coreutils
      pkgs.systemd
    ];
    text = ''
      set -euo pipefail

      if [ ! -f "${src}/db.sqlite3" ]; then
        echo "vaultwarden-sync: no snapshot at ${src} yet, skipping" >&2
        exit 0
      fi

      python3 - "${src}/db.sqlite3" <<'PY'
      import sqlite3, sys
      c = sqlite3.connect(f"file:{sys.argv[1]}?mode=ro&immutable=1", uri=True)
      r = c.execute("PRAGMA integrity_check").fetchone()[0]
      if r != "ok":
          print(f"vaultwarden-sync: integrity_check FAILED: {r}", file=sys.stderr)
          sys.exit(1)
      PY

      mkdir -p "${staging}"
      rsync -a --delete "${src}/" "${staging}/"
      NEW_HASH="$(sha256sum "${staging}/db.sqlite3" | cut -d' ' -f1)"
      OLD_HASH="$(cat "${live}/.applied-sha256" 2>/dev/null || echo "")"
      echo "vaultwarden-sync: staged snapshot, hash $NEW_HASH (applied: ''${OLD_HASH:-none})"

      if [ "$NEW_HASH" = "$OLD_HASH" ]; then
        echo "vaultwarden-sync: snapshot unchanged, nothing to do"
        exit 0
      fi

      if systemctl is-active --quiet vaultwarden; then
        echo "vaultwarden-sync: vaultwarden active, hot-swapping data (stop → rsync → start)"
        systemctl stop vaultwarden
        rsync -a --delete "${staging}/" "${live}/"
        chown -R vaultwarden:vaultwarden "${live}"
        echo "$NEW_HASH" > "${live}/.applied-sha256"
        systemctl start vaultwarden
        echo "vaultwarden-sync: hot-swap done"
      else
        echo "vaultwarden-sync: vaultwarden inactive, restoring into live dir directly"
        mkdir -p "${live}"
        rsync -a --delete "${staging}/" "${live}/"
        chown -R vaultwarden:vaultwarden "${live}"
        echo "$NEW_HASH" > "${live}/.applied-sha256"
        echo "vaultwarden-sync: live dir updated, will be used at next start"
      fi
    '';
  };
in
{
  systemd.services.vaultwarden-sync = {
    description = "Stage + hot-swap the latest vaultwarden snapshot from maison";
    script = "${syncScript}/bin/vaultwarden-sync";
    serviceConfig = {
      Type = "oneshot";
      StateDirectory = "vaultwarden-standby";
      ReadWritePaths = [ live ];
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = "read-only";
    };
  };

  systemd.timers.vaultwarden-sync = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "5min";
      OnUnitActiveSec = "1h";
      Persistent = true;
    };
  };
}
