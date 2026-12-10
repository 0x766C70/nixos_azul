# Revue de qualité — nixos_azul

> Revue effectuée le 2026-08-19  
> Périmètre : structure, sécurité, optimisation du code

---

## 1. Structure

### ✅ Points positifs

- **Découpage logique cohérent** : la configuration est bien séparée en trois répertoires (`services/`, `system/`, `secrets/`), ce qui facilite la navigation et la maintenance.
- **Flake bien formé** : `flake.nix` pin toutes ses entrées (`nixpkgs`, `home-manager`, `agenix`) sur la même branche (`nixos-26.05`), garantissant la cohérence des versions.
- **Secrets externalisés** : l'utilisation d'agenix pour `mail.age` et `ntfy.age` est la bonne approche ; aucun secret en clair dans les fichiers `.nix` versionnés.
- **README complet** : tableau de bord, arborescence, description des services, procédure de rebuild — le README est bien tenu.

### ⚠️ Points à améliorer

| Problème | Fichier | Suggestion |
|---|---|---|
| README mentionne `nixos-24.11` mais `flake.nix` utilise `nixos-26.05` | `README.md` | Mettre à jour le tableau "Inputs" et le champ "NixOS channel" |
| `home.nix` contient un `# TODO add your custom bashrc here` | `home.nix` | Supprimer le TODO ou le compléter |
| `caddy.nix` est entièrement commenté (vhost en commentaire) | `system/caddy.nix` | Activer la configuration ou documenter pourquoi elle est désactivée |
| `hardware-configuration.nix` concaténé dans le même fichier que `home.nix` (affichage) | — | Pas de problème réel, artefact d'affichage uniquement |
| Le dossier `model/` contient des fichiers binaires ML non documentés | `model/` | Ajouter une note dans le README expliquant l'origine et l'usage de ces fichiers |
| `bin/` contient des scripts manuels sans documentation dans le README sur les prérequis (`cryptsetup`, droits sudo) | `bin/` | Ajouter les prérequis explicitement |

---

## 2. Sécurité

### ✅ Points positifs

- **SSH renforcé** : port non-standard (1337), authentification par clé uniquement (`PasswordAuthentication = false`), clés ed25519 exclusivement.
- **Secrets chiffrés avec agenix** : les credentials sensibles (mail, ntfy) ne transitent jamais en clair dans le dépôt.
- **Firewall nftables en deux niveaux** : ports publics restreints au strict nécessaire ; ports internes (80, 443, 8123) limités aux interfaces `enp1s0` et `tailscale0`.
- **Boot EFI sécurisé** : `fmask=0077 dmask=0077` sur la partition `/boot` — permissions restrictives correctes.
- **Tailscale** : accès à Home Assistant protégé derrière le VPN mesh pour les connexions distantes.
- **LUKS** sur le volume de sauvegarde USB.

### 🔴 Problèmes critiques

| Problème | Fichier | Impact | Suggestion |
|---|---|---|---|
| **Mot de passe caméra TAPO en clair** : `cameraPassword = "<REDACTED-CAMERA-PASSWORD>"` | `services/frigate.nix` | Credential exposé dans le dépôt Git | Créer un secret agenix `frigate-camera.age` et utiliser `passwordeval` ou une variable d'environnement |
| **Mot de passe MQTT en clair** : `password = "<REDACTED-MQTT-PASSWORD>"` dans la config Frigate | `services/frigate.nix` | Credential exposé dans le dépôt Git | Même approche : secret agenix dédié |

> **Ces deux credentials sont dans l'historique Git et doivent être révoqués/changés immédiatement, même après correction dans les fichiers.**

### ⚠️ Points à surveiller

