#! /usr/bin/env nix-shell
#! nix-shell -i bash -p bash
cryptsetup -v luksOpen /dev/sdb1 partoche
mount -v /dev/mapper/partoche /home/vlp/backup_maison
chown vlp:users -R /home/vlp/backup_maison/nextcloud/
