{ config
, inputs
, pkgs
, ...
}:
let
  # ── nixpkgs-unstable ──
  unstable = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system};
in
{
  services.home-assistant = {
    enable = true;
    package = unstable.home-assistant.overrideAttrs (old: {
      doInstallCheck = false;
    });
    # ── extra components ──
    extraComponents = [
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
      "sensibo"
      "tplink"
      "sonos"
      "smartthings"
      "ntfy"
    ];
    # ── custom components ──
    customComponents = with unstable.home-assistant-custom-components; [
      frigate
    ];
    config = {
      default_config = { };
      # ── homeassistant ──
      homeassistant = {
        external_url = "https://azul.766c70.com";
        internal_url = "http://192.168.2.17:8123";
        name = "Alicante";
        latitude = "38.2042";
        longitude = "0.2853";
        elevation = 35;
        country = "ES";
        currency = "EUR";
        unit_system = "metric";
        time_zone = "Europe/Madrid";
      };
      # ── http ──
      http = {
        use_x_forwarded_for = true;
        trusted_proxies = [
          "127.0.0.1"
          "::1"
          "100.64.0.5" # proxy-766c70 (VPS)
          "100.64.0.14" # maison
          "100.64.0.8" # gateway-766c70 (VPS)
          "192.168.2.1" # box internet
        ];
      };

      # ── sonos ──
      sonos = {
        media_player = {
          hosts = [ "192.168.2.12" ];
        };
      };

    };
  };
}
