{ config
, pkgs
, ...
}:
{
  services.home-assistant = {
    enable = true;
    package = (pkgs.home-assistant.override { extraPackages = ps: [ ps.psycopg2 ]; });
    extraComponents = [
      # Components required to complete the onboarding
      "analytics"
      "google_translate"
      "met"
      "isal"
      "shelly"
      "mqtt"
      "xiaomi_ble"
      "xiaomi_miio"
      "nuki"
      "onvif"
      "sensibo"
      "tplink"
      "sonos"
      "smartthings"
      "radarr"
      "sonarr"
      "lidarr"
    ];
    config = {
      default_config = { 
      };
      homeassistant = {
        external_url = "https://dashboard.766c70.com";
        internal_url = "http://192.168.2.8:8123";
      };
      http = {
        use_x_forwarded_for = true;
        trusted_proxies = [
          "127.0.0.1" # localhost (Caddy reverse proxy)
          "::1" # localhost IPv6
          "192.168.1.0/24" # Paris network
          "192.168.2.0/24" # Azul network
          "100.64.0.0/10" # Tailscale CGNAT range
        ];
      };

      sonos = {
        media_player = {
          hosts = [ "192.168.2.10" ];
        };
      };
    };
  };
}
