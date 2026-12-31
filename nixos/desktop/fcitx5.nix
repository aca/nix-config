{ pkgs, ... }:
{
  i18n.inputMethod = {
    type = "fcitx5";
    enable = true;
    # wayland (mango): don't set GTK/QT_IM_MODULE, use the wayland IM protocol
    # only -- both paths active causes duplicated key input. X11 (i3) keeps
    # working via XMODIFIERS.
    fcitx5.waylandFrontend = true;
    fcitx5.addons = with pkgs; [
      fcitx5-mozc
      fcitx5-gtk
      fcitx5-hangul
    ];
  };
}
