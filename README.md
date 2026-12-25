# nixos_azul

Configuration NixOS de **azul** — serveur domestique NixOS 26.05 (flakes), 2ᵉ rôle : standby de `maison` (failover vaultwarden/radicale) + NVR Frigate.

## Vue d'ensemble

| Propriété | Valeur |
|---|---|
| Hostname | `azul` |
| IP LAN | `192.168.2.17/24` (enp1s0, gateway `192.168.2.1`) |
| IP Tailscale | `100.64.0.13` |
| Architecture | `x86_64-linux` |
| Canal nixpkgs | `nixos-26.05` (+ `nixos-unstable` pour certains packages) |
| Fuseau horaire | `Europe/Paris` |
| SSH | port `1337`, clé uniquement, `PermitRootLogin no` |
| User | `vlp` |
| URLs publiques | `https://azul.766c70.com` (HA, via proxy VPS) |

## Arborescence

```
.
├── flake.nix / flake.lock      # inputs + nixosConfigurations.azul
├── configuration.nix           # configuration système principale
├── hardware-configuration.nix  # généré automatiquement (ne pas éditer)
├── home.nix                    # Home Manager (user vlp, alias fr, profil agent pentest-pr)
├── services/
│   ├── ha.nix                  # Home Assistant (nixpkgs-unstable)
│   ├── frigate.nix             # Frigate NVR (nixpkgs-unstable, VA-API iGPU, OpenVINO, MQTT)
│   ├── msmtp.nix               # envoi de mail (Infomaniak 587 STARTTLS)
│   ├── radicale.nix            # Radicale standby (failover maison)
│   └── vaultwarden.nix         # Vaultwarden standby (failover maison)
├── system/
│   ├── firewall.nix            # nftables (public/LAN/tailscale/incus + DNAT 8132)
│   ├── fail2ban.nix            # jail sshd (port 1337), ignoreIP LAN/tailscale
│   ├── timers.nix              # ip_monitor (IP publique → ntfy)
│   ├── backup-hdd.nix          # disque LUKS sdb1 → /home/vlp/backup_hdd (déverrouillage initrd)
│   ├── backup-hdd-sync.nix     # copie quotidienne backup_maison → backup_hdd (06:00)
│   ├── vaultwarden-sync.nix    # sync horaire snapshot maison + hot-swap
│   ├── radicale-sync.nix       # idem pour radicale
│   ├── frigate-backup.nix      # push clips/recordings frigate → maison /mnt/cctv (rsync SSH)
│   ├── frigate-ntfy.nix        # alertes détection frigate → ntfy (poll 20 s)
│   ├── log-report.nix          # rapport logs hebdo analysé → mail (lundi 08:00)
│   └── pentest.nix             # boucle rapports pentest : fetch IMAP → analyse agent → PR
├── secrets/
│   ├── secrets.nix             # clés publiques agenix
│   └── *.age                   # secrets chiffrés (voir table ci-dessous)
├── scripts/pentest_fetch.py    # fetch IMAPS des rapports pentest
├── bin/restore_vaultwarden_backup.sh  # restore manuel du snapshot vaultwarden
├── vibe/agents/pentest-pr.toml # profil agent pentest (déployé par home-manager)
├── config-maison-frigate.md    # runbook côté maison (réception /mnt/cctv)
└── review.md                   # revue de qualité historique
```

## Inputs

| Input | Source |
|---|---|
| nixpkgs | `github:nixos/nixpkgs/nixos-26.05` |
| nixpkgs-unstable | `github:NixOS/nixpkgs/nixos-unstable` (frigate, ffmpeg, HA, radicale, vaultwarden) |
| home-manager | `github:nix-community/home-manager/release-26.05` |
| agenix | `github:ryantm/agenix` |
| mistral-vibe | `github:mistralai/mistral-vibe` |

## Services

### Home Assistant (`services/ha.nix`)

