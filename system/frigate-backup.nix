# Backup des médias Frigate vers le serveur "maison" (100.64.0.14) via
# Tailscale, en rsync over SSH (port 1337, clé dédiée frigate-backup@azul).
#
# - clips/ (événements : mp4 + snapshots) :
#     * déclenchement IMMÉDIAT à chaque nouveau fichier dans clips/ via
#       systemd.paths.frigate-backup-clips (PathChanged) → latence ~1-2 s,
#       crucial si un intrus coupe courant/internet peu après l'événement ;
#     * les snapshots (*.jpg, < 100 Ko) sont poussés EN PRIORITÉ (preuve photo
#       quasi instantanée), puis le mp4 ;
#     * timer toutes les 5 min en filet de sécurité (rattrapage) ;
#     * SANS --delete — rétention côté maison (30j), indépendante des 3j locaux.
# - recordings/ (segments continus) : miroir toutes les 30 min avec
#   --delete et --bwlimit pour ne pas saturer l'upload d'azul (IP dynamique).
#
# Côté maison (nixos_maison) : la clé publique frigate-backup@azul est dans
# openssh.authorizedKeys.keys de vlp, derrière un wrapper qui n'accepte que le
# PUSH rsync vers /mnt/cctv/* (voir README et config-maison-frigate.md).
{ config, pkgs, ... }:
let
  maisonHost = "100.64.0.14"; # IP tailscale de maison
  maisonUser = "vlp";
  remoteRoot = "/mnt/cctv"; # répertoire CCTV sur maison (montage à déclarer côté maison)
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
        ProtectSystem = "strict"; # /var/lib/frigate en lecture seule
        ProtectHome = true;
        CapabilityBoundingSet = "";
        RestrictAddressFamilies = [ "AF_INET" "AF_INET6" ];
      };
    };
in
{
  # Clé SSH privée dédiée (la publique est à installer côté maison).
  age.secrets.frigate-backup-key = {
    file = ../secrets/frigate-backup-key.age;
    owner = "frigate-backup";
    group = "frigate-backup";
    mode = "0400";
  };

  # Le service lit /var/lib/frigate (0750 frigate:frigate, umask 0027 du
  # service frigate) via le groupe frigate, en lecture seule.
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
      # Snapshots (jpg) d'abord : preuve photo transférée en priorité,
      # quasi instantanément dès qu'un événement est créé.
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

  # Déclenchement événementiel : à chaque nouveau fichier dans clips/
  # (nouvel événement frigate), le rsync part immédiatement. Le rsync étant
  # différentiel, seul le nouveau fichier est transféré. PathChanged (et pas
  # PathModified) attend la fermeture du fichier, donc pas de mp4 partiel.
  systemd.paths.frigate-backup-clips = {
    wantedBy = [ "paths.target" ];
    pathConfig = {
      PathChanged = "/var/lib/frigate/clips";
      Unit = "frigate-backup-clips.service";
    };
  };

  # Filet de sécurité : toutes les 5 min quoi qu'il arrive (rattrapage si le
  # déclenchement path a été manqué, ex. service arrêté).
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
      OnCalendar = "*:0/30"; # toutes les 30 min
      RandomizedDelaySec = "5m";
      Persistent = true;
    };
  };
}
