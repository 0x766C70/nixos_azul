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
      ./system/caddy.nix
      ./system/firewall.nix
      ./system/timers.nix
    ];

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  networking = {
    hostName = "azul";
    networkmanager.enable = true;
    nameservers = [ "1.1.1.1" ];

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
        destination = "192.168.101.20:8123";
        proto = "tcp";
        sourcePort = 8132;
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
    extraGroups = [ "networkmanager" "wheel" "incus-admin" "libvirtd" ];
    packages = with pkgs; [ ];
    openssh.authorizedKeys.keys = [ "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMlXpy4JAK6MQ6JOz/nGRblIYU6CO1PapIgL0SsFRk1C cardno:11_514_955" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPLkYoFiIkOdrM5xyeBPXTm7rctXY6OIfj72HV0M9B3v vlp@laptop" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMeZmfJWJaN1lgBWOvD2l/pOQLpNvTflIotJnGeyND+d vlp@maison" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM3c7kTk1xKn4Lael3hUhPddUOeCc7e4iYBA6k32BHvQ vlp@gateway-azul" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKZkKbJKyVDNdbwNiVC9mb87ACxWJrm5ZxLjysdiLVEo vlp@vlaptop" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAID8tl4ACfbuY+gY33fBKAu/V9UbXZVXIYSdHDNRLOjQv (none)" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBPQ5fvwLItahdBiHWbQOm7J97PzlZ5QweNk3/m0Weu+ root@maison" ];
  };

  age.identityPaths = [ "/root/.ssh/id_ed25519" ];

  nixpkgs.config.allowUnfree = true;

  nix.settings.experimental-features = [ "nix-command" "flakes" ];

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
    caddy
    ncdu
    btop
    lynx
    autossh
    lsof
    pciutils
    usbutils
    home-assistant
    mosquitto
  ];

  services.openssh = {
    enable = true;
    ports = [ 1337 ];
    settings = {
      PasswordAuthentication = false;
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
      intel-media-driver    # iHD VA-API driver for Gen 8+ / Xe iGPUs
      intel-compute-runtime # OpenCL/OpenVINO compute runtime
      vpl-gpu-rt            # Intel Video Processing Library runtime
    ];
  };

  services.tailscale = {
    enable = true;
    useRoutingFeatures = "client";
  };


  system.stateVersion = "25.05"; # Did you read the comment?

}