- Version `nixpkgs-unstable` (2026.12.x), custom component `frigate` du même input
- Port `8123` ; `https://azul.766c70.com` (proxy VPS `proxy-766c70` → 100.64.0.13:8123), LAN `http://192.168.2.17:8123`
- `trusted_proxies` en IPs exactes (127.0.0.1, ::1, 100.64.0.5, 100.64.0.14, 100.64.0.8, 192.168.2.1), `use_x_forwarded_for = true`
- MQTT configuré via l'UI (broker mosquitto de maison, user `frigate`)

### Frigate (`services/frigate.nix`)

- Version `nixpkgs-unstable` (0.18.x), ffmpeg 9 (unstable), décodage VA-API iGPU (`hwaccel_args` global, `/dev/dri/renderD128`)
- Détection OpenVINO device `GPU`, modèle `ssdlite_mobilenet_v2` FP16 300×300 (labelmap COCO reconstruit dans le store)
- 1 caméra TAPO (`192.168.2.22`, user `azul_tapo`, secret `frigate-camera.age`), record 3 jours
- MQTT → broker maison (100.64.0.14:1883, user `frigate`, topic `frigate`, secret `frigate-mqtt.age`)
- UI avec auth ; user viewer `ha` pour l'intégration HA (secret `frigate-ha.age`)
- Au démarrage, nettoyage des segments SHM `/dev/shm` obsolètes (ExecStartPre root)

#### Backup off-site (`system/frigate-backup.nix`)

- `clips/` poussés immédiatement à chaque nouvel événement (systemd.path) + timer 5 min ; snapshots jpg d'abord ; sans `--delete` (rétention maison 30 j)
- `recordings/` en miroir toutes les 30 min (`--delete --bwlimit=4000`)
- rsync over SSH port 1337 → `vlp@100.64.0.14:/mnt/cctv/`, clé dédiée (`frigate-backup-key.age`) ; côté maison : wrapper push-only (voir `config-maison-frigate.md`)

#### Alertes (`system/frigate-ntfy.nix`)

Timer 20 s qui poll l'API locale et poste les nouveaux événements sur `ntfy.766c70.com/frigate` (user `azul`, secret `frigate-ntfy.age`) ; `person` = priorité high.

### Vaultwarden / Radicale en standby (`services/vaultwarden.nix`, `services/radicale.nix`, `system/*-sync.nix`)

- Tournent en permanence sur azul (8222 / 5232, ouverts sur `tailscale0` uniquement) ; le VPS bascule `pass.766c70.com` / `dav.766c70.com` sur maison par défaut, fallback azul
- Données : snapshots poussés par maison dans `/home/vlp/backup_maison/`, sync horaire (staging + hot-swap si hash changé) ; restore du staging au boot (ExecStartPre)
- En failover, les écritures sur azul sont écrasées au prochain snapshot maison (lecture seule effectif)
- Restore manuel : `sudo bin/restore_vaultwarden_backup.sh [--dry-run]`

### Mail (`services/msmtp.nix`)

`mail.infomaniak.com:587` STARTTLS, compte `monitoring@766c70.com`, mot de passe via `mail.age` (passwordeval) ; `/etc/msmtprc` en 0640 root:users ; utilisé par le rapport hebdo et la boucle pentest.

## System

### Firewall (`system/firewall.nix`)

| Ports | Interface | Service |
|---|---|---|
| 1337 TCP | toutes | SSH (clé seule) |
| 41641 UDP | toutes | WireGuard Tailscale |
| 80, 8123, 1400, 1443 TCP | enp1s0 (LAN) | Frigate, HA, Sonos |
| 80, 8123, 8222, 5232 TCP | tailscale0 | Frigate, HA, Vaultwarden, Radicale |
| 67, 53 UDP | incusbr1 | DHCP/DNS Incus |

+ DNAT 8132 → 192.168.101.20:8123 (règles forward associées). `checkReversePath = "loose"`.

### fail2ban (`system/fail2ban.nix`)

