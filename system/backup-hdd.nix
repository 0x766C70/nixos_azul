# disque externe sdb1 (LUKS2) monté sur /home/vlp/backup_hdd
{ config, ... }:
{
  # ── secret clé LUKS ──
  age.secrets.backup-hdd-key = {
    file = ../secrets/backup-hdd.age;
    owner = "root";
    group = "root";
    mode = "0400";
  };

  # ── initrd (déverrouillage LUKS au boot) ──
  boot.initrd.secrets."/etc/secrets/backup_hdd.key" = config.age.secrets.backup-hdd-key.path;

  boot.initrd.luks.devices."backup_hdd" = {
    device = "/dev/disk/by-uuid/cc4a7d9a-eb60-4f8e-96ef-9fc28321a807";
    keyFile = "/etc/secrets/backup_hdd.key";
  };

  # ── montage ──
  fileSystems."/home/vlp/backup_hdd" = {
    device = "/dev/mapper/backup_hdd";
    fsType = "ext4";
    options = [ "nofail" ];
  };
}
