# radicale — replica failover de maison (CalDAV/CardDAV, port 5232 tailscale0)
{ config, inputs, pkgs, ... }:
let
  staging = "/var/lib/radicale-standby";

  # ── restore du staging au boot ──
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
    package = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.radicale;
    settings = {
      server = {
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

  systemd.services.radicale.serviceConfig.ExecStartPre = [ "+${restoreStaging}/bin/radicale-restore-staging" ];

  # ── secret htpasswd ──
  age.secrets.radicale-users = {
    file = ../secrets/radicale-users.age;
    owner = "radicale";
    group = "radicale";
    mode = "0400";
  };
}
