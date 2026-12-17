{ pkgs, ... }:
let
  tmux-remote = pkgs.tmuxPlugins.mkTmuxPlugin {
    pluginName = "tmux-remote";
    version = "unstable";
    src = ../pkgs/tmux/tmux-remote;
  };
in
{
  # Deduplicate direct imports and legacy symlink paths.
  key = ./tmux.nix;
  environment.systemPackages = [
    pkgs.tmux-xpanes
  ];

  environment.etc."tmux.conf".text = builtins.readFile ../pkgs/tmux/tmux.conf + ''
    # run-shell ${tmux-remote}/share/tmux-plugins/tmux-remote/remote.tmux
  '';
}
