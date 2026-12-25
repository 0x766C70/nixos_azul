{ ... }:
{
  services.fail2ban = {
    enable = true;

    maxretry = 5;
    bantime = "1h";
    banaction = "nftables-multiport";
    bantime-increment.enable = true;

    # ── ignoreIP (réseaux de confiance) ──
    ignoreIP = [
      "127.0.0.0/8"
      "::1"
      "192.168.2.0/24" # LAN azul (enp1s0)
      "192.168.1.0/24" # LAN maison (réseau autour de nixos_maison)
      "192.168.101.0/24" # incusbr1
      "100.64.0.0/10" # Tailscale CGNAT
      "2001:910:131a:ffff::/64" # FDN tunnel v6 hairpin
    ];

    # ── jails ──
    jails = {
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
