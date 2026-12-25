# sync horaire du backup radicale de maison (staging + hot-swap si hash changé)
{ pkgs, ... }:
let
  src = "/home/vlp/backup_maison/radicale";
  staging = "/var/lib/radicale-standby";
  live = "/var/lib/radicale/collections";

  hashTree = ''find "$1" -type f ! -name '.Radicale.lock' -printf '%P %s %T@\n' | sort | sha256sum | cut -d' ' -f1'';

  syncScript = pkgs.writeShellApplication {
    name = "radicale-sync";
    runtimeInputs = [
      pkgs.rsync
      pkgs.coreutils
      pkgs.findutils
      pkgs.systemd
    ];
    text = ''
      set -euo pipefail

      if [ ! -d "${src}/collections" ]; then
        echo "radicale-sync: no backup at ${src}/collections yet, skipping" >&2
        exit 0
      fi

      mkdir -p "${staging}"
      rsync -a --delete --exclude='.Radicale.lock' "${src}/" "${staging}/"
      NEW_HASH="$(find "${staging}/collections" -type f ! -name '.Radicale.lock' -printf '%P %s %T@\n' | sort | sha256sum | cut -d' ' -f1)"
      OLD_HASH="$(cat "${staging}/.applied-sha256" 2>/dev/null || echo "")"
      echo "radicale-sync: staged backup, hash $NEW_HASH (applied: ''${OLD_HASH:-none})"

      if [ "$NEW_HASH" = "$OLD_HASH" ]; then
        echo "radicale-sync: backup unchanged, nothing to do"
        exit 0
      fi

      if systemctl is-active --quiet radicale; then
        echo "radicale-sync: radicale active, hot-swapping data (stop → rsync → start)"
        systemctl stop radicale
        mkdir -p "${live}"
        rsync -a --delete --exclude='.Radicale.lock' "${staging}/collections/" "${live}/"
        chown -R radicale:radicale "${live}"
        echo "$NEW_HASH" > "${staging}/.applied-sha256"
        systemctl start radicale
        echo "radicale-sync: hot-swap done"
      else
        echo "radicale-sync: radicale inactive, restoring into live dir directly"
        mkdir -p "${live}"
        rsync -a --delete --exclude='.Radicale.lock' "${staging}/collections/" "${live}/"
        chown -R radicale:radicale "${live}"
        echo "$NEW_HASH" > "${staging}/.applied-sha256"
        echo "radicale-sync: live dir updated, will be used at next start"
      fi
    '';
  };
in
{
  # ── /var/lib/radicale/collections (créé à l'activation) ──
  systemd.tmpfiles.rules = [
    "d /var/lib/radicale/collections 0750 radicale radicale -"
  ];

  systemd.services.radicale-sync = {
    description = "Stage + hot-swap the latest radicale backup from maison";
    script = "${syncScript}/bin/radicale-sync";
    serviceConfig = {
      Type = "oneshot";
      StateDirectory = "radicale-standby";
      ReadWritePaths = [ live ];
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = "read-only";
    };
  };

  systemd.timers.radicale-sync = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "7min";
      OnUnitActiveSec = "1h";
      Persistent = true;
    };
  };
}
