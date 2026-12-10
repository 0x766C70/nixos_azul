{ config, lib, pkgs, ... }:

{
  # Let Home Manager install and manage itself.
  programs.home-manager.enable = true;

  home.username = "vlp";
  home.homeDirectory = "/home/vlp";

  # Packages that should be installed to the user profile.
  home.packages = with pkgs; [
    mistral-vibe
  ];

  # Mistral-vibe agent profile for the automated pentest-report workflow
  # (see system/pentest.nix: pentest-analyze.service). The file lives in
  # the repo so the workflow stays reproducible with the rest of the
  # host - edit vibe/agents/pentest-pr.toml, never ~/.vibe/agents
  # (force makes a switch overwrite local edits).
  home.file.pentestPrAgent = {
    target = ".vibe/agents/pentest-pr.toml";
    source = ./vibe/agents/pentest-pr.toml;
    force = true;
  };

  # gpg-agent (launched by system/pentest.nix's pentest-analyze wrapper)
  # refuses to start without its homedir; gpg also requires 0700.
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
      # Append to the history file instead of overwriting it on exit
      shopt -s histappend
      export HISTCONTROL=ignoredups:ignorespace
    '';

    shellAliases = {
      # Rebuild the system from this flake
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
