{ pkgs, lib, ... }:
{
  i18n.inputMethod = {
    type = "kime";
    enable = true;
    package = lib.mkForce pkgs.kime-nightly;
  };

  i18n.inputMethod.kime.daemonModules = [
    "Xim"
    "Wayland"
    "Indicator"
  ];

  # single source of kime config (/etc/xdg/kime/config.yaml); do not add
  # ~/.config/kime/config.yaml, it replaces this file entirely.
  # hotkeys replace kime defaults: no Math/Emoji/Hanja-on-ControlR modes,
  # they swallow Backspace while active. ControlR is the physical right ctrl
  # (kime reads keycodes, ignores xkb ctrl:swap_rwin_rctl).
  i18n.inputMethod.kime.extraConfig = ''
    engine:
      global_category_state: true
      global_hotkeys:
        Super-Space:
          behavior: !Toggle
          - Hangul
          - Latin
          result: Consume
        Hangul:
          behavior: !Toggle
          - Hangul
          - Latin
          result: Consume
        AltR:
          behavior: !Toggle
          - Hangul
          - Latin
          result: Consume
      category_hotkeys:
        Hangul: {}
      mode_hotkeys: {}
  '';
}
