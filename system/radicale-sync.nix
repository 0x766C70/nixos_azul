# Sync horaire du backup radicale de maison + hot-swap sur azul.
#
# maison pousse son backup radicale (collections/) dans
# /home/vlp/backup_maison/radicale/. Ce timer, toutes les heures :
#   1. stage le backup dans /var/lib/radicale-standby (hors .Radicale.lock)
#   2. calcule un hash du contenu (fichiers + tailles + mtimes)
#   3. si le hash change (nouveau backup de maison) :
#        - radicale INACTIF → restore direct dans /var/lib/radicale/collections
#        - radicale ACTIF  → hot-swap : stop → rsync → start
#          (quelques secondes de downtime = mode dégradé, annoncé par le VPS)
#
# ⚠️ Comme pour vaultwarden : en mode failover, les modifications faites
# sur azul (CalDAV/CardDAV) sont écrasées au prochain backup de maison.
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

      # 1. Stage the backup
      mkdir -p "${staging}"
      rsync -a --delete --exclude='.Radicale.lock' "${src}/" "${staging}/"
      NEW_HASH="$(find "${staging}/collections" -type f ! -name '.Radicale.lock' -printf '%P %s %T@\n' | sort | sha256sum | cut -d' ' -f1)"
      OLD_HASH="$(cat "${staging}/.applied-sha256" 2>/dev/null || echo "")"
      echo "radicale-sync: staged backup, hash $NEW_HASH (applied: ''${OLD_HASH:-none})"

      if [ "$NEW_HASH" = "$OLD_HASH" ]; then
        echo "radicale-sync: backup unchanged, nothing to do"
        exit 0
      fi

      # 2. Apply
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
  # /var/lib/radicale/collections must exist BEFORE any service tries to
  # mount-namespace it (ProtectSystem=strict + ReadWritePaths fails with
  # 226/NAMESPACE otherwise). Created at activation time.
  systemd.tmpfiles.rules = [
    "d /var/lib/radicale/collections 0750 radicale radicale -"
  ];

  systemd.services.radicale-sync = {
    description = "Stage + hot-swap the latest radicale backup from maison";
    # local-only (reads /home/vlp/backup_maison, writes /var/lib) : no network needed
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
