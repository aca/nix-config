{ pkgs, ... }:
{
  programs.i3lock.enable = true;

  services.xserver = {
    enable = true;

    displayManager.startx.enable = true;

    windowManager.i3 = {
      configFile = ../../pkgs/i3config;
      enable = true;
      extraPackages = with pkgs; [
        rofi
        dunst
        i3status # gives you the default i3 status bar
        maim
        i3blocks # if you are planning on using i3blocks over i3status
        xdotool
        arandr
        xsel
      ];
    };
  };
}
