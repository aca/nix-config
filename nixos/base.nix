{ pkgs, lib, ... }:
{
  networking.hosts."100.127.31.30" = [ "git.internal" ];

  environment.enableAllTerminfo = true;

  i18n.defaultLocale = "en_US.UTF-8";
  time.timeZone = "Asia/Seoul";

  # source secret env globally
  environment.extraInit = ''
    set -o allexport
    if [ -f "/run/agenix/env" ]; then
      source "/run/agenix/env"
    fi
    set +o allexport
  '';

  nixpkgs.config.permittedInsecurePackages = [
    "olm-3.2.16"
  ];

  services.openssh.enable = true;

  programs.git = {
    enable = true;
    config = {
      core = {
        sharedrepository = 1;
      };
      init = {
        defaultBranch = "main";
      };
      http = {
        receivepack = true;
      };
      safe = {
        directory = "*";
      };
      pull = {
        ff = "only";
      };
    };
  };

  security.sudo.wheelNeedsPassword = false;

  imports = [
    ../shared/env.nix
    ../shared/ssh.nix
    ../shared/scripts.nix
    ../shared/tmux.nix
  ];

  # Disable wait online as it's causing trouble at rebuild
  # See: https://github.com/NixOS/nixpkgs/issues/180175
  systemd.services.NetworkManager-wait-online.enable = lib.mkForce false;
  systemd.services.systemd-networkd-wait-online.enable = lib.mkForce false;

  environment.systemPackages = [
    pkgs.psmisc
  ];
}
