{
  config,
  lib,
  osConfig ? null,
  ...
}:
let
  # Use the target host even when evaluating remotely or in a pure flake.
  hostname = osConfig.networking.hostName or "";
  hostConfig = ./. + "/config-${hostname}";
in
{
  home.file."${config.xdg.configHome}/sway/config".text =
    builtins.readFile ./config
    + lib.optionalString (hostname != "" && builtins.pathExists hostConfig) (
      builtins.readFile hostConfig
    );
  home.file."${config.xdg.configHome}/sway/env".text = builtins.readFile ./env;
}
