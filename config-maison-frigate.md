# Déploiement côté MAISON : réception des backups Frigate d'azul + MQTT

Ce fichier est destiné au LLM qui gère le repo `nixos_maison`
(github.com/0x766C70/nixos_maison). Il contient **tout** ce qu'il faut pour
déployer la partie « maison » du backup off-site de Frigate, plus l'ouverture
MQTT. L'autre partie (émission) est déployée sur azul via
`system/frigate-backup.nix` dans `nixos_azul`.

## Contexte

- **azul** (100.64.0.13, IP publique dynamique) fait tourner Frigate. Ses médias
  sont en local (`/var/lib/frigate/{clips,recordings}`, rétention 3 jours).
- azul pousse par rsync over SSH (port **1337**, via Tailscale) :
  - `/var/lib/frigate/clips/` → `vlp@100.64.0.14:/mnt/cctv/clips/` (immédiat sur
    nouvel événement via systemd.path + toutes les 5 min en filet)
  - `/var/lib/frigate/recordings/` → `vlp@100.64.0.14:/mnt/cctv/recordings/` toutes les 30 min
- **maison** (100.64.0.14) reçoit ces fichiers dans **`/mnt/cctv/`** et expose
  son broker mosquitto sur Tailscale pour frigate-azul.

Prérequis déjà en place sur maison (ne pas les modifier) :
- SSH sur le port **1337**, `PasswordAuthentication = false`, `AllowUsers = [ "vlp" ]`,
  clé uniquement, fail2ban actif — le port est déjà ouvert (public), **aucun
  changement de firewall n'est nécessaire pour rsync**.
- Tailscale actif (maison = 100.64.0.14).
- Broker mosquitto avec user `frigate` (ACL `readwrite frigate/#`) dans
  `services/mqtt.nix`.

## Étape 1 — Déclarer le montage `/mnt/cctv`

