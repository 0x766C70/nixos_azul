{ ... }:
let
  #ha_fqdn = "ha.vlp.fdn.fr";
in {
  services.caddy = {
    enable = true;
  };
}

