# Sync horaire du snapshot vaultwarden de maison + hot-swap.
#
# maison pousse chaque nuit à 23:00 un snapshot crash-consistent
# (sqlite3 .backup) dans /home/vlp/backup_maison/vaultwarden/. Ce timer,
# toutes les heures :
#   1. integrity-check le snapshot (python3, read-only)
#   2. le recopie dans /var/lib/vaultwarden-standby (staging)
#   3. si le hash du db change (nouveau snapshot de maison) :
#        - vaultwarden INACTIF → restore direct dans /var/lib/vaultwarden
#          (le prochain boot/start récupère ainsi les dernières données)
#        - vaultwarden ACTIF  → hot-swap : stop, rsync, chown, start
#          (fenêtre de quelques secondes = mode dégradé, annoncé par le VPS)
#
# ⚠️ Compromis accepté : en mode failover (azul sert vaultwarden), toute
# écriture faite sur azul est écrasée au prochain snapshot de maison.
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

      # 1. Integrity check of the maison snapshot before staging it
      # immutable=1 : le snapshot est un fichier statique copié depuis maison ;
      # sans ça, sqlite tente de créer un -shm à côté (db en mode WAL) et échoue
      # "unable to open database file" car ProtectHome=read-only monte /home en ro.
      python3 - "${src}/db.sqlite3" <<'PY'
      import sqlite3, sys
      c = sqlite3.connect(f"file:{sys.argv[1]}?mode=ro&immutable=1", uri=True)
      r = c.execute("PRAGMA integrity_check").fetchone()[0]
      if r != "ok":
          print(f"vaultwarden-sync: integrity_check FAILED: {r}", file=sys.stderr)
          sys.exit(1)
      PY

      # 2. Stage the snapshot
      mkdir -p "${staging}"
      rsync -a --delete "${src}/" "${staging}/"
      NEW_HASH="$(sha256sum "${staging}/db.sqlite3" | cut -d' ' -f1)"
      OLD_HASH="$(cat "${live}/.applied-sha256" 2>/dev/null || echo "")"
      echo "vaultwarden-sync: staged snapshot, hash $NEW_HASH (applied: ''${OLD_HASH:-none})"

      if [ "$NEW_HASH" = "$OLD_HASH" ]; then
        echo "vaultwarden-sync: snapshot unchanged, nothing to do"
        exit 0
      fi

      # 3. Apply the new snapshot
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
    # local-only (reads /home/vlp/backup_maison, writes /var/lib) : no network needed
    script = "${syncScript}/bin/vaultwarden-sync";
    serviceConfig = {
      Type = "oneshot";
      # StateDirectory is created by systemd BEFORE the mount namespace is
      # set up (required with ProtectSystem=strict + ReadWritePaths), and is
      # automatically added to ReadWritePaths.
      StateDirectory = "vaultwarden-standby";
      # live data dir (exists already, created by the vaultwarden module) ;
      # the maison backup under /home is read-only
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
