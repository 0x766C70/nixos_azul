# nixos_azul

NixOS configuration for **azul** — a home-server running NixOS 26.05 (flakes).

---

## Overview

| Property      | Value                   |
|---------------|-------------------------|
| Hostname      | `azul`                  |
| IP address    | `192.168.2.17`          |
| Tailscale IP  | `100.64.0.13`           |
| Architecture  | `x86_64-linux`          |
| NixOS channel | `nixos-26.05`           |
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
│   ├── frigate.nix            # Frigate NVR
│   └── msmtp.nix              # MSMTP (mail sending)
├── system/
│   ├── firewall.nix           # nftables firewall rules
│   └── timers.nix             # Systemd timers (IP monitor)
├── secrets/
│   ├── secrets.nix            # agenix public-key declarations
│   ├── mail.age               # Encrypted mail credential
│   ├── ntfy.age               # Encrypted ntfy token
│   └── frigate-camera.age     # Encrypted camera RTSP password
└── bin/
    └── restore_vaultwarden_backup.sh # Restore maison's vaultwarden snapshot (failover)
```

---

## Inputs

| Input         | Source                                          |
|---------------|-------------------------------------------------|
| nixpkgs       | `github:nixos/nixpkgs/nixos-26.05`              |
| home-manager  | `github:nix-community/home-manager/release-26.05` |
| agenix        | `github:ryantm/agenix`                          |

---

## Services

### Home Assistant (`services/ha.nix`)

Home Assistant with a curated set of extra components:

- Smart-home integrations: `shelly`, `mqtt`, `nuki`, `sensibo`, `tplink`, `sonos`, `smartthings`, `xiaomi_ble`, `xiaomi_miio`
- Media automation: `radarr`, `sonarr`, `lidarr`
- Weather / misc: `met`, `google_translate`, `radio_browser`

The instance listens on port `8123` and is reachable at
`https://azul.766c70.com` (TLS termination + reverse proxy on the gateway
host `nixos_maison`) or directly on the LAN / Tailscale at
`http://192.168.2.17:8123` / `http://azul.vlpnet.hs.766c70.com:8123`.

### Frigate (`services/frigate.nix`)

Frigate NVR (VA-API on Intel iGPU), served by its embedded nginx on port `80`
(`http://192.168.2.17/` on the LAN, `http://azul.vlpnet.hs.766c70.com/` via
Tailscale). The camera RTSP password is stored in the agenix secret
`frigate-camera.age` and injected via an environment variable
(`{FRIGATE_CAMERA_PASSWORD}` — Frigate uses Python `str.format` syntax).

Detection runs on the Intel iGPU via OpenVINO (`detectors.ov`, device `GPU`)
with a bundled `ssdlite_mobilenet_v2` IR model (`model.path` in the nix store,
labelmap `coco_91cl_bkgr.txt`, 300x300 NHWC/BGR) — a custom detector requires
an explicit `model`, otherwise Frigate 0.17 crashes with
`os.path.isfile(None)`. Recordings are retained **3 days** (`record.retain`).

#### Frigate off-site backup (`system/frigate-backup.nix`)

Media is pushed to the **maison** host (`vlp@100.64.0.14`, SSH port `1337`,
Tailscale) with rsync over SSH using a dedicated key (`frigate-backup-key.age`,
public key `frigate-backup@azul`):

- `clips/` (event videos + snapshots): pushed **immediately on every new event**
  via `systemd.paths.frigate-backup-clips` (`PathChanged=/var/lib/frigate/clips`,
  latency ~1-2 s — critical if an intruder cuts power/internet right after an
  event), with snapshots (`*.jpg`) sent first as an instant photo proof; a
  5-min timer remains as a safety net. No `--delete` — retention on maison is
  **30 days** (cleanup timer on maison), independent of the 3-day local
  retention, so events survive the loss of azul;
