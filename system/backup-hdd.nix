# Disque dur externe sdb1 (LUKS2) monté sur /home/vlp/backup_hdd.
#
# sdb1 = partition LUKS2, UUID cc4a7d9a-eb60-4f8e-96ef-9fc28321a807.
# La passphrase est stockée dans le secret agenix backup-hdd.age ; agenix la
# déchiffre DANS l'initrd (boot.initrd.secrets) et la passe comme keyFile au
# déverrouillage LUKS → plus de prompt au boot.
# "nofail" sur le montage fait que le boot continue si le disque n'est pas
# branché.
{ config, ... }:
{
  age.secrets.backup-hdd-key = {
    file = ../secrets/backup-hdd.age;
    # déchiffré uniquement dans l'initrd, jamais sur le système de fichiers
    # monté en clair ; agenix gère le placement via boot.initrd.secrets
    owner = "root";
    group = "root";
    mode = "0400";
  };

  # Copie le secret déchiffré dans l'initrd (lisible uniquement pendant le
  # déverrouillage, la clé n'existe pas en clair sur le disque racine)
  boot.initrd.secrets."/etc/secrets/backup_hdd.key" = config.age.secrets.backup-hdd-key.path;

  boot.initrd.luks.devices."backup_hdd" = {
    device = "/dev/disk/by-uuid/cc4a7d9a-eb60-4f8e-96ef-9fc28321a807";
    keyFile = "/etc/secrets/backup_hdd.key";
  };

  fileSystems."/home/vlp/backup_hdd" = {
    device = "/dev/mapper/backup_hdd";
    fsType = "ext4";
    options = [ "nofail" ];
  };
}
