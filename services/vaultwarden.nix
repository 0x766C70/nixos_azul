# vaultwarden — standby permanent (failover maison → azul, port 8222 tailscale0)
{ config, inputs, pkgs, ... }:
let
  # ── restore du staging au boot ──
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

    package = inputs.nixpkgs-unstable.legacyPackages.x86_64-linux.vaultwarden;

    config = {
      domain = "https://pass.766c70.com";
      rocketAddress = "0.0.0.0";
      rocketPort = 8222;
      signupsAllowed = false;
    };

    environmentFile = config.age.secrets.vaultwarden.path;
  };

  systemd.services.vaultwarden.serviceConfig.ExecStartPre = [ "+${restoreStaging}/bin/vaultwarden-restore-staging" ];

  # ── secret ADMIN_TOKEN ──
  age.secrets.vaultwarden = {
    file = ../secrets/vaultwarden.age;
    owner = "vaultwarden";
    group = "vaultwarden";
    mode = "0400";
  };
}
