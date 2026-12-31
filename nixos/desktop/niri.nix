{ pkgs, ... }:
{
  # portals, session package, gnome-keyring are handled by the module
  # https://github.com/YaLTeR/niri/wiki/Important-Software
  programs.niri.enable = true;

  # config: ~/.config/niri/config.kdl is a symlink to pkgs/niri-config.kdl (live-reloads on edit)

  environment.systemPackages = with pkgs; [
    xwayland-satellite # X11 app support (niri has no built-in xwayland)
  ];
}
