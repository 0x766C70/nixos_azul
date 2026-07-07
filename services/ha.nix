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
      "radio_browser"
      "shopping_list"
      # Recommended for fast zlib compression
      # https://www.home-assistant.io/integrations/isal
      "isal"
    ];
    config = {
      default_config = { };

      http = {
        use_x_forwarded_for = true;
        trusted_proxies = [
          "127.0.0.1"       # localhost (Caddy reverse proxy)
          "::1"             # localhost IPv6
          "100.64.0.0/10"  # Tailscale CGNAT range
          "79.117.132.127"  # external proxy
        ];
      };
    };
  };
}
