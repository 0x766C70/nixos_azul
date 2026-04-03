#! /usr/bin/env nix-shell
#! nix-shell -i bash -p bash
umount -v /home/vlp/backup_maison
cryptsetup -v luksClose partoche
