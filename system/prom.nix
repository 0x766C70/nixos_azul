# metrics → Grafana Cloud (mêmes credentials que maison, job renommé azul_node)
{ config
, pkgs
, ...
}:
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
    extraFlags = [ "--collector.ethtool" "--collector.softirqs" "--collector.tcpstat" "--collector.wifi" ];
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
            regex = "node_(cpu_seconds_total|load1|load5|load15|procs_running|procs_blocked|memory_Mem(Total|Available|Free|Buffers|Cached)_bytes|memory_Swap(Total|Free)_bytes|filesystem_(avail|size|free)_bytes|disk_(read|written)_bytes_total|disk_(reads|writes)_completed_total|disk_io_time_seconds_total|disk_io_now|network_(receive|transmit)_(bytes|packets|errs|drop)_total|hwmon_temp_(celsius|max_celsius|crit_celsius)|thermal_zone_temp|systemd_unit_state|uname_info|boot_time_seconds|time_seconds|netstat_|sockstat_)";
            action = "keep";
          }
        ];
      }
    ];
  };
}
