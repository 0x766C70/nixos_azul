{ ... }:
let
  # Ports exposed on all interfaces
  publicTCPPorts = [
    1337  # SSH
    #1400 # Sonos a test si local port suffit
    #1443 # Sonos
    8123  # HA
  ];

  # Ports accessible only via local ports
  localTCPPorts = [
    80    # Frigate
    443   # Frigate
    1400  # Sonos
    1443  # Sonos
  ];

  # Ports accessible only via local ports
  TailscaleTCPPorts = [
    80
    443
  ];

in
{
  networking.nftables = {
    enable = true;
    tables."azul-port-forward" = {
      family = "ip";
      content = ''
        chain prerouting {
          type nat hook prerouting priority dstnat; policy accept;
          tcp dport 8132 dnat to 192.168.101.20:8123
        }
      '';
    };
  };
  networking.firewall = {
    enable = true;
    checkReversePath = "loose";
    allowedTCPPorts = publicTCPPorts;
    interfaces."enp1s0".allowedTCPPorts = localTCPPorts;
    interfaces."tailscale0".allowedTCPPorts = TailscaleTCPPorts;
    extraInputRules = ''
  	ip saddr 192.168.1.42/24 tcp dport 8123 accept
  	ip6 saddr fe80::1e69:7aff:fe0a:ede4/64 tcp dport 8123 accept
	'';
  };
}
