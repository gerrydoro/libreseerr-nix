# Libreseerr – book request management for Readarr and LazyLibrarian.
# Flake: the server package (native Nix build, no Docker/Podman) and the
# NixOS module (services.libreseerr).
#
#   nix run github:gerrydoro/libreseerr-nix            # build the package
#   nixos-rebuild switch --flake .#ASUS                # with the module below
#
# configuration.nix:
#   inputs.libreseerr.url = "github:gerrydoro/libreseerr-nix";
#   modules = [
#     inputs.libreseerr.nixosModules.default
#     {
#       services.libreseerr = {
#         enable = true;
#       };
#     }
#   ];
{
  description = "Libreseerr – self-hosted book request manager (native Nix build)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems f;
      pkgsFor = system: import nixpkgs { inherit system; };
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
        in
        {
          default = pkgs.callPackage ./package.nix { };
        }
      );

      overlays.default = final: prev: {
        libreseerr = final.callPackage ./package.nix { };
      };

      nixosModules = {
        default = ./nixos-module.nix;
        libreseerr = ./nixos-module.nix;
      };
    };
}
