{ pkgs, ... }: {
  programs.urxvt = {
    enable = true;

    # Keep the emoji-capable unwrapped build, but wrap it so the font-size
    # perl extension is available (urxvt has no native dynamic font resize).
    package = pkgs.rxvt-unicode.override {
      rxvt-unicode-unwrapped = pkgs.rxvt-unicode-unwrapped-emoji;
      configure = { availablePlugins, ... }: {
        plugins = [ availablePlugins.font-size ];
      };
    };

    fonts = [
      "xft:IosevkaTermSlab Nerd Font Mono:size=12"
      "xft:IBM Plex Sans KR:size=12"
    ];

    scroll.bar.enable = false;

    # Ctrl+= : bigger, Ctrl+- : smaller (font-size extension).
    keybindings = {
      "C-equal" = "font-size:increase";
      "C-minus" = "font-size:decrease";
    };

    extraConfig = {
      "perl-ext-common" = "default,font-size";
      "font-size.step" = 2;

      # Dark theme, matching alacritty (black bg, #c1c1c1 fg).
      "background" = "#000000";
      "foreground" = "#c1c1c1";
      "cursorColor" = "#c1c1c1";
    };
  };
}