- `recordings/` (continuous segments): every **30 min**, mirror with
  `--delete --bwlimit=4000` (does not saturate azul's upload).

On maison (nixos_maison), follow **`config-maison-frigate.md`** (all-in-one
instructions for the maison-side LLM: `system/frigate-backup-receive.nix`
content, `/mnt/cctv` mount, import, deploy, checks). In short:
the public key goes into `users.users.vlp.openssh.authorizedKeys.keys` behind
a wrapper that only allows rsync **push** (`rsync --server … /mnt/cctv/*`,
pull/`--sender` refused),
plus tmpfiles rules for `/mnt/cctv/{clips,recordings}` and a
daily cleanup timer (clips 30d, recordings 7d). `/mnt/cctv` itself must be a
mount declared on maison (e.g. NFS from the NAS). Port 1337 is already public
on maison (key-only), no firewall change needed.

#### Frigate detection alerts (`system/frigate-ntfy.nix`)

Frigate 0.17 has no native ntfy provider, so a small systemd timer polls the
local API (`/api/events?after=<cursor>`, every **20 s**) and posts each **new**
detection event to `https://ntfy.766c70.com/frigate` (user `azul`, credentials
in `frigate-ntfy.age`). `person` events get ntfy priority `high`; the
notification links back to the Frigate UI via Tailscale. The cursor
(`/var/lib/frigate-ntfy/last`) is initialized on first run so the existing
backlog is not re-sent.

### MSMTP (`services/msmtp.nix`)

Sends system mail via Infomaniak SMTP (`mail.infomaniak.com:587`, STARTTLS).
Credentials are stored in the agenix-managed secret `mail.age`.

### Firewall (`system/firewall.nix`)

nftables-based firewall with three tiers of access:

| Port | Protocol | Interface            | Description               |
|------|----------|----------------------|---------------------------|
| 1337 | TCP      | all                  | SSH (key-only auth)       |
| 41641| UDP      | all                  | Tailscale (WireGuard)     |
| 80   | TCP      | `enp1s0`, `tailscale0` | Frigate (embedded nginx) |
| 8123 | TCP      | `enp1s0`, `tailscale0` | Home Assistant           |
| 1400 | TCP      | `enp1s0`             | Sonos                     |
| 1443 | TCP      | `enp1s0`             | Sonos (TLS)               |
| 67,53| UDP      | `incusbr1`           | DHCP/DNS for Incus        |

Plus a DNAT rule: external TCP `8132` → `192.168.101.20:8123` (with matching
forward rules). `checkReversePath = "loose"` is set to allow correct routing
with OpenVPN / Tailscale.

### IP Monitor (`system/timers.nix`)

A systemd timer that polls <https://api.ipify.org> every **120 minutes** (and
once at boot) to detect public-IP changes. When a change is detected it fires a
push notification to `https://ntfy.766c70.com/ip_monitor` (user `azul`). The
ntfy password is stored in `ntfy.age` and passed to curl via a private netrc
file (never in the process argv). The service runs as the dedicated
unprivileged user `ip-monitor` with systemd hardening.

---

## Secrets (agenix)

Secrets are encrypted with [agenix](https://github.com/ryantm/agenix) and
decrypted at activation time using the host's SSH host key.

| Secret               | Owner        | Used by                  |
|----------------------|--------------|--------------------------|
| `mail.age`           | `root:vlp`   | msmtp                    |
| `ntfy.age`           | `ip-monitor` | ip_monitor systemd timer |
| `frigate-camera.age` | `frigate`    | frigate (RTSP password)  |
| `frigate-backup-key.age` | `frigate-backup` | SSH key pushing frigate media to maison |
| `frigate-ntfy.age`   | `frigate-ntfy` | ntfy credentials (topic `frigate`) for detection alerts |

Authorised public keys are declared in `secrets/secrets.nix`.

---

## Networking

- Static IPv4 `192.168.2.17/24` on `enp1s0`, gateway `192.168.2.1`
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

Backups pushed by `maison` land directly in `/home/vlp/backup_maison/`
(plain directory on azul's internal disk — the old LUKS USB volume and its
`open_backup.sh` / `close_backup.sh` helpers were removed because reboots
made the external disk too fragile).

Notable content: `backup_maison/vaultwarden/` holds the nightly
crash-consistent vaultwarden snapshot (db.sqlite3 + keys).

### Vaultwarden failover (azul serves `pass.766c70.com` when maison is down)

Vaultwarden runs **permanently** on azul (port 8222, open on `tailscale0`
only). Data flow from maison:

1. maison pushes a snapshot nightly at 23:00 → `/home/vlp/backup_maison/vaultwarden/`
2. `vaultwarden-sync.timer` (hourly, `system/vaultwarden-sync.nix`) integrity-checks
   it, stages it to `/var/lib/vaultwarden-standby`, and if the hash changed,
   hot-swaps the live data (`/var/lib/vaultwarden`): stop → rsync → start
   (a few seconds of downtime = degraded mode, announced by the VPS)
3. at boot, `vaultwarden.service` ExecStartPre restores the staged snapshot
   before starting

⚠️ In failover mode, writes made on azul are **overwritten** by the next
maison snapshot — vaultwarden on azul is effectively read-only.

Manual restore (if ever needed):

```bash
sudo bin/restore_vaultwarden_backup.sh          # restore latest snapshot
curl -s -o /dev/null -w "%{http_code}\n" http://100.64.0.13:8222/alive   # → 200
```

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
