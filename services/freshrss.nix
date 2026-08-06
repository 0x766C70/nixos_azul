{ ... }:
let
  hostIp = "192.168.2.8";
  freshRssPort = 8580;
in
{
  services.freshrss = {
    enable = true;
    baseUrl = "http://${hostIp}:${toString freshRssPort}";
    defaultUser = "vlp";
    passwordFile = "/tmp/freshrss";
  };
  services.postgresql = {
    enable = true;
    ensureDatabases = [ "freshrss" ];
    ensureUsers = [
      {
        name = "freshrss";
        ensureDBOwnership = true;
      }
    ];
  };
}
