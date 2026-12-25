# backup quotidien backup_maison → disque LUKS /home/vlp/backup_hdd (06:00)
{ pkgs, ... }:
let
  src = "/home/vlp/backup_maison";
  dst = "/home/vlp/backup_hdd/backup_maison";

  syncScript = pkgs.writeShellApplication {
    name = "backup-hdd-sync";
    runtimeInputs = [
      pkgs.rsync
      pkgs.coreutils
      pkgs.util-linux # findmnt
    ];
    text = ''
      set -euo pipefail

      MP="/home/vlp/backup_hdd"

      if ! findmnt -rn -S /dev/mapper/backup_hdd -T "$MP" >/dev/null 2>&1; then
        echo "backup-hdd-sync: $MP not mounted from /dev/mapper/backup_hdd, skipping (disk absent?)" >&2
        exit 0
      fi

      echo "backup-hdd-sync: backup_hdd mounted, syncing ${src}/ -> ${dst}/"
      rsync -a --delete "${src}/" "${dst}/"
      echo "backup-hdd-sync: done ($(du -sh "${dst}" | cut -f1) on disk)"
    '';
  };
in
{
  systemd.services.backup-hdd-sync = {
    description = "Daily copy of backup_maison onto the backup_hdd LUKS disk (skipped if not mounted)";
    script = "${syncScript}/bin/backup-hdd-sync";
    serviceConfig = {
      Type = "oneshot";
      ProtectSystem = "strict";
      ProtectHome = "read-only";
      ReadWritePaths = [ "/home/vlp/backup_hdd" ];
      NoNewPrivileges = true;
      PrivateTmp = true;
    };
  };

  systemd.timers.backup-hdd-sync = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "*-*-* 06:00:00";
      RandomizedDelaySec = "15m";
      Persistent = true;
    };
  };
}
