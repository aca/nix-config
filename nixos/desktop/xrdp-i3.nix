{ config, pkgs, ... }:
let
  # Sends magnet links and .torrent files to the qbittorrent-nox WebUI.
  # Requires "Bypass authentication for clients on localhost" in its WebUI
  # settings.
  magnet-open = pkgs.writeShellScriptBin "magnet-open" ''
    case "$1" in
      magnet:*)
        exec ${pkgs.curl}/bin/curl -sf -F "urls=$1" http://localhost:8080/api/v2/torrents/add
        ;;
      *)
        # xdg-open may pass a percent-encoded file:// URI instead of a path
        f=''${1#file://}
        f=$(printf '%b' "''${f//%/\\x}")
        exec ${pkgs.curl}/bin/curl -sf -F "torrents=@$f" http://localhost:8080/api/v2/torrents/add
        ;;
    esac
  '';

  magnet-open-desktop = pkgs.makeDesktopItem {
    name = "magnet-open";
    desktopName = "qbittorrent-nox WebUI";
    exec = "${magnet-open}/bin/magnet-open %u";
    mimeTypes = [
      "x-scheme-handler/magnet"
      "application/x-bittorrent"
    ];
    noDisplay = true;
  };

  # xrdp sessions use the shared desktop i3config plus chromium on startup.
  # `chromium` is resolved via PATH so the host's wrapped package (oci.a1.nix)
  # is used instead of plain pkgs.chromium.
  # nice: on 1-core hosts chromium must not starve Xorg/xrdp (input handling
  # and screen encoding), or the session feels laggy whenever a page renders.
  xrdp-i3config = pkgs.writeText "i3config-xrdp" ''
    ${builtins.readFile ../../pkgs/i3config}
    exec --no-startup-id nice -n 10 chromium
  '';
in
{
  xdg.mime.defaultApplications = {
    "x-scheme-handler/magnet" = "magnet-open.desktop";
    "application/x-bittorrent" = "magnet-open.desktop";
  };

  # xrdp starts its own Xorg (path baked into sesman.ini) and runs
  # defaultWindowManager directly, so no display manager / services.xserver
  # is needed here.
  services.xrdp.openFirewall = true;
  services.xrdp.enable = true;
  services.xrdp.defaultWindowManager = "${pkgs.i3}/bin/i3 -c ${xrdp-i3config}";

  # tailscale already encrypts the link and these boxes have few slow cores:
  # disable RDP-level encryption and cap sessions at 16bpp.
  # Sessions must never blank/lock/sleep: start Xorg with the screensaver
  # off (-s 0) and DPMS disabled (-dpms) so this holds regardless of what
  # the window manager does. sesman defaults already keep sessions alive
  # (KillDisconnected=false, IdleTimeLimit=0).
  services.xrdp.extraConfDirCommands = ''
    substituteInPlace $out/xrdp.ini \
      --replace-fail crypt_level=high crypt_level=none \
      --replace-fail max_bpp=32 max_bpp=16
    sed -i '/^param=-noreset$/a param=-s\nparam=0\nparam=-dpms' $out/sesman.ini
  '';

  # No suspend/hibernate on these hosts.
  systemd.targets = {
    sleep.enable = false;
    suspend.enable = false;
    hibernate.enable = false;
    hybrid-sleep.enable = false;
  };

  # Start rok's xrdp session at boot so i3 + chromium are already running
  # before the first RDP connection. sesman then rejoins the RDP client to
  # this session; Policy=Default matches on <user, bpp>, so -b must equal the
  # bpp the client actually gets (max_bpp=16 above / remmina colordepth=16).
  # Running as rok, sesrun authenticates over the sesman socket without a
  # password. Only run when no session exists yet: xrdp 0.10.6's sesman
  # segfaults (libipm_msg_out_simple_send) when sesrun asks for a session
  # that would rejoin an existing one.
  systemd.services.xrdp-autosession = {
    description = "Start xrdp session for rok at boot";
    after = [ "xrdp-sesman.service" ];
    requires = [ "xrdp-sesman.service" ];
    wantedBy = [ "multi-user.target" ];
    path = [ pkgs.procps ];
    script = ''
      if pgrep -u rok -x Xorg >/dev/null; then
        echo "xrdp session for rok already running, skipping"
        exit 0
      fi
      exec ${config.services.xrdp.package}/bin/xrdp-sesrun -t Xorg -g 1280x720 -b 16
    '';
    serviceConfig = {
      Type = "oneshot";
      User = "rok";
      # sesman may not be listening yet right after it starts
      Restart = "on-failure";
      RestartSec = 3;
    };
  };

  # i3config binds $mod+b to i3lock; this also sets up /etc/pam.d/i3lock.
  programs.i3lock.enable = false;

  environment.systemPackages = with pkgs; [
    i3
    rofi
    dunst
    i3altlayout
    dmenu # application launcher most people use
    i3status # gives you the default i3 status bar
    i3blocks # if you are planning on using i3blocks over i3status
    xsel
    xorg.xset # i3config's `xset s off -dpms` / `xset r rate`
    xterm # i3config's $term
    magnet-open
    magnet-open-desktop
    xdg-utils # xdg-open resolves the magnet handler

  ];
}
