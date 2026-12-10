{ ... }:
let
  # Ports ouverts sur TOUTES les interfaces (WAN inclus)
  publicTCPPorts = [
    1337 # SSH — authentification par clé uniquement (voir configuration.nix)
  ];

  # Ports ouverts uniquement sur le LAN (enp1s0 — interface réelle de azul,
  # voir `ip addr` ; configuration.nix mentionne eno1 mais cette interface
  # n'existe pas sur cette machine)
  lanTCPPorts = [
    80   # Frigate (vhost nginx frigate.local — écoute sur 0.0.0.0:80)
    8123 # Home Assistant
    1400 # Sonos
    1443 # Sonos (TLS)
  ];

  # Ports ouverts uniquement via Tailscale (accès distant + frontal nixos_maison)
  # 5000 est volontairement absent : le nginx embarqué de Frigate n'écoute
  # dessus que sur 127.0.0.1, le rendre joignable n'aurait aucun effet.
  tailscaleTCPPorts = [
    80   # Frigate
    8123 # Home Assistant
    8222 # Vaultwarden (le VPS y bascule pass.766c70.com via Tailscale)
    5232 # Radicale (le VPS y bascule dav.766c70.com via Tailscale)
  ];
in
{
  networking.nftables.enable = true;

  # DNAT vers une autre machine du réseau.
  # networking.nat.forwardPorts est inutilisable ici : networking.nat est déjà
  # configuré dans configuration.nix pour le NAT Incus (externalInterface tun0).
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
    # Routage asymétrique avec Tailscale / OpenVPN
    checkReversePath = "loose";

    allowedTCPPorts = publicTCPPorts;
    # WireGuard : connexions directes entre peers Tailscale (sinon relais DERP)
    allowedUDPPorts = [ 41641 ];

    interfaces.enp1s0.allowedTCPPorts = lanTCPPorts;
    interfaces.tailscale0.allowedTCPPorts = tailscaleTCPPorts;
    # DHCP + DNS pour les conteneurs Incus
    interfaces.incusbr1.allowedUDPPorts = [ 67 53 ];

    # Le DNAT ci-dessus redirige 8132 vers 192.168.101.20:8123, mais le
    # firewall nftables bloque la chaîne forward par défaut : il faut
    # explicitement accepter le trafic forwardé correspondant.
    extraForwardRules = ''
      ip daddr 192.168.101.20 tcp dport 8123 ct state new,established,related accept
      ip saddr 192.168.101.20 tcp sport 8123 ct state established,related accept
    '';
  };
}
