{
  description = "Lyren development environment for the Nostr relay";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    lyren-src = {
      url = "https://github.com/lyren-lang/lyren/archive/09c23076803c4391a82b5491a215be90f02e3a302fa26ec06c8f63873253b0b9.tar.gz";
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
            ] ++ pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.util-linux ];
          };
        }
      );
    };
}
