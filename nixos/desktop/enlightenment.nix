{ pkgs, ... }:
{
  imports = [ ./xrdp.nix ];
  services.xserver.enable = true;
  environment.enlightenment.excludePackages = [
    pkgs.enlightenment.ecrire
    pkgs.enlightenment.ephoto
    pkgs.enlightenment.evisum
    pkgs.enlightenment.rage
    pkgs.enlightenment.terminology
  ];

  fonts.packages = with pkgs; [
    cm_unicode
    noto-fonts-cjk-sans
    ibm-plex
  ];
}
