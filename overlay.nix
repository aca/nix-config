{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) system;
  # legacyPackages disallows unfree packages such as Vivaldi and Chrome.
  unstable = import inputs.nixpkgs-unstable {
    inherit system;
    config.allowUnfree = true;
  };
in
{
  nixpkgs.config = {
    allowUnfree = true;
    permittedInsecurePackages = [ "olm-3.2.16" ];
  };

  nixpkgs.overlays = [
    inputs.nur.overlays.default
    (import ./overlays/agents.nix { inherit inputs lib system; })
    (import ./overlays/tmux.nix { inherit inputs; })
    (import ./overlays/packages.nix { inherit inputs system; })

    inputs.ffmpeg-bin.overlays.default
    inputs.android-nixpkgs.overlays.default
    inputs.elvish.overlays.default
    inputs.agenix.overlays.default
    inputs.nix-cachyos-kernel.overlays.pinned

    (import ./overlays/unstable.nix { inherit unstable; })
  ];

  # shq and other aca/* flakes publish CI builds here.
  nix.settings.substituters = [ "https://kata.cachix.org" ];
  nix.settings.trusted-public-keys = [
    "kata.cachix.org-1:l3Qa7glGu6EVSEYAoH7tqWXacHx7ghhYUbBGPucxmm8="
  ];
}
