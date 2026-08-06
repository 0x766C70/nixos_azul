{ ... }:
let
  freshRssPort = 8580;
in
{
  services.freshrss = {
    enable = true;
    baseUrl = "http://192.168.2.8:${toString freshRssPort}";
    authType = "http_auth";
    webserver = "nginx";
    virtualHost = "freshrss";
  };

  services.nginx.virtualHosts."freshrss" = {
    serverName = "_";
    default = true;
    listen = [
      {
        addr = "0.0.0.0";
        port = freshRssPort;
      }
    ];
  };
}
