{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    datagrip
  ];
}
