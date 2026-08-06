# nixos_azul

NixOS configuration for **azul** — a home-server running NixOS 24.11 (flakes).

---

## Overview

| Property      | Value                   |
|---------------|-------------------------|
| Hostname      | `azul`                  |
| IP address    | `192.168.2.8`           |
| Tailscale IP  | `100.64.0.13`           |
| Architecture  | `x86_64-linux`          |
| NixOS channel | `nixos-24.11`           |
| Timezone      | `Europe/Paris`          |
| SSH port      | `1337`                  |
| User          | `vlp`                   |

---

## Structure

```
.
├── flake.nix                  # Flake definition (inputs + nixosConfigurations)
├── flake.lock
├── configuration.nix          # Main system configuration
├── hardware-configuration.nix # Hardware scan output
├── home.nix                   # Home Manager configuration (user vlp)
├── services/
│   ├── ha.nix                 # Home Assistant
│   ├── freshrss.nix           # FreshRSS
│   └── msmtp.nix              # MSMTP (mail sending)
├── system/
│   ├── caddy.nix              # Caddy reverse proxy
│   ├── firewall.nix           # nftables firewall rules
│   └── timers.nix             # Systemd timers (IP monitor)
├── secrets/
│   ├── secrets.nix            # agenix public-key declarations
│   ├── mail.age               # Encrypted mail credential
│   └── ntfy.age               # Encrypted ntfy token
└── bin/
    ├── open_backup.sh         # Unlock & mount LUKS backup volume
    └── close_backup.sh        # Unmount & close LUKS backup volume
```

---

## Inputs

| Input         | Source                                          |
|---------------|-------------------------------------------------|
| nixpkgs       | `github:nixos/nixpkgs/nixos-24.11`              |
| home-manager  | `github:nix-community/home-manager/release-24.11` |
| agenix        | `github:ryantm/agenix`                          |

---

## Services

### Home Assistant (`services/ha.nix`)

Home Assistant with PostgreSQL support (`psycopg2`) and a curated set of extra
components:

- Smart-home integrations: `shelly`, `mqtt`, `nuki`, `sensibo`, `tplink`, `sonos`, `smartthings`, `xiaomi_ble`, `xiaomi_miio`
- Media automation: `radarr`, `sonarr`, `lidarr`
- Weather / misc: `met`, `google_translate`, `radio_browser`

The instance is exposed locally on port `8123` and is reachable through the
Caddy reverse proxy at `azul.vlp.fdn.fr` (HTTPS) or directly via Tailscale.

### MSMTP (`services/msmtp.nix`)

Sends system mail via Infomaniak SMTP (`mail.infomaniak.com:587`, STARTTLS).
Credentials are stored in the agenix-managed secret `mail.age`.

### FreshRSS (`services/freshrss.nix`)

FreshRSS is enabled with the NixOS module and served by nginx on
`127.0.0.1:8580` (also reachable via the host IP for external reverse-proxy
backends). Authentication mode is set to `http_auth` for proxy-managed auth.

### Caddy (`system/caddy.nix`)

Caddy reverse proxy configured to serve `azul.vlp.fdn.fr` with automatic
HTTPS. Acts as the TLS termination point in front of Home Assistant.

### Firewall (`system/firewall.nix`)

nftables-based firewall with two tiers of access:

| Port | Protocol | Interface   | Description            |
|------|----------|-------------|------------------------|
| 80   | TCP      | all         | HTTP → HTTPS redirect  |
| 443  | TCP      | all         | HTTPS (Caddy)          |
| 1337 | TCP      | all         | SSH                    |
| 1400 | TCP      | all         | Sonos                  |
| 1443 | TCP      | all         | Sonos (TLS)            |
| 8123 | TCP      | tailscale0  | Home Assistant (TS)    |
| 8580 | TCP      | enp1s0      | FreshRSS backend       |

`checkReversePath = "loose"` is set to allow correct routing with OpenVPN /
Tailscale.

### IP Monitor (`system/timers.nix`)

A systemd timer that polls <https://api.ipify.org> every **120 minutes** (and
once at boot) to detect public-IP changes. When a change is detected it fires a
push notification via a self-hosted [ntfy](https://ntfy.sh) instance. The ntfy
token is stored in `ntfy.age`.

---

## Secrets (agenix)

Secrets are encrypted with [agenix](https://github.com/ryantm/agenix) and
decrypted at activation time using the host's SSH host key.

| Secret     | Owner  | Used by                  |
|------------|--------|--------------------------|
| `mail.age` | `vlp`  | msmtp                    |
| `ntfy.age` | `root` | ip_monitor systemd timer |

Authorised public keys are declared in `secrets/secrets.nix`.

---

## Networking

- Static IPv4 `192.168.1.163/24` on `eno1`, gateway `192.168.1.1`
- DNS: `1.1.1.1`
- [Tailscale](https://tailscale.com) (client mode, routing features enabled)
- [Incus](https://linuxcontainers.org/incus/) container runtime with NAT via `tun0`
- nftables enabled

---

## Virtualisation

[Incus](https://linuxcontainers.org/incus/) (the LXD successor) is enabled.
User `vlp` is a member of the `incus-admin` group.

---

## Backup

A LUKS-encrypted USB volume can be mounted/unmounted with the helper scripts in
`bin/`:

```bash
# Unlock and mount
sudo bin/open_backup.sh

# Unmount and close
sudo bin/close_backup.sh
```

The volume is opened as `/dev/mapper/partoche` and mounted at
`/home/vlp/backup_maison`.

---

## Home Manager

Managed via the NixOS module (`home-manager.nixosModules.home-manager`) for user
`vlp`. Configuration lives in `home.nix` and provides:

- bash with completion + custom `$PATH` additions
- `fr` alias: `sudo nixos-rebuild switch --flake /home/vlp/nixos_azul`

---

## Rebuild

```bash
sudo nixos-rebuild switch --flake /home/vlp/nixos_azul
# or simply:
fr
```

---

## License

Personal configuration — no license.
