{ ... }:
let
  ha_fqdn = "ha.vlp.fdn.fr";
in {
  services.caddy = {
    enable = true;
    virtualHosts.${ha_fqdn}.extraConfig = ''
      # Forward real client IP to Home Assistant
      reverse_proxy http://localhost:8123 {
        header_up Host {host}
        header_up X-Real-IP {remote_host}
        header_up X-Forwarded-For {remote_host}
        header_up X-Forwarded-Proto {scheme}
      }
    '';
  };
}

