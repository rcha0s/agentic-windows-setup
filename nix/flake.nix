{
  description = "agentic-windows-setup — standalone Home Manager for WSL2 Ubuntu";

  # Parallel to the upstream macOS flake.nix, but with the nix-darwin/system
  # layer removed: on Windows the system layer is the host (winget DSC), so this
  # flake only builds the *user* (Home Manager) layer, standalone, for
  # x86_64-linux inside WSL2.

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, home-manager, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      homeConfigurations."risawe" = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [ ./home.nix ];
      };
    };
}
