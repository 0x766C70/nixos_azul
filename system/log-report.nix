# Rapport hebdomadaire des logs d'azul, envoyé par mail (msmtp → Infomaniak).
#
# Timer lundi 08:00 (Persistent = rattrape un run manqué après un arrêt).
# Le service tourne en root : accès journalctl complet + lecture du secret
# mail.age (0440 root:users) pour msmtp. Envoi via `msmtp -t` (compte default
# monitoring@766c70.com), destinataire vlp@fdn.fr.
{ pkgs, ... }:
let
  recipient = "vlp@fdn.fr";
  reportScript = pkgs.writeShellApplication {
    name = "log-report";
    runtimeInputs = with pkgs; [
      coreutils
      gnugrep
      gnused
      jq
      curl
      systemd
      msmtp
    ];
    text = ''
      set -uo pipefail
      HOST="$(cat /etc/hostname)"
      DATE="$(date -Is)"

      {
        echo "To: ${recipient}"
        echo "From: monitoring@766c70.com"
        echo "Subject: [azul] rapport logs hebdo — $HOST — $DATE"
        echo "Content-Type: text/plain; charset=utf-8"
        echo ""
        echo "===== Unités en failed ====="
        systemctl --failed --no-legend --plain || true
        echo "(aucune si vide)"
        echo ""
        echo "===== Erreurs 7j (dédoublonnées, top 20; bruit scanner/sudo/dbus exclu) ====="
        journalctl --since "7 days ago" --no-pager -p err \
          | grep -vE "kex_exchange|preauth|pam_unix|sudo\[|dbus-broker" \
          | sed -E 's/^[^ ]+ [^ ]+ [^ ]+ [^ ]+: //; s/[0-9a-f]{8,}//g; s/[0-9]+//g' \
          | sort | uniq -c | sort -rn | head -20 || true
        echo "(aucune si vide)"
        echo ""
        echo "===== Warnings 7j (top 10; KeyError/pysmartthings/custom-integration exclus) ====="
        journalctl --since "7 days ago" --no-pager -p warning \
          | grep -viE "KeyError|pysmartthings|custom integration" \
          | sed -E 's/^[^ ]+ [^ ]+ [^ ]+ [^ ]+: //; s/[0-9a-f]{8,}//g; s/[0-9]+//g' \
          | sort | uniq -c | sort -rn | head -10 || true
        echo "(aucun si vide)"
        echo ""
        echo "===== Services métier ====="
        for s in frigate home-assistant radicale vaultwarden fail2ban tailscaled sshd; do
          printf '%-18s %s\n' "$s" "$(systemctl is-active "$s".service || true)"
        done
        echo ""
        echo "===== Disques ====="
        df -h / /home/vlp/backup_hdd 2>/dev/null || df -h /
        echo ""
        echo "===== Store nix ====="
        du -sh /nix/store 2>/dev/null || true
        echo ""
        echo "===== Timers (prochaine exécution) ====="
        systemctl list-timers --all --no-pager \
          | grep -E "backup|sync|frigate|pentest|nix-gc|log-report" || true
        echo ""
        echo "===== fail2ban : bans sur 7j ====="
        journalctl -u fail2ban --since "7 days ago" --no-pager | grep -c "Ban " || true
        echo ""
        echo "===== frigate (stats caméra) ====="
        curl -s -m 5 http://127.0.0.1:5000/api/stats | jq -c '.cameras // {}' || echo "frigate injoignable"
        echo ""
        echo "===== tailscale (peers up) ====="
        tailscale status 2>/dev/null | grep -cE "active|idle" || true
      } | msmtp -t

      echo "log-report: rapport envoyé à ${recipient}"
    '';
  };
in
{
  systemd.services.log-report = {
    description = "Rapport hebdomadaire des logs d'azul par mail";
    script = "${reportScript}/bin/log-report";
    serviceConfig = {
      Type = "oneshot";
    };
  };

  systemd.timers.log-report = {
    description = "Rapport logs hebdo (lundi 08:00)";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "Mon 08:00";
      Persistent = true;
    };
  };
}
