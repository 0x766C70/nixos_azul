# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ config, pkgs, ... }:

{
  imports =
    [ # Include the results of the hardware scan.
      ./hardware-configuration.nix
      ./services/msmtp.nix
    ];

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  networking = {
    hostName = "azul"; 
    networkmanager.enable = true;
    #nameservers = [ "185.233.100.100" "185.233.100.101"];
    firewall.enable = false;
    firewall.checkReversePath = "loose";

    interfaces = {
      eno1.ipv4.addresses = [{
        address = "192.168.1.163";
        prefixLength = 24;
      }];
    };
    defaultGateway = {
      address = "192.168.1.1.";
      interface = "eno1";
    };
  };
   networking.nat = {
     enable = true;
     internalInterfaces = [ "incusbr1" ];
     externalInterface = "tun0";
     forwardPorts = [
       {
         sourcePort = 8022; #home-assistance
         proto = "tcp";
         destination = "192.168.101.51:22";
       }
     ];
  }; 
  
  virtualisation.incus.enable = true;
  networking.nftables.enable = true; 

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
    extraGroups = [ "networkmanager" "wheel" "incus-admin" "libvirtd"];
    packages = with pkgs; [];
    openssh.authorizedKeys.keys = [ "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMlXpy4JAK6MQ6JOz/nGRblIYU6CO1PapIgL0SsFRk1C cardno:11_514_955" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPLkYoFiIkOdrM5xyeBPXTm7rctXY6OIfj72HV0M9B3v vlp@laptop" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMeZmfJWJaN1lgBWOvD2l/pOQLpNvTflIotJnGeyND+d vlp@maison" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM3c7kTk1xKn4Lael3hUhPddUOeCc7e4iYBA6k32BHvQ vlp@gateway-azul" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKZkKbJKyVDNdbwNiVC9mb87ACxWJrm5ZxLjysdiLVEo vlp@vlaptop" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAID8tl4ACfbuY+gY33fBKAu/V9UbXZVXIYSdHDNRLOjQv (none)" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBPQ5fvwLItahdBiHWbQOm7J97PzlZ5QweNk3/m0Weu+ root@maison" ];
  };

  nixpkgs.config.allowUnfree = true;
 
  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  environment.systemPackages = with pkgs; [
    vim
    cryptsetup
    wget
    git
    msmtp
    tmux
    openssh
    openvpn
    gnupg
    jq
    incus
    bind
    caddy
    qemu_kvm         # QEMU with KVM support
    virt-manager     # GUI for VM management
    libvirt          # libvirt client tools
    bridge-utils     # Network bridge utilities
    btop
    lynx
    autossh
    lsof
    home-assistant
  ];

    systemd.timers."my_ip" = {
    wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar="*-*-* 3:30:00";
        Unit = "my_ip.service";
      };
  };

  systemd.services."my_ip" = {
    script = ''
      ${pkgs.curl}/bin/curl https://api.ipify.org\?format\=json 2> /dev/null | ${pkgs.jq}/bin/jq -r '"Subject: azul ip\nazul ip:\(.ip)"' | ${pkgs.msmtp}/bin/msmtp thomas@criscione.fr
    '';
    serviceConfig = {
      Type = "oneshot";
      User = "root";
    };
  };

  services.caddy = {
  	enable = true;
  	virtualHosts."ha.vlp.fdn.fr".extraConfig = ''
    		reverse_proxy 172.30.32.1:8123
  	'';
  };

  services.openssh = {
    enable = true;
    ports = [ 1337 ];
    settings = {
      PasswordAuthentication = false;
    };
  };  


  services.tailscale = {
    enable = true;
    useRoutingFeatures = "client";
  };


  system.stateVersion = "25.05"; # Did you read the comment?

}
