{ config
, inputs
, pkgs
, ...
}:
let
  # nixpkgs-unstable pour HA : stable 26.05 = 2026.5.4, unstable = 2026.11.3
  unstable = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system};
in
{
  services.home-assistant = {
    enable = true;
    # doInstallCheck = false comme le default du module 26.05 (les tests HA
    # échouent dans le sandbox nix)
    package = unstable.home-assistant.overrideAttrs (old: {
      doInstallCheck = false;
    });
    # Pas d'override psycopg2 : pas de base PostgreSQL configurée, le recorder
    # par défaut (SQLite) suffit.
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
      "sensibo"
      "tplink"
      "sonos"
      "smartthings"
      "ntfy"
    ];
    # Custom components pris sur le même nixpkgs-unstable que HA (la version
    # du composant frigate doit matcher la version de HA)
    customComponents = with unstable.home-assistant-custom-components; [
      frigate
    ];
    config = {
      default_config = { };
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
      http = {
        use_x_forwarded_for = true;
        # HA 2026.5 traite les entrées CIDR de trusted_proxies comme des
        # chaînes (le masque est perdu) : les proxies doivent être listés
        # par IP exacte, sinon toute requête avec X-Forwarded-For → 400
        # "untrusted proxy" et le frontend affiche "Unable to connect".
        trusted_proxies = [
          "127.0.0.1" # localhost
          "::1" # localhost IPv6
          "100.64.0.5" # proxy-766c70 (container reverse proxy du VPS, azul.766c70.com)
          "100.64.0.14" # maison (frontal caddy nixos_maison)
          "100.64.0.8" # VPS gateway-766c70
          "192.168.2.1" # box internet (si forward de port)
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
