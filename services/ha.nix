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
          hosts = [ "192.168.2.10" ];
        };
      };

      # Frigate motion sensor via MQTT
      binary_sensor = [
        {
          platform = "mqtt";
          name = "Tapo Azul Motion";
          state_topic = "frigate/tapo_azul/motion";
          payload_on = "ON";
          payload_off = "OFF";
          device_class = "motion";
          availability_topic = "frigate/available";
        }
      ];

      # Frigate camera live view (same host, Frigate on port 5000)
      camera = [
        {
          platform = "generic";
          name = "Tapo Azul";
          still_image_url = "http://localhost:5000/api/tapo_azul/latest.jpg";
          stream_source = "http://localhost:5000/api/tapo_azul/stream";
        }
      ];
    };
  };
}
