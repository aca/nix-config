# Common Home Manager settings for macOS. The system side is mac.nix.
# Needs this flake's inputs, and nix-config itself, as extraSpecialArgs.inputs.
{
  pkgs,
  lib,
  inputs,
  ...
}:
let
  # Modules shared with the NixOS hosts, which install these system-wide.
  devTools = import ../dev/default.nix { inherit pkgs inputs; };
  scripts = import ../pkgs/scripts.nix { inherit pkgs lib; };
in
{
  imports = [
    ./keyremap
    ./bspm
    ../home-manager/default.nix
    ../home-manager/vivaldi.nix
    ../home-manager/gitconfig.nix
    ../pkgs/alacritty/home.alacritty.nix
  ];

  programs.git.enable = true;

  home.packages =
    devTools.environment.systemPackages
    ++ scripts.environment.systemPackages
    ++ (with pkgs; [
      neovim-nightly
      alacritty
      nerd-fonts.iosevka-term-slab # The font in alacritty.toml.
      ibm-plex # Hangul fallback.
      zterm
      mpv
      claude-code
      codex
      pi
      go
      nodejs
      typescript
      glances
      pstree
      inputs.entish.packages.${pkgs.stdenv.hostPlatform.system}.default
      inputs.nix-config.packages.${pkgs.stdenv.hostPlatform.system}.rs-gopls
    ]);
}
