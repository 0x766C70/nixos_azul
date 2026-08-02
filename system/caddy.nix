{ ... }:
let
  azul_fqdn = "azul.vlp.fdn.fr";
in
{
  services.caddy = {
    enable = true;
    #virtualHosts.${azul_fqdn}.extraConfig = ''
    #  reverse_proxy http://127.0.0.1:8123
    #
    #      header {
    #        Strict-Transport-Security "max-age=31536000; includeSubDomains; preload"
    #        X-Content-Type-Options "nosniff"
    #        X-Frame-Options "DENY"
    #        Referrer-Policy "strict-origin-when-cross-origin"
    #      }
    #    '';
  };
}

