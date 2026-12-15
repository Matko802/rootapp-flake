{
  description = "Root messaging platform from the official AppImage";
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";
  };
  outputs =
    { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAllSystems (pkgs: rec {
        rootapp = pkgs.callPackage ./package.nix { };
        default = rootapp;
      });

      apps = forAllSystems (pkgs: {
        update = {
          type = "app";
          program = "${pkgs.writeShellApplication {
            name = "rootapp-update";
            runtimeInputs = with pkgs; [
              bash
              coreutils
              curl
              p7zip
              python3
            ];
            text = ''
              exec ${./scripts/update.sh} "$@"
            '';
          }}/bin/rootapp-update";
        };
      });

      overlays.default = final: _prev: {
        rootapp = final.callPackage ./package.nix { };
      };
    };
}
