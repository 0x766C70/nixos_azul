{ ... }:
let
  # Ports exposed on all interfaces
  publicTCPPorts = [
    1337 # SSH
    80   # HTTP  (Caddy — redirects to HTTPS)
    443  # HTTPS (Caddy)
    8123 # HA
  ];

  # Ports accessible only via Tailscale (tailscale0)
  tailscaleTCPPorts = [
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
