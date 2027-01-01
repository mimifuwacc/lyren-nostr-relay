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
          cryptoVerifier = pkgs.stdenv.mkDerivation {
            pname = "nostr-crypto-verify";
            version = "1.0.0";
            dontUnpack = true;
            nativeBuildInputs = [ pkgs.pkg-config ];
            buildInputs = [ pkgs.secp256k1 ];
            buildPhase = ''
              $CC -O2 ${./crypto_verify.c} -o nostr-crypto-verify \
                $(pkg-config --cflags --libs libsecp256k1)
            '';
            installPhase = ''
              mkdir -p $out/bin
              cp nostr-crypto-verify $out/bin/
            '';
          };
        in
        {
          lyren = pkgs.callPackage "${lyren-src}/package.nix" { };
          cryptoVerifier = cryptoVerifier;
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
              (packagesFor system).cryptoVerifier
              pkgs.openssl
              pkgs.xxd
            ] ++ pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.util-linux ];
          };
        }
      );
    };
}
