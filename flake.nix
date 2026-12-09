{
  description = "Magnitude inference engine for NixOS: package and system service";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs = {
    self,
    nixpkgs,
  }: let
    system = "x86_64-linux";
    pkgs = import nixpkgs {
      inherit system;
      config.allowUnfree = true; # bundled NVRTC runtime
    };
  in {
    packages.${system} = rec {
      magnitude = pkgs.callPackage ./package.nix {};
      default = magnitude;
    };

    overlays.default = final: _prev: {
      magnitude = final.callPackage ./package.nix {};
    };

    nixosModules.default = import ./module.nix self;

    formatter.${system} = pkgs.alejandra;
  };
}
