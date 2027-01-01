{
  description = "Lyren development environment for the Nostr relay";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    lyren-src = {
      url = "https://github.com/ubugeeei-prod/lyren/archive/refs/heads/main.tar.gz";
      flake = false;
    };
  };

  outputs =
    { nixpkgs, lyren-src, ... }:
    let
      systems = [
        "aarch64-darwin"
        "x86_64-linux"
      ];
      eachSystem = nixpkgs.lib.genAttrs systems;
      packagesFor = system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          lyren = pkgs.callPackage "${lyren-src}/package.nix" { };
        };
    in
    {
      packages = eachSystem (system: {
        default = (packagesFor system).lyren;
      });

      devShells = eachSystem (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShellNoCC {
            packages = [
              (packagesFor system).lyren
              pkgs.openssl
              pkgs.xxd
            ] ++ pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.util-linux ];
          };
        }
      );
    };
}
