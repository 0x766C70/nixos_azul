# Systemd timers for periodic tasks.
#
# Services defined here:
#   - ip_monitor : check the public IPv4 every 120 minutes (and once at boot);
#                  fire a ntfy notification only when it changed since the
#                  last successful check.
{ config
, pkgs
, ...
}:
let
  # State file that persists the last known public IP across reboots
  stateDir = "/var/lib/ip-monitor";
  stateFile = "${stateDir}/last_ip";

  ntfyHost = "ntfy.766c70.com";
  ntfyTopic = "ip_monitor";
  ntfyUser = "azul";

  # Shell script that does the actual comparison + notification
  ipMonitorScript = pkgs.writeShellScript "ip-monitor" ''
    set -euo pipefail

    HOST="${config.networking.hostName}"

    # Resolve the ntfy token stored in the agenix secret
    NTFY_TOKEN="$(cat ${config.age.secrets.ntfy.path})"

    # Fetch the current public IPv4 address; bail with a clear message on failure
    if ! CURRENT_IP="$(curl -sf --max-time 10 https://api.ipify.org)"; then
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

    # Keep the token out of the curl process argv (world-readable via
    # /proc/<pid>/cmdline while curl runs): pass it through a private netrc
    # file instead of -u. PrivateTmp makes mktemp land in the service's own
    # tmpfs, wiped when the service stops.
    NETRC="$(mktemp)"
    trap 'rm -f "$NETRC"' EXIT
    chmod 0600 "$NETRC"
    printf 'machine %s login %s password %s\n' "${ntfyHost}" "${ntfyUser}" "$NTFY_TOKEN" > "$NETRC"

    # Send the ntfy notification first; only persist the new IP on success so
    # that a failed notification is retried on the next run
    if ! curl -sf --max-time 10 --netrc-file "$NETRC" \
        -H "Title: $HOST - IP changed" \
        -H "Tags: warning,globe_with_meridians" \
        -d "Public IP changed from ''${PREVIOUS_IP:-unknown} to $CURRENT_IP" \
        "https://${ntfyHost}/${ntfyTopic}"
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
  # ── dedicated unprivileged user ────────────────────────────────────────────
  # The service no longer needs root: the agenix secret and the state
  # directory are owned by this system user instead.
  users.groups.ip-monitor = { };
  users.users.ip-monitor = {
    isSystemUser = true;
    group = "ip-monitor";
    description = "ip-monitor systemd service user";
  };

  # ── agenix secret ──────────────────────────────────────────────────────────
  # The secret file must contain a single line with the ntfy token used for
  # HTTP basic auth (user: homeserver_azul).
  age.secrets.ntfy = {
    file = ../secrets/ntfy.age;
    owner = "ip-monitor";
    group = "ip-monitor";
    mode = "0400";
  };

  # ── ip-monitor (IP-change detection + ntfy) ──────────────────────────────
  systemd.timers."ip_monitor" = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      # Run at boot, then every 120 minutes
      OnBootSec = "1min";
      OnUnitActiveSec = "120min";
      # Spread the load instead of firing exactly on the minute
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
      # StateDirectory is automatically added to ReadWritePaths when
      # ProtectSystem = "strict"
      StateDirectory = "ip-monitor";
      StateDirectoryMode = "0700";
      UMask = "0077";
      # Hardening: the service only needs the network and its state dir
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