| Problème | Fichier | Suggestion |
|---|---|---|
| `checkReversePath = "loose"` désactive la vérification de chemin de retour | `system/firewall.nix` | Documenter pourquoi c'est nécessaire (OpenVPN/Tailscale) ; envisager `"strict"` si possible |
| Le port 8132 (forwarding vers Incus HA) est ouvert sur toutes les interfaces | `system/firewall.nix` | Limiter à une interface spécifique si ce port ne doit pas être public |
| `ip_monitor` tourne en `User = "root"` | `system/timers.nix` | Envisager un utilisateur système dédié avec accès limité au secret ntfy |
| Le secret `mail.age` appartient à `vlp` (user non-root) | `secrets/secrets.nix` | Vérifier que msmtp s'exécute bien sous cet utilisateur ; sinon préférer `owner = "root"` |
| `allowUnfree = true` globalement | `configuration.nix` | Acceptable mais noter les packages unfree utilisés pour audit |
| Les scripts `bin/` ne vérifient pas les erreurs de montage LUKS | `bin/open_backup.sh` | Ajouter `set -euo pipefail` |

---

## 3. Optimisation du code

### ✅ Points positifs

- **Variables locales dans `let…in`** : les fichiers `frigate.nix`, `caddy.nix`, `firewall.nix` et `timers.nix` utilisent des blocs `let` pour éviter la répétition — bonne pratique Nix.
- **`ipMonitorScript`** : le script shell est bien écrit (`set -euo pipefail`, timeout sur `curl`, logique "notify before persist" pour éviter les notifications manquées).
- **`home-manager.useGlobalPkgs = true` et `useUserPackages = true`** : évite la double évaluation de nixpkgs.

### ⚠️ Points à améliorer

| Problème | Fichier | Suggestion |
|---|---|---|
| La typo `"192.168.1.1."` (point final) dans `defaultGateway` | `configuration.nix` | Corriger en `"192.168.1.1"` — peut provoquer une erreur réseau au boot |
| `networking.useDHCP = lib.mkDefault true` dans `hardware-configuration.nix` entre en conflit avec l'adresse statique définie dans `configuration.nix` | `hardware-configuration.nix` | Désactiver DHCP globalement (`networking.useDHCP = false`) et ne configurer que `eno1` statiquement |
| Le détecteur OpenVINO et le modèle YOLO NAS sont commentés mais laissés dans le code | `services/frigate.nix` | Supprimer le code mort ou le déplacer dans un fichier `frigate-openvino.nix.disabled` avec un commentaire explicatif |
| `home.packages = []` vide | `home.nix` | Peut être omis si on ne prévoit pas de packages utilisateur |
| `users.users.vlp.packages = []` vide | `configuration.nix` | Idem, peut être omis |
| L'IP de Home Assistant dans le README (`192.168.2.8`) diffère de l'IP statique configurée (`192.168.1.163`) | `README.md` / `configuration.nix` | Vérifier et harmoniser (HA tourne probablement dans un conteneur Incus sur `192.168.2.x`) |
| `ntfy.799c70.com` dans le script vs `mqtt.766c70.com` dans frigate — domaines différents | `system/timers.nix` | Vérifier s'il s'agit d'une typo ou de deux serveurs distincts |

---

## Résumé des priorités

| Priorité | Action |
|---|---|
| 🔴 Immédiat | Révoquer et changer le mot de passe caméra TAPO (`<REDACTED-CAMERA-PASSWORD>`) et le mot de passe MQTT (`<REDACTED-MQTT-PASSWORD>`) — ils sont dans l'historique Git |
| 🔴 Immédiat | Migrer ces credentials vers des secrets agenix |
| 🟠 Court terme | Corriger la typo `"192.168.1.1."` dans `defaultGateway` |
| 🟠 Court terme | Résoudre le conflit DHCP/statique dans `hardware-configuration.nix` |
| 🟡 Moyen terme | Nettoyer le code commenté dans `frigate.nix` et `caddy.nix` |
| 🟡 Moyen terme | Mettre à jour le README (version NixOS, IP HA) |
| 🟢 Amélioration | Faire tourner `ip_monitor` sous un utilisateur non-root |
| 🟢 Amélioration | Ajouter `set -euo pipefail` dans les scripts `bin/` |
