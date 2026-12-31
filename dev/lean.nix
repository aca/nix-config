{ pkgs, ... }:
{
  environment.systemPackages = [ pkgs.lean4 ];
}
