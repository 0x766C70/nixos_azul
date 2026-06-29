{ ... }:
let
  ha_fqdn = "ha.vlp.fdn.fr";
  ha_upstream = "http://172.30.32.1:8123";
in {
  services.caddy = {
    enable = true;
    virtualHosts.${ha_fqdn}.extraConfig = ''
      # Forward real client IP to Home Assistant
      reverse_proxy ${ha_upstream} {
        header_up Host {host}
        header_up X-Real-IP {remote_host}
        header_up X-Forwarded-For {remote_host}
        header_up X-Forwarded-Proto {scheme}
      }
    '';
  };
}

