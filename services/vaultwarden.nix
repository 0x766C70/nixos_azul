# Vaultwarden PERMANENT sur azul (étape 3 du failover maison → azul).
#
# Le service démarre au boot et tourne en continu : si maison tombe, le VPS
# bascule pass.766c70.com sur azul (100.64.0.13:8222, ouvert sur tailscale0
# dans system/firewall.nix) sans délai de démarrage.
#
# Les données viennent des snapshots de maison (pas de backupDir local ici,
# azul n'est jamais primaire) :
#   - au boot, ExecStartPre restaure le dernier staging
#     (/var/lib/vaultwarden-standby, voir system/vaultwarden-sync.nix)
#   - à chaque nouveau snapshot de maison, vaultwarden-sync fait un
#     hot-swap : stop → rsync → start (fenêtre de quelques secondes, mode
#     dégradé annoncé par le VPS)
#
# ⚠️ En mode failover, tout ajout/modification fait sur azul sera écrasé
# au prochain snapshot de maison : c'est le compromis accepté (lecture OK,
# écriture perdue au prochain sync).
#
# Test manuel : curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:8222/alive
{ config, inputs, pkgs, ... }:
let
  # Restore the staged snapshot into the live data dir before vaultwarden
  # starts (boot path). Runs as root ("+" prefix) because the service
  # itself runs as the vaultwarden user.
  restoreStaging = pkgs.writeShellApplication {
    name = "vaultwarden-restore-staging";
    runtimeInputs = [
      pkgs.rsync
      pkgs.coreutils
    ];
    text = ''
      set -euo pipefail
    STAGING="/var/lib/vaultwarden-standby"
    DST="/var/lib/vaultwarden"
    if [ -f "$STAGING/db.sqlite3" ]; then
      mkdir -p "$DST"
      rsync -a --delete "$STAGING/" "$DST/"
      chown -R vaultwarden:vaultwarden "$DST"
      sha256sum "$DST/db.sqlite3" | cut -d' ' -f1 > "$DST/.applied-sha256"
      echo "vaultwarden: restored staged snapshot into $DST"
    else
      echo "vaultwarden: no staged snapshot yet, starting with existing data (if any)"
    fi
    '';
  };
in
{
  services.vaultwarden = {
    enable = true;

    # vaultwarden >= 1.37 requis par les clients Bitwarden 2026.x ;
    # 26.05 ne livre que 1.36 → binaire pris sur nixpkgs-unstable (comme maison)
    package = inputs.nixpkgs-unstable.legacyPackages.x86_64-linux.vaultwarden;

    config = {
      domain = "https://pass.766c70.com";
      # Bind 0.0.0.0 pour que le VPS atteigne azul via Tailscale (100.64.0.13:8222) ;
      # le firewall n'ouvre 8222 que sur tailscale0. Health endpoint : /alive
      rocketAddress = "0.0.0.0";
      rocketPort = 8222;
      signupsAllowed = false;
    };

    # ADMIN_TOKEN (format argon2 PHC) dans le secret agenix, re-chiffré pour
    # azul depuis celui de maison :
    #   sur maison :  agenix -d -i ~/.ssh/id_ed25519 secrets/vaultwarden.age
    #   sur azul :    (sortie ci-dessus) | agenix -e secrets/vaultwarden.age
    environmentFile = config.age.secrets.vaultwarden.path;
  };

  # Démarrage au boot, avec restauration du dernier snapshot stagé avant
  # le start ("+" = exécuté en root, le service tourne en vaultwarden)
  systemd.services.vaultwarden.serviceConfig.ExecStartPre = [ "+${restoreStaging}/bin/vaultwarden-restore-staging" ];

  age.secrets.vaultwarden = {
    file = ../secrets/vaultwarden.age;
    owner = "vaultwarden";
    group = "vaultwarden";
    mode = "0400";
  };
}
