# timers systemd — ip_monitor (IP publique → ntfy si changement, toutes les 120 min)
{ config
, pkgs
, ...
}:
let
  stateDir = "/var/lib/ip-monitor";
  stateFile = "${stateDir}/last_ip";

  ntfyHost = "ntfy.766c70.com";
  ntfyTopic = "ip_monitor";
  ntfyUser = "azul";

  ipMonitorScript = pkgs.writeShellScript "ip-monitor" ''
    set -euo pipefail

    HOST="${config.networking.hostName}"
    NTFY_TOKEN="$(cat ${config.age.secrets.ntfy.path})"

    if ! CURRENT_IP="$(curl -sf --max-time 10 https://api.ipify.org)"; then
      echo "ip-monitor: failed to fetch public IP, skipping" >&2
      exit 1
    fi

    PREVIOUS_IP=""
    if [ -f "${stateFile}" ]; then
      PREVIOUS_IP="$(cat ${stateFile})"
    fi

    if [ "$CURRENT_IP" = "$PREVIOUS_IP" ]; then
      exit 0
    fi

    NETRC="$(mktemp)"
    trap 'rm -f "$NETRC"' EXIT
    chmod 0600 "$NETRC"
    printf 'machine %s login %s password %s\n' "${ntfyHost}" "${ntfyUser}" "$NTFY_TOKEN" > "$NETRC"

    if ! curl -sf --max-time 10 --netrc-file "$NETRC" \
        -H "Title: $HOST - IP changed" \
        -H "Tags: warning,globe_with_meridians" \
        -d "Public IP changed from ''${PREVIOUS_IP:-unknown} to $CURRENT_IP" \
        "https://${ntfyHost}/${ntfyTopic}"
    then
      echo "ip-monitor: ntfy notification failed for IP $CURRENT_IP" >&2
      exit 1
    fi

    mkdir -p "${stateDir}"
    echo "$CURRENT_IP" > "${stateFile}"
  '';
in
{
  # ── user ip-monitor ──
  users.groups.ip-monitor = { };
  users.users.ip-monitor = {
    isSystemUser = true;
    group = "ip-monitor";
    description = "ip-monitor systemd service user";
  };

  # ── secret ntfy ──
  age.secrets.ntfy = {
    file = ../secrets/ntfy.age;
    owner = "ip-monitor";
    group = "ip-monitor";
    mode = "0400";
  };

  # ── timer ip_monitor ──
  systemd.timers."ip_monitor" = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitActiveSec = "120min";
      AccuracySec = "1min";
      RandomizedDelaySec = "5min";
    };
  };

  systemd.services."ip_monitor" = {
    description = "Check public IP and send ntfy notification on change";
    path = [ pkgs.curl ];
    script = "${ipMonitorScript}";
    serviceConfig = {
      Type = "oneshot";
      User = "ip-monitor";
      Group = "ip-monitor";
      StateDirectory = "ip-monitor";
      StateDirectoryMode = "0700";
      UMask = "0077";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      CapabilityBoundingSet = "";
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_INET6"
      ];
    };
  };

}
