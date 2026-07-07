# Systemd timers for periodic tasks.
#
# Services defined here:
#   - my_ip         : send the current public IP by email every night at 03:30
#   - ip_monitor    : check the public IP every 5 min; fire a ntfy notification
#                     only when it has changed since the last successful check
{ config
, pkgs
, ...
}:
let
  # State file that persists the last known public IP across reboots
  stateDir = "/var/lib/ip-monitor";
  stateFile = "${stateDir}/last_ip";

  # Shell script that does the actual comparison + notification
  ipMonitorScript = pkgs.writeShellScript "ip-monitor" ''
    set -euo pipefail

    HOST="${config.networking.hostName}"

    # Resolve the ntfy token stored in the agenix secret
    NTFY_TOKEN="$(cat ${config.age.secrets.ntfy.path})"

    # Fetch the current public IPv4 address; bail with a clear message on failure
    if ! CURRENT_IP="$(${pkgs.curl}/bin/curl -sf --max-time 10 https://api.ipify.org)"; then
      echo "ip-monitor: failed to fetch public IP, skipping" >&2
      exit 1
    fi

    # Read the previously cached IP (empty string if the file does not exist yet)
    PREVIOUS_IP=""
    if [ -f "${stateFile}" ]; then
      PREVIOUS_IP="$(cat ${stateFile})"
    fi

    # Nothing to do when the IP has not changed
    if [ "$CURRENT_IP" = "$PREVIOUS_IP" ]; then
      exit 0
    fi

    # Send the ntfy notification first; only persist the new IP on success so
    # that a failed notification is retried on the next run
    if ! ${pkgs.curl}/bin/curl -sf --max-time 10 \
        -H "Title: $HOST - IP changed" \
        -H "Tags: warning,globe_with_meridians" \
        -d "Public IP changed from ''${PREVIOUS_IP:-unknown} to $CURRENT_IP" \
        --config - <<EOF
user = "homeserver_azul:$NTFY_TOKEN"
url = "https://ntfy.vlp.fdn.fr/my_ip"
EOF
    then
      echo "ip-monitor: ntfy notification failed for IP $CURRENT_IP" >&2
      exit 1
    fi

    # Persist the new IP only after a successful notification
    mkdir -p "${stateDir}"
    echo "$CURRENT_IP" > "${stateFile}"
  '';
in
{
  # ── agenix secret ──────────────────────────────────────────────────────────
  # The secret file must contain a single line with the ntfy token used for
  # HTTP basic auth (user: homeserver_azul).
  age.secrets.ntfy = {
    file = ../secrets/ntfy.age;
    owner = "root";
  };

  # ── ip-monitor (IP-change detection + ntfy) ────────────────────────────────
  systemd.timers."ip_monitor" = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      # Run at boot, then every 5 minutes
      OnBootSec = "1min";
      OnUnitActiveSec = "5min";
      Unit = "ip_monitor.service";
    };
  };

  systemd.services."ip_monitor" = {
    description = "Check public IP and send ntfy notification on change";
    script = "${ipMonitorScript}";
    serviceConfig = {
      Type = "oneshot";
      User = "root";
      # Give the state directory correct permissions on first run
      StateDirectory = "ip-monitor";
      StateDirectoryMode = "0700";
    };
  };

  # ── my_ip (nightly email with current IP) ──────────────────────────────────
  systemd.timers."my_ip" = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "*-*-* 3:30:00";
      Unit = "my_ip.service";
    };
  };

  systemd.services."my_ip" = {
    description = "Send current public IP by email";
    script = ''
      ${pkgs.curl}/bin/curl -sf --max-time 10 https://api.ipify.org\?format\=json \
        | ${pkgs.jq}/bin/jq -r '"Subject: ${config.networking.hostName} ip\n${config.networking.hostName} ip:\(.ip)"' \
        | ${pkgs.msmtp}/bin/msmtp thomas@criscione.fr
    '';
    serviceConfig = {
      Type = "oneshot";
      User = "root";
    };
  };
}
