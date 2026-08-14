{ ... }:
let
  # Ports exposed on all interfaces
  publicTCPPorts = [
    1337 # SSH
    1400 # Sonos
    1443 # Sonos
    8132 # Home Assistant forwarded to Incus
  ];

  # Ports accessible only via Tailscale (tailscale0)
  localTCPPorts = [
    80
    443
    8123 # HA — direct access via reverse maison
  ];

  # Ports accessible only via Tailscale (tailscale0)
  tailscaleTCPPorts = [
    80
    443
    8123 # HA — direct access via Tailscale (Caddy still reaches it via localhost)
  ];
in
{
  networking.nftables.enable = true;
  networking.firewall = {
    enable = true;
    checkReversePath = "loose";
    allowedTCPPorts = publicTCPPorts;
    interfaces."enp1s0".allowedTCPPorts = localTCPPorts;
    interfaces."tailscale0".allowedTCPPorts = tailscaleTCPPorts;
  };
}
