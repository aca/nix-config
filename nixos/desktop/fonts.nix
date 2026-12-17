{ pkgs, ... }:
{
  fonts.enableDefaultPackages = true;

  fonts.fontconfig = {
    defaultFonts = {
      serif = [
        "NanumGothic"
        "Noto Sans Mono"
      ];
      sansSerif = [
        "NanumGothic"
        "Noto Sans Mono"
      ];
      monospace = [
        "NanumGothicCoding"
        "Noto Sans Mono"
      ];
    };
  };

  fonts.packages = with pkgs; [
    cm_unicode
    noto-fonts
    noto-fonts-cjk-sans
    # noto-fonts-emoji
    nerd-fonts.iosevka-term-slab
    nanum
    source-code-pro
    iosevka-bin
    ibm-plex
    aporetic-bin

    zilla-slab
    roboto-slab
  ];
}
