{
  pkgs ? import <nixpkgs> { },
}:
pkgs.buildGoModule {
  name = "qbt";
  version = "0.1";
  subPackages = [ "cmd/qbt" ];
  vendorHash = "sha256-PFI5pcwLdE/OBElwV8tm/ganH3/PI6/mCSKn6MKvIgg=";
  src = pkgs.fetchFromGitHub {
    owner = "aca";
    repo = "qbittorrent-cli";
    rev = "f05caeb4c3dab4ccd60f184a53799e565be1c487";
    hash = "sha256-jfPG2golNccq9BGqU37d6zICBUcaOy5HlVMHJwZGNqA=";
  };
}
