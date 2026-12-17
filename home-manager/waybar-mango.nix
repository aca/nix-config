{ ... }:
{
  # waybar for mango: bottom, hidden unless Super is held (nixos/desktop/mango.nix
  # installs waybar + waybar-super-hold, mango-config.conf exec-once starts
  # them; the user needs the "input" group for waybar-super-hold)
  programs.waybar = {
    enable = true;
    settings.mainBar = {
      layer = "top";
      position = "bottom";
      height = 32;
      exclusive = false; # overlay on top of windows instead of reserving space
      start_hidden = true;
      on-sigusr1 = "SHOW";
      on-sigusr2 = "HIDE";
      modules-left = [
        "dwl/tags"
        "dwl/window#layout"
        "dwl/window"
      ];
      modules-center = [ ];
      modules-right = [
        "tray"
        "cpu"
        "memory"
        "pulseaudio"
        "clock"
      ];
      "dwl/tags".num-tags = 9;
      "dwl/window#layout" = {
        format = "{layout}";
        tooltip = false;
        rewrite = {
          "^T$" = "[tile] ";
          "^S$" = "[scroller] ";
          "^G$" = "[grid] ";
          "^M$" = "[monocle] ";
          "^K$" = "[deck] ";
          "^CT$" = "[center_tile] ";
          "^RT$" = "[right_tile] ";
          "^VS$" = "[vertical_scroller] ";
          "^VT$" = "[vertical_tile] ";
          "^VG$" = "[vertical_grid] ";
          "^VK$" = "[vertical_deck] ";
          "^TG$" = "[tgmix] ";
        };
      };
      cpu.format = " {usage}%";
      memory.format = " {percentage}%";
      pulseaudio = {
        format = "{icon} {volume}%";
        format-muted = "󰝟 {volume}%";
        format-icons.default = [
          "󰕿"
          "󰕾"
        ];
        on-click = "pactl set-sink-mute @DEFAULT_SINK@ toggle";
        on-scroll-up = "pactl set-sink-volume @DEFAULT_SINK@ +5%";
        on-scroll-down = "pactl set-sink-volume @DEFAULT_SINK@ -5%";
      };
      clock.format = " {:%b %d %a  %H:%M}";
      tray = {
        icon-size = 20;
        spacing = 8;
      };
    };
  };
}
