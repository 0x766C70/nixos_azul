# metrics → Grafana Cloud (remote_write + filtre keep-list)
{ config
, pkgs
, ...
}:
let
  diskTempScript = pkgs.writeShellApplication {
    name = "disk-temp-textfile";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      smartmontools
    ];
    text = ''
      set -uo pipefail
      DIR=/var/lib/node-exporter-textfile
      install -d -m 0755 -o node-exporter -g node-exporter "$DIR"
      OUT="$DIR/.disk_temp.prom.$$"
      {
        echo "# HELP node_disk_temp_celsius Temperature disque (SMART attr 194/190)."
        echo "# TYPE node_disk_temp_celsius gauge"
        for dev in /dev/sda /dev/sdb; do
          [ -b "$dev" ] || continue
          name="''${dev##*/}"
          temp="$(smartctl -A "$dev" 2>/dev/null | awk '($1==194 || $1==190) && $10 ~ /^[0-9]+$/ {print $10; exit}')"
          [ -n "$temp" ] || continue
          model="$(smartctl -i "$dev" 2>/dev/null | awk -F': *' '/^(Device Model|Model Number|Product|Model Family):/ {gsub(/"/, "", $2); print $2; exit}')"
          echo "node_disk_temp_celsius{device=\"$name\",model=\"$model\"} $temp"
        done
      } > "$OUT"
      chmod 0644 "$OUT"
      mv "$OUT" "$DIR/disk_temp.prom"
    '';
  };
in
{
  # ── secret remote_write ──
  age.secrets.prom = {
    file = ../secrets/prom.age;
    owner = "prometheus";
    group = "prometheus";
  };

  # ── node_exporter ──
  services.prometheus.exporters.node = {
    enable = true;
    listenAddress = "127.0.0.1";
    port = 9000;
    enabledCollectors = [ "systemd" ];
    extraFlags = [
      "--collector.ethtool"
      "--collector.softirqs"
      "--collector.tcpstat"
      "--collector.wifi"
      "--collector.textfile.directory=/var/lib/node-exporter-textfile"
    ];
  };

  # ── prometheus (scrape local + remote_write Grafana) ──
  services.prometheus = {
    enable = true;
    listenAddress = "127.0.0.1";
    globalConfig = {
      scrape_interval = "10s";
      external_labels = {
        host = config.networking.hostName; # "azul"
      };
    };
    checkConfig = "syntax-only";
    scrapeConfigs = [
      {
        job_name = "node_exporter";
        static_configs = [{
          targets = [ "localhost:${toString config.services.prometheus.exporters.node.port}" ];
        }];
      }
    ];
    remoteWrite = [
      {
        url = "https://prometheus-prod-01-eu-west-0.grafana.net/api/prom/push";
        basic_auth = {
          username = "737153";
          password_file = config.age.secrets.prom.path;
        };
        # ── filtre ingestion Grafana (keep-list, cf. nixos_maison docs/grafana-remote-write-filter.md) ──
        # prometheus local ingère tout ; seules les séries utiles aux dashboards partent.
        write_relabel_configs = [
          {
            source_labels = [ "__name__" ];
            regex = "node_(cpu_seconds_total|load1|load5|load15|procs_running|procs_blocked|memory_Mem(Total|Available|Free|Buffers|Cached)_bytes|memory_Swap(Total|Free)_bytes|filesystem_(avail|size|free)_bytes|disk_(read|written)_bytes_total|disk_(reads|writes)_completed_total|disk_io_time_seconds_total|disk_io_now|disk_temp_celsius|network_(receive|transmit)_(bytes|packets|errs|drop)_total|hwmon_temp_(celsius|max_celsius|crit_celsius)|thermal_zone_temp|systemd_unit_state|uname_info|boot_time_seconds|time_seconds|netstat_|sockstat_)";
            action = "keep";
          }
        ];
      }
    ];
  };

  # ── température disque SMART (textfile collector) ──
  systemd.tmpfiles.rules = [
    "d /var/lib/node-exporter-textfile 0755 node-exporter node-exporter -"
  ];

  systemd.services.disk-temp-textfile = {
    description = "Temperatures SMART des disques vers le textfile node_exporter";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${diskTempScript}/bin/disk-temp-textfile";
    };
  };

  systemd.timers.disk-temp-textfile = {
    description = "Rafraichit les temperatures SMART toutes les minutes";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "30s";
      OnUnitActiveSec = "1min";
    };
  };
}
