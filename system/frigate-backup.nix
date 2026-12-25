# backup des médias frigate → maison (rsync over SSH, tailscale)
{ config, pkgs, ... }:
let
  maisonHost = "100.64.0.14"; # maison
  maisonUser = "vlp";
  remoteRoot = "/mnt/cctv";
  sshPort = 1337;

  sshOpts = "-p ${toString sshPort} -o BatchMode=yes -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/var/lib/frigate-backup/known_hosts";

  mkSyncService = { name, src, dstArgs, preScript ? "" }:
    {
      description = "Push frigate ${name} to maison over tailscale";
      after = [ "network-online.target" "frigate.service" ];
      wants = [ "network-online.target" ];
      path = [ pkgs.rsync pkgs.openssh ];
      script = ''
        set -euo pipefail
        sshCmd="${pkgs.openssh}/bin/ssh -i ${config.age.secrets.frigate-backup-key.path} ${sshOpts}"
        dest="${maisonUser}@${maisonHost}:${remoteRoot}/${name}/"
        ${preScript}
        ${pkgs.rsync}/bin/rsync -a ${dstArgs} \
          -e "$sshCmd" \
          "${src}/" \
          "$dest"
        echo "frigate-backup-${name}: synced to $dest"
      '';
      serviceConfig = {
        Type = "oneshot";
        User = "frigate-backup";
        Group = "frigate-backup";
        StateDirectory = "frigate-backup";
        StateDirectoryMode = "0700";
        UMask = "0077";
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        CapabilityBoundingSet = "";
        RestrictAddressFamilies = [ "AF_INET" "AF_INET6" ];
      };
    };
in
{
  # ── secret clé SSH ──
  age.secrets.frigate-backup-key = {
    file = ../secrets/frigate-backup-key.age;
    owner = "frigate-backup";
    group = "frigate-backup";
    mode = "0400";
  };

  # ── user frigate-backup ──
  users.users.frigate-backup = {
    isSystemUser = true;
    group = "frigate-backup";
    extraGroups = [ "frigate" ];
    home = "/var/lib/frigate-backup";
  };
  users.groups.frigate-backup = { };

  systemd.services.frigate-backup-clips =
    mkSyncService {
      name = "clips";
      src = "/var/lib/frigate/clips";
      dstArgs = "--partial";
      preScript = ''
        ${pkgs.rsync}/bin/rsync -a \
          --include='*/' --include='*.jpg' --exclude='*' \
          -e "$sshCmd" \
          "/var/lib/frigate/clips/" \
          "$dest"
      '';
    };

  systemd.services.frigate-backup-recordings =
    mkSyncService { name = "recordings"; src = "/var/lib/frigate/recordings"; dstArgs = "--delete --partial --bwlimit=4000"; };

  # ── déclenchement sur nouveau fichier dans clips/ ──
  systemd.paths.frigate-backup-clips = {
    wantedBy = [ "paths.target" ];
    pathConfig = {
      PathChanged = "/var/lib/frigate/clips";
      Unit = "frigate-backup-clips.service";
    };
  };

  # ── timers (rattrapage 5 min / recordings 30 min) ──
  systemd.timers.frigate-backup-clips = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "*:0/5";
      RandomizedDelaySec = "2m";
      Persistent = true;
    };
  };

  systemd.timers.frigate-backup-recordings = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "*:0/30";
      RandomizedDelaySec = "5m";
      Persistent = true;
    };
  };
}
