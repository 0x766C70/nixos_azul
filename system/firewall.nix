# firewall nftables d'azul
{ ... }:
let
  # ── ports par interface ──
  publicTCPPorts = [
    1337 # SSH
  ];

  lanTCPPorts = [
    80   # Frigate
    8123 # Home Assistant
    1400 # Sonos
    1443 # Sonos (TLS)
  ];

  tailscaleTCPPorts = [
    80   # Frigate
    8123 # Home Assistant
    8222 # Vaultwarden
    5232 # Radicale
  ];
in
{
  networking.nftables.enable = true;

  # ── DNAT ──
  networking.nftables.tables."azul-dnat" = {
    family = "ip";
    content = ''
      chain prerouting {
        type nat hook prerouting priority dstnat; policy accept;
        tcp dport 8132 dnat to 192.168.101.20:8123
      }
    '';
  };

  networking.firewall = {
    enable = true;
    checkReversePath = "loose";

    allowedTCPPorts = publicTCPPorts;
    allowedUDPPorts = [ 41641 ]; # WireGuard Tailscale

    interfaces.enp1s0.allowedTCPPorts = lanTCPPorts;
    interfaces.tailscale0.allowedTCPPorts = tailscaleTCPPorts;
    interfaces.incusbr1.allowedUDPPorts = [ 67 53 ]; # DHCP/DNS Incus

    extraForwardRules = ''
      ip daddr 192.168.101.20 tcp dport 8123 ct state new,established,related accept
      ip saddr 192.168.101.20 tcp sport 8123 ct state established,related accept
    '';
  };
}
