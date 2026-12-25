# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ config, pkgs, ... }:

{
  imports =
    [
      # Include the results of the hardware scan.
      ./hardware-configuration.nix
      ./services/msmtp.nix
      ./services/ha.nix
      ./services/frigate.nix
      ./services/radicale.nix
      ./services/vaultwarden.nix
      ./system/backup-hdd.nix
      ./system/backup-hdd-sync.nix
      ./system/fail2ban.nix
      ./system/firewall.nix
      ./system/frigate-backup.nix
      ./system/frigate-ntfy.nix
      ./system/log-report.nix
      ./system/timers.nix
      ./system/pentest.nix
      ./system/radicale-sync.nix
      ./system/vaultwarden-sync.nix
    ];

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  networking = {
    hostName = "azul";
    networkmanager.enable = true;
    # Global DNS lives in systemd-resolved (see services.resolved below) ;
    # networking.nameservers must stay empty or it would be written in clear
    # into /etc/resolv.conf.
    nameservers = [ ];

    interfaces = {
      # enp1s0 = interface réelle de azul (voir `ip addr`) ; IP réservée sur le LAN
      enp1s0.ipv4.addresses = [{
        address = "192.168.2.17";
        prefixLength = 24;
      }];
    };
    defaultGateway = {
      address = "192.168.2.1";
      interface = "enp1s0";
    };
  };
  networking.nat = {
    enable = true;
    internalInterfaces = [ "incusbr1" ];
    externalInterface = "tun0";
  };

  virtualisation.incus.enable = true;
  # networking.nftables.enable est déclaré dans system/firewall.nix

  # DNS over TLS: FDN resolvers first (ns0/ns1.fdn.fr), Cloudflare as
  # fallback. The "IP#hostname" syntax enables TLS certificate verification
  # (SNI + hostname check) on port 853.
  services.resolved = {
    enable = true;
    settings.Resolve = {
      DNS = [
        "80.67.169.12#ns0.fdn.fr"
        "80.67.169.40#ns1.fdn.fr"
        "[2001:910:800::12]#ns0.fdn.fr"
        "[2001:910:800::40]#ns1.fdn.fr"
      ];
      FallbackDNS = [
        "1.1.1.1#cloudflare-dns.com"
        "1.0.0.1#cloudflare-dns.com"
      ];
      DNSOverTLS = "yes";
      # FDN and Cloudflare both do DNSSEC, but allow downgrade so a
      # non-DNSSEC path (e.g. Tailscale MagicDNS for *.ts.net) still resolves.
      DNSSEC = "allow-downgrade";
      Cache = "yes";
    };
  };

  time.timeZone = "Europe/Paris";

  i18n.defaultLocale = "en_US.UTF-8";

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "fr_FR.UTF-8";
    LC_IDENTIFICATION = "fr_FR.UTF-8";
    LC_MEASUREMENT = "fr_FR.UTF-8";
    LC_MONETARY = "fr_FR.UTF-8";
    LC_NAME = "fr_FR.UTF-8";
    LC_NUMERIC = "fr_FR.UTF-8";
    LC_PAPER = "fr_FR.UTF-8";
    LC_TELEPHONE = "fr_FR.UTF-8";
    LC_TIME = "fr_FR.UTF-8";
  };

  # Configure keymap in X11
  services.xserver.xkb = {
    layout = "us";
    variant = "intl";
  };

  console.keyMap = "us-acentos";

  users.users.vlp = {
    isNormalUser = true;
    description = "vlp";
    extraGroups = [ "networkmanager" "wheel" "incus-admin" "libvirtd" ];
    packages = with pkgs; [ ];
    openssh.authorizedKeys.keys = [ "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMlXpy4JAK6MQ6JOz/nGRblIYU6CO1PapIgL0SsFRk1C cardno:<REDACTED>" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPLkYoFiIkOdrM5xyeBPXTm7rctXY6OIfj72HV0M9B3v vlp@laptop" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMeZmfJWJaN1lgBWOvD2l/pOQLpNvTflIotJnGeyND+d vlp@maison" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM3c7kTk1xKn4Lael3hUhPddUOeCc7e4iYBA6k32BHvQ vlp@gateway-azul" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKZkKbJKyVDNdbwNiVC9mb87ACxWJrm5ZxLjysdiLVEo vlp@vlaptop" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAID8tl4ACfbuY+gY33fBKAu/V9UbXZVXIYSdHDNRLOjQv (none)" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBPQ5fvwLItahdBiHWbQOm7J97PzlZ5QweNk3/m0Weu+ root@maison" ];
  };

  age.identityPaths = [ "/root/.ssh/id_ed25519" ];

  nixpkgs.config.allowUnfree = true;

  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    # Optimise le store à chaque build (hardlinks) — utile sur un serveur
    # qui rebuild souvent
    auto-optimise-store = true;
    # Moins de bruit dans les logs de rebuild (le tree git est souvent dirty)
    warn-dirty = false;
  };

  # GC automatique du store : NixOS ne l'active pas par défaut. Sans ça, chaque
  # `fr` empile des générations et le disque finit par remplir.
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  environment.systemPackages = with pkgs; [
    vim
    cryptsetup
    wget
    git
    tig
    msmtp
    tmux
    openssh
    openvpn
    gnupg
    jq
    incus
    bind
    ncdu
    btop
    lynx
    autossh
    lsof
    pciutils
    usbutils
    home-assistant
    mosquitto
    uv
  ];

  services.openssh = {
    enable = true;
    ports = [ 1337 ];
    settings = {
      PasswordAuthentication = false;
      # Pas d'auth interactive PAM non plus (fail2ban couvre le port 1337)
      KbdInteractiveAuthentication = false;
      # Seul vlp a des clés autorisées ; aucun besoin de login root en SSH
      # (agenix lit /root/.ssh/id_ed25519 en local, pas via SSH)
      PermitRootLogin = "no";
    };
  };

  hardware.bluetooth = {
    enable = true;
    powerOnBoot = false;
  };

  # Intel UHD 16EU iGPU: VA-API decoding + OpenVINO inference for Frigate
  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      intel-media-driver # iHD VA-API driver for Gen 8+ / Xe iGPUs
      intel-compute-runtime # OpenCL/OpenVINO compute runtime
      vpl-gpu-rt # Intel Video Processing Library runtime
    ];
  };

  services.tailscale = {
    enable = true;
    useRoutingFeatures = "client";
  };


  system.stateVersion = "25.05"; # Did you read the comment?

}
