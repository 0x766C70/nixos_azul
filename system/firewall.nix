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
  tailscaleTCPPorts = [
    8123 # HA — direct access via Tailscale (Caddy still reaches it via localhost)
  ];
in
{
  networking.nftables.enable = true;
  networking.firewall = {
    enable = true;
    # Required for correct routing of VPN (OpenVPN/Tailscale) traffic with nftables
    checkReversePath = "loose";
    allowedTCPPorts = publicTCPPorts;
    interfaces."tailscale0".allowedTCPPorts = tailscaleTCPPorts;
  };
}
