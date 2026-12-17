{ pkgs, ... }:
{
  services.xrdp.enable = true;
  services.xrdp.openFirewall = true;
  services.xrdp.defaultWindowManager = "/run/current-system/sw/bin/enlightenment_start";
  environment.enlightenment.excludePackages = [
    pkgs.enlightenment.econnman
  ];

  services.xserver.desktopManager.enlightenment.enable = true;
}
