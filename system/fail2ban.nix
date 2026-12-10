{ ... }:
{
  services.fail2ban = {
    enable = true;

    # Max login attempts before ban (global default)
    maxretry = 5;

    # How long an IP stays banned (global default: 1 hour)
    bantime = "1h";

    # nftables-multiport works with networking.nftables.enable = true
    # (declared in system/firewall.nix)
    banaction = "nftables-multiport";

    # Repeat offenders get exponentially longer bans
    bantime-increment.enable = true;

    # Never ban our own networks: a typo on a password from a home or
    # Tailscale client must not lock the household out. Local services
    # also reach the host through the FDN tunnel v6 prefix (hairpin), so
    # ignore it too.
    ignoreIP = [
      "127.0.0.0/8"
      "::1"
      "192.168.2.0/24" # LAN azul (enp1s0)
      "192.168.1.0/24" # LAN maison (réseau autour de nixos_maison)
      "192.168.101.0/24" # incusbr1
      "100.64.0.0/10" # Tailscale CGNAT
      "2001:910:131a:ffff::/64" # FDN tunnel v6 hairpin
    ];

    jails = {
      # The only public TCP port on azul (see system/firewall.nix).
      # HA (8123) and Frigate (80) are LAN/Tailscale-only, and the DNAT
      # 8132 forwards to 192.168.101.20 which runs its own fail2ban.
      sshd = {
        settings = {
          enabled = true;
          backend = "systemd";
          port = "1337";
          filter = "sshd";
          findtime = "10m";
        };
      };
    };
  };
}
