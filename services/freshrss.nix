{ ... }:
let
  hostIp = "192.168.2.8";
  freshRssPort = 8580;
in
{
  services.freshrss = {
    enable = true;
    baseUrl = "http://${hostIp}:${toString freshRssPort}";
    authType = "http_auth";
    webserver = "nginx";
    virtualHost = "freshrss";
  };

  services.nginx.virtualHosts."freshrss" = {
    serverName = "_";
    default = true;
    listen = [
      {
        addr = "127.0.0.1";
        port = freshRssPort;
      }
      {
        addr = hostIp;
        port = freshRssPort;
      }
    ];
  };
}
