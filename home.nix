{ config, lib, pkgs, ... }:

{
  # ── home-manager ──
  programs.home-manager.enable = true;

  home.username = "vlp";
  home.homeDirectory = "/home/vlp";

  # ── packages ──
  home.packages = with pkgs; [
    mistral-vibe
  ];

  # ── profil agent pentest-pr ──
  home.file.pentestPrAgent = {
    target = ".vibe/agents/pentest-pr.toml";
    source = ./vibe/agents/pentest-pr.toml;
    force = true;
  };

  # ── ~/.gnupg (0700) ──
  home.activation.gnupgDir = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "$HOME/.gnupg"
    chmod 0700 "$HOME/.gnupg"
  '';

  programs.bash = {
    enable = true;
    enableCompletion = true;
    historySize = 10000;
    historyFileSize = 20000;
    bashrcExtra = ''
      export PATH="$PATH:$HOME/bin:$HOME/.local/bin:$HOME/go/bin"
      shopt -s histappend
      export HISTCONTROL=ignoredups:ignorespace
    '';

    shellAliases = {
      # ── rebuild ──
      fr = "sudo nixos-rebuild switch --flake /home/vlp/nixos_azul";
      ll = "ls -alF";
      la = "ls -A";
      l = "ls -CF";
      ".." = "cd ..";
      "..." = "cd ../..";
      grep = "grep --color=auto";
    };
  };

  home.stateVersion = "26.05";
}