`/mnt/cctv` n'existe pas encore. C'est un point de montage dédié au CCTV :
choisir **une** des deux options, dans un nouveau fichier `system/cctv-mount.nix`
(ou directement dans le fichier de l'étape 2) :

Option A — NFS depuis le NAS (même pattern que `system/nfs-mounts.nix`) :

```nix
{
  fileSystems."/mnt/cctv" = {
    device = "192.168.1.10:/data/cctv"; # adapter l'export réel du NAS
    fsType = "nfs";
    options = [ "nfsvers=3" "x-systemd.mount-timeout=15" "nofail" ];
  };
}
```

Option B — disque local (LUKS ou non), même pattern que `system/luks-sdb1.nix` :

```nix
{
  fileSystems."/mnt/cctv" = {
    device = "/dev/disk/by-uuid/<UUID-du-disque>";
    fsType = "ext4";
    options = [ "nofail" ];
  };
}
```

## Étape 2 — Créer `system/frigate-backup-receive.nix`

Créer ce fichier **à la racine de `system/`** dans `nixos_maison` :

```nix
# Réception des backups Frigate d'azul (clips = événements, recordings = segments)
# via Tailscale : rsync over SSH port 1337, clé dédiée frigate-backup@azul.
# La clé est restreinte (command=) au PUSH rsync vers /mnt/cctv/* uniquement :
#   - "rsync --server ... /mnt/cctv/..."  (push, azul -> maison) : accepté
#     (rsync 3.x envoie le push SANS --sender : "rsync --server -logD... . /dest/")
#   - "rsync --server --sender ..."       (pull = exfiltration)  : refusé
#   - toute autre commande                                     : refusé
# Rétention côté maison, indépendante de la rétention locale frigate (3j) :
# clips (événements) 30j, recordings (segments continus) 7j.
{ pkgs, ... }:
let
  root = "/mnt/cctv";
  pubKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB4HpPu/Geae/PmiHnyA7xzc0K3dBNDjGt/OpM68WMxS frigate-backup@azul";
  wrapper = pkgs.writeShellScriptBin "frigate-backup-wrapper" ''
    case "$SSH_ORIGINAL_COMMAND" in
      "rsync --server --sender "*)
        echo "frigate-backup-wrapper: pull (--sender) not allowed" >&2; exit 1 ;;
      "rsync --server "*)
        dest="''${SSH_ORIGINAL_COMMAND##* }"
        case "$dest" in
          ${root}/*) exec $SSH_ORIGINAL_COMMAND ;;
          *) echo "frigate-backup-wrapper: refused destination '$dest'" >&2; exit 1 ;;
        esac
        ;;
      *) echo "frigate-backup-wrapper: only rsync push to ${root} is allowed" >&2; exit 1 ;;
    esac
  '';
in
{
  environment.systemPackages = [ wrapper ];

  users.users.vlp.openssh.authorizedKeys.keys = [
    "command=\"${wrapper}/bin/frigate-backup-wrapper\",no-pty,no-agent-forwarding,no-X11-forwarding,no-port-forwarding ${pubKey}"
  ];

  # Mountpoint + sous-dossiers (même pattern que system/nfs-mounts.nix).
  systemd.tmpfiles.rules = [
    "d ${root} 0750 vlp vlp - -"
    "d ${root}/clips 0750 vlp vlp - -"
    "d ${root}/recordings 0750 vlp vlp - -"
  ];

  systemd.services.frigate-backup-cleanup = {
    description = "Retention cleanup of frigate backups received from azul";
    path = [ pkgs.findutils ];
    script = ''
      find ${root}/clips -type f -mtime +30 -delete
      find ${root}/recordings -type f -mtime +7 -delete
    '';
    serviceConfig = {
      Type = "oneshot";
      # Ne rien supprimer si le montage CCTV est absent
      ConditionPathIsMountPoint = root;
    };
  };
  systemd.timers.frigate-backup-cleanup = {
    wantedBy = [ "timers.target" ];
    timerConfig = { OnCalendar = "daily"; Persistent = true; };
  };
}
```

## Étape 3 — Ouvrir le port MQTT 1883 sur Tailscale (pour frigate-azul)

Dans `system/firewall.nix`, ajouter `1883` à `tailscaleTCPPorts` :

```nix
  tailscaleTCPPorts = [
    ...
    1883 # mosquitto — pour frigate sur azul (user frigate, ACL frigate/#)
    22000 # syncthing - sync directe Tailscale
  ];
```

Le broker reste fermé sur LAN/WAN (`allow_anonymous = false`, user `frigate`
limité à `frigate/#`).

## Étape 4 — Importer le module

Dans `configuration.nix` de `nixos_maison`, ajouter dans la liste `imports` :

```nix
      ./system/frigate-backup-receive.nix
```

(et `./system/cctv-mount.nix` si l'étape 1 a été faite dans un fichier séparé).

## Étape 5 — Déployer

```bash
cd /home/vlp/nixos_maison   # ou le chemin local du repo
sudo nixos-rebuild switch --flake .   # adapter si la commande habituelle diffère
```

## Étape 6 — Vérifications

1. La clé rsync est bien enregistrée :
   ```bash
   sudo grep frigate-backup /home/vlp/.ssh/authorized_keys
   ```
2. Le wrapper est installé : `readlink -f /usr/local/bin/frigate-backup-wrapper`
3. Les dossiers existent : `ls -ld /mnt/cctv /mnt/cctv/clips /mnt/cctv/recordings`
4. Le timer de cleanup est actif : `systemctl list-timers frigate-backup-cleanup.timer`
5. Le port 1883 répond sur Tailscale (depuis azul) :
   ```bash
   timeout 3 bash -c 'echo > /dev/tcp/100.64.0.14/1883' && echo "1883 ouvert"
   ```
6. **Test de bout en bout** — depuis **azul** :
   ```bash
   sudo systemctl start frigate-backup-clips.service
   journalctl -u frigate-backup-clips.service -n 20
   ```
   puis depuis maison : `ls -la /mnt/cctv/clips/`
7. **Test MQTT** — depuis maison, s'abonner au topic frigate (le mdp est dans
   `/run/agenix/mqtt_frigate` sur maison) :
   ```bash
   mosquitto_sub -h 127.0.0.1 -p 1883 -u frigate -P "$(sudo cat /run/agenix/mqtt_frigate)" -t 'frigate/#' -v
   ```
   et depuis azul, après redémarrage de frigate, des messages
   `frigate/tapo_azul/...` doivent apparaître (stats toutes les 60 s, events
   à chaque détection).

## Points d'attention

- **Ne jamais** retirer les autres clés de `users.users.vlp.openssh.authorizedKeys.keys`
  (fusion de listes nix) : ajouter uniquement la ligne `command=... frigate-backup@azul`.
- Si `/mnt/cctv` est en NFS avec root-squash, l'écriture par `vlp` dépend des
  droits de l'export NAS — tester l'étape 6 et ajuster l'export si `Permission denied`.
- Le wrapper n'accepte que le **push** `rsync --server … /mnt/cctv/*`. Tests
  manuels depuis maison :
  `SSH_ORIGINAL_COMMAND="rsync --server -logDtpre.iLsfxCIvu --partial . /etc/" <wrapper>` → refuse (exit 1) ;
  `SSH_ORIGINAL_COMMAND="rsync --server --sender -logDtpre.iLsfxC . /mnt/cctv/clips/" <wrapper>` → refuse (pull interdit, exit 1).
- Rétention : clips 30j / recordings 7j côté maison, vs 3j en local sur azul.
  C'est volontaire : les événements survivent à la perte totale d'azul.

## Rollback

Retirer `./system/frigate-backup-receive.nix` des imports (et
`./system/cctv-mount.nix` si créé), retirer `1883` de `tailscaleTCPPorts`,
re-déployer. Les fichiers déjà reçus dans `/mnt/cctv` ne sont pas supprimés
automatiquement.
