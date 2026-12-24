# Radicale (CalDAV/CardDAV) sur azul — replica de maison pour le failover.
#
# maison sert dav.766c70.com → 127.0.0.1:5232 (primaire). Le VPS fallback
# pointe sur azul via Tailscale (100.64.0.13:5232, ouvert sur tailscale0 dans
# system/firewall.nix). Le service tourne en permanence.
#
# Données : importées depuis les backups de maison
# (/home/vlp/backup_maison/radicale/collections) par
# system/radicale-sync.nix (staging horaire + hot-swap si nouveau backup).
#
# Le fichier htpasswd (/etc/radicale/users sur maison) est un secret agenix :
# à re-chiffrer depuis maison :
#   sur maison : agenix -d -i ~/.ssh/id_ed25519 <fichier secret users>
#   sur azul :   (sortie) | agenix -e secrets/radicale-users.age
{ config, inputs, pkgs, ... }:
let
  staging = "/var/lib/radicale-standby";

  restoreStaging = pkgs.writeShellApplication {
    name = "radicale-restore-staging";
    runtimeInputs = [
      pkgs.rsync
      pkgs.coreutils
    ];
    text = ''
      set -euo pipefail
      DST="/var/lib/radicale/collections"
      if [ -d "${staging}/collections" ]; then
        mkdir -p "$DST"
        rsync -a --delete --exclude='.Radicale.lock' "${staging}/collections/" "$DST/"
        chown -R radicale:radicale "$DST"
        find "$DST" -type f ! -name '.Radicale.lock' -printf '%P %s %T@\n' | sort | sha256sum | cut -d' ' -f1 > "${staging}/.applied-sha256"
        echo "radicale: restored staged backup into $DST"
      else
        echo "radicale: no staged backup yet, starting with existing data (if any)"
      fi
    '';
  };
in
{
  services.radicale = {
    enable = true;
    # radicale 3.9.x pris sur nixpkgs-unstable (stable 26.05 = 3.7.4)
    package = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.radicale;
    settings = {
      server = {
        # Bind 0.0.0.0 comme maison pour que le VPS atteigne azul via
        # Tailscale ; le firewall n'ouvre 5232 que sur tailscale0.
        hosts = [
          "0.0.0.0:5232"
          "[::]:5232"
        ];
      };
      auth = {
        type = "htpasswd";
        htpasswd_filename = config.age.secrets.radicale-users.path;
        htpasswd_encryption = "bcrypt";
      };
      storage = {
        filesystem_folder = "/var/lib/radicale/collections";
      };
    };
  };

  # Au boot : restaurer le dernier backup stagé avant de démarrer
  # ("+" = exécuté en root, le service tourne en radicale)
  systemd.services.radicale.serviceConfig.ExecStartPre = [ "+${restoreStaging}/bin/radicale-restore-staging" ];

  age.secrets.radicale-users = {
    file = ../secrets/radicale-users.age;
    owner = "radicale";
    group = "radicale";
    mode = "0400";
  };
}
