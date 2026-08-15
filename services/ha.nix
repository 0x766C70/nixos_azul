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
      "radio_browser"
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
      "ntfy"
    ];
    customComponents = [
      pkgs = [ "home-assistant-custom-components.frigate" "home-assistant-custom-components.bodymiscale"]
"]
    ];
    config = {
      default_config = { 
      };
      homeassistant = {
        external_url = "https://dashboard.766c70.com";
        internal_url = "http://192.168.2.8:8123";
        name = "Paris";
        latitude = "48.8885";
        longitude = "2.3756";
        elevation = 35;
        country = "FR";
        currency = "EUR";
        unit_system = "metric";
        time_zone = "Europe/Paris";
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
          hosts = [ "192.168.2.12" ];
        };
      };
    };
  };
}
