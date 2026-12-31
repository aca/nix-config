{ pkgs, ... }:
{
  fonts.enableDefaultPackages = true;

  fonts.fontconfig = {
    # Hangul fallback for apps that name IosevkaTermSlab directly.
    localConf = ''
      <?xml version="1.0"?>
      <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
      <fontconfig>
        <match target="pattern">
          <test name="family" compare="contains"><string>IosevkaTermSlab</string></test>
          <edit name="family" mode="append" binding="same"><string>IBM Plex Sans KR</string></edit>
        </match>
      </fontconfig>
    '';
    defaultFonts = {
      serif = [
        "IBM Plex Sans KR"
        "Noto Sans Mono"
      ];
      sansSerif = [
        "IBM Plex Sans KR"
        "Noto Sans Mono"
      ];
      monospace = [
        "IosevkaTermSlab Nerd Font"
        "IBM Plex Sans KR"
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
