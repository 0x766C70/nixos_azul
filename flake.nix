{
  description = "NixOS configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    mistral-vibe = {
      url = "github:mistralai/mistral-vibe";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agenix.url = "github:ryantm/agenix";
    # Second nixpkgs, only to pull vaultwarden >= 1.37 (Bitwarden clients
    # 2026.x need it, see services/vaultwarden.nix). Same approach as
    # nixos_maison.
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = inputs@{ nixpkgs, home-manager, agenix, mistral-vibe, ... }: {
    nixosConfigurations = {
      azul = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = { inherit inputs; };
        modules = [
          ./configuration.nix
          agenix.nixosModules.default
          {
            environment.systemPackages = [ agenix.packages.x86_64-linux.default ];
          }
          home-manager.nixosModules.home-manager
          {
           nixpkgs.overlays = [
                (_: prev: {
                  # pkgs.system is a deprecated alias in nixpkgs 26.05;
                  # stdenv.hostPlatform.system is the supported spelling.
                  mistral-vibe = mistral-vibe.packages.${prev.stdenv.hostPlatform.system}.default;
                })
            ];
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.vlp = import ./home.nix;
          }
        ];
      };
    };
  };
}


