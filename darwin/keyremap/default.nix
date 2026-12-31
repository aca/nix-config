# Home Manager module. Caps Lock acts as Control in terminals and editors, Command elsewhere.
{ pkgs, ... }:
let
  keyremap = pkgs.runCommandCC "keyremap" { } ''
    $CC -Os -Wall -Wextra -fobjc-arc -framework AppKit -framework IOKit ${./keyremap.m} -o "$out"
  '';
in
{
  launchd.agents.keyremap = {
    enable = true;
    config = {
      Label = "org.nixos.keyremap";
      ProgramArguments = [ "${keyremap}" ];
      LimitLoadToSessionType = "Aqua";
      ProcessType = "Interactive";
      KeepAlive = true;
    };
  };
}
