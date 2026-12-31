# Standalone Home Manager may omit osConfig.
{
  osConfig ? null,
  ...
}:
{
  # nix-managed ~/.config/mango/config.conf (tsvm has its own copy with
  # host-specific extras in tsvm.home-manager.nix)
  xdg.configFile."mango/config.conf" = {
    text =
      builtins.readFile ./mango-config.conf
      + (
        if osConfig != null && osConfig.networking.hostName == "edge" then
          ''
            # edge: caps->ctrl, swap lalt<->lwin (last xkb_rules_options wins)
            xkb_rules_options=ctrl:swap_rwin_rctl,ctrl:nocaps,altwin:swap_lalt_lwin
          ''
        else
          ""
      );
    force = true;
  };
}