Jail `sshd` (port 1337, backend systemd) : maxretry 5 / 10 min, bantime 1 h avec incrément, banaction nftables-multiport. ignoreIP : loopback, LAN azul, LAN maison, incusbr1, CGNAT tailscale, préfixe v6 FDN.

### Backups disque USB (`system/backup-hdd.nix`, `system/backup-hdd-sync.nix`)

sdb1 LUKS2 (UUID `cc4a7d9a-…`) déverrouillé dans l'initrd (clé = secret `backup-hdd.age`), monté `nofail` sur `/home/vlp/backup_hdd` ; copie quotidienne de `/home/vlp/backup_maison` à 06:00 (ignorée si le disque n'est pas monté).

### Rapport hebdo (`system/log-report.nix`)

Timer lundi 08:00 (persistent) : checks de santé (failed units, erreurs/warnings 7 j dédoublonnés, services, frigate, HA local+externe, disques, timers backup, fail2ban, tailscale) → résumé analysé avec verdict en objet du mail, détails joints seulement si anomalie. Envoi `monitoring@766c70.com` → `vlp@fdn.fr`. Test manuel : `sudo systemctl start log-report.service`.

### ip_monitor (`system/timers.nix`)

Toutes les 120 min : IP publique via api.ipify.org, notification ntfy `ip_monitor` si changement (token `ntfy.age`, user dédié `ip-monitor`, netrc temporaire).

### Boucle pentest (`system/pentest.nix`, `scripts/pentest_fetch.py`, `vibe/agents/pentest-pr.toml`)

Fetch quotidien 09:00 des rapports pentest depuis la boîte monitoring (IMAPS read-only, secret `mail.age`) → `systemd.path` sur `reports/` → `pentest-analyze` (agent mistral-vibe one-shot, profil `pentest-pr`) → branche + PR GitHub ; ntfy uniquement si PR ouverte (secret `ntfy_azul.age` via LoadCredential).

## Secrets (agenix)

Clés publiques dans `secrets/secrets.nix` (root@azul + vlp@azul).

| Secret | Owner | Usage |
|---|---|---|
| `mail.age` | root:users 0440 | msmtp + pentest-fetch (IMAP) |
| `ntfy.age` | ip-monitor | ip_monitor |
| `ntfy_azul.age` | root | notification PR pentest |
| `frigate-camera.age` | frigate | mot de passe RTSP caméra |
| `frigate-mqtt.age` | frigate | MQTT maison (user frigate) |
| `frigate-ha.age` | root | user viewer UI frigate (intégration HA) |
| `frigate-backup-key.age` | frigate-backup | clé SSH push → maison |
| `frigate-ntfy.age` | frigate-ntfy | credentials ntfy topic frigate |
| `vaultwarden.age` | vaultwarden | ADMIN_TOKEN |
| `radicale-users.age` | radicale | htpasswd |
| `backup-hdd.age` | root | clé LUKS sdb1 (initrd) |

## Réseau

- Statique `192.168.2.17/24` sur enp1s0, gateway `192.168.2.1`
- DNS-over-TLS FDN (`ns0/ns1.fdn.fr`, `IP#hostname`) + fallback Cloudflare 1.1.1.1, DNSSEC allow-downgrade, cache on (systemd-resolved)
- Tailscale (client), Incus avec NAT via tun0

## Home Manager + rebuild

`home.nix` : alias `fr` = `sudo nixos-rebuild switch --flake /home/vlp/nixos_azul`, profil agent `pentest-pr`.

```bash
git add -A && git commit -m "..." && git push   # le flake est git-based : commiter avant
fr                                              # sudo nixos-rebuild switch --flake ...
```

> Note : sous sudo, git doit pouvoir lire le repo → `sudo git config --global --add safe.directory /home/vlp/nixos_azul` (fait une fois ; sinon nix build sur l'arbre commité en cache et ignore les changements récents).

## Licence

Configuration personnelle — pas de licence.
