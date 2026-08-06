{ ... }:
let
  # Ports exposed on all interfaces
  publicTCPPorts = [
    1337 # SSH
    80 # HTTP  (Caddy — redirects to HTTPS)
    443 # HTTPS (Caddy)
    1400 # Sonos
    1443 # Sonos
  ];

  # Ports accessible only via Tailscale (tailscale0)
  localTCPPorts = [
    8123 # HA — direct access via reverse maison
    8580 # FreshRSS — backend port for external reverse proxy
  ];

  # Ports accessible only via Tailscale (tailscale0)
  tailscaleTCPPorts = [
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
