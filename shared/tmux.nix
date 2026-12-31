{ pkgs, ... }:
{
  # Deduplicate direct imports and legacy symlink paths.
  key = ./tmux.nix;
  environment.systemPackages = [
    pkgs.tmux
    pkgs.tmux-xpanes
  ];

  environment.etc."tmux.conf".text = builtins.readFile ../pkgs/tmux/tmux.conf;
}
