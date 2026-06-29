{ config
, pkgs
, ...
}:
{
  services.home-assistant = {
    enable = true;
    extraComponents = [
      # Components required to complete the onboarding
      "analytics"
      "google_translate"
      "met"
      "radio_browser"
      "shopping_list"
      # Recommended for fast zlib compression
      # https://www.home-assistant.io/integrations/isal
      "isal"
    ];
    config = {
      # Includes dependencies for a basic setup
      # https://www.home-assistant.io/integrations/default_config/
      default_config = { };

      # Required when running behind a reverse proxy (Caddy)
      # https://www.home-assistant.io/integrations/http/
      http = {
        use_x_forwarded_for = true;
        # Trust the Caddy reverse proxy — host loopback and incus bridge IP
        trusted_proxies = [ "127.0.0.1" "::1" "172.30.32.1" ];
      };
    };
  };
}
