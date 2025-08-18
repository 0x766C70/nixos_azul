{ config, pkgs, ... }:

{
  home.username = "vlp";
  home.homeDirectory = "/home/vlp";

  # Packages that should be installed to the user profile.
  home.packages = with pkgs; [

  ];

  programs.bash = {
    enable = true;
    enableCompletion = true;
    # TODO add your custom bashrc here
    bashrcExtra = ''
      export PATH="$PATH:$HOME/bin:$HOME/.local/bin:$HOME/go/bin"
    '';

    # set some aliases, feel free to add more or remove some
    shellAliases = {
      fr = "sudo nixos-rebuild switch --flake /home/vlp/nixos_azul";
    };
  };

  home.stateVersion = "25.05";
}
