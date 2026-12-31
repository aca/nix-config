{ pkgs, ... }:
let
  # shows waybar only while Super is held (see pkgs/waybar-super-hold.go)
  waybar-super-hold =
    pkgs.runCommand "waybar-super-hold"
      {
        nativeBuildInputs = [ pkgs.go ];
      }
      ''
        export HOME=$TMPDIR GOCACHE=$TMPDIR/go-cache CGO_ENABLED=0
        cp ${../../pkgs/waybar-super-hold.go} waybar-super-hold.go
        mkdir -p $out/bin
        go build -o $out/bin/waybar-super-hold waybar-super-hold.go
      '';
in
{
  # portals and display-manager session are handled by the module
  programs.mango.enable = true;

  # SUPER+b: swaylock needs its own PAM service to verify the password
  security.pam.services.swaylock = { };

  # minimal lock screen: black screen, a thin ring only while typing.
  # swaylock falls back to /etc/swaylock/config when ~/.config/swaylock/config is absent
  environment.etc."swaylock/config".text = ''
    color=000000
    ignore-empty-password
    show-failed-attempts
    indicator-radius=50
    indicator-thickness=4
    inside-color=00000000
    inside-clear-color=00000000
    inside-ver-color=00000000
    inside-wrong-color=00000000
    line-color=00000000
    line-clear-color=00000000
    line-ver-color=00000000
    line-wrong-color=00000000
    separator-color=00000000
    ring-color=ffffff22
    ring-clear-color=ffffff22
    ring-ver-color=ffffff66
    ring-wrong-color=ff555599
    key-hl-color=ffffffcc
    bs-hl-color=ff5555cc
    text-color=00000000
    text-clear-color=00000000
    text-ver-color=00000000
    text-wrong-color=ff5555cc
  '';

  environment.systemPackages = with pkgs; [
    rofi
    swaylock
    wdisplays
    foot

    # status bar, started from mango-config.conf exec-once (mango does not
    # activate graphical-session.target, so systemd user units tied to it
    # would never start)
    waybar
    waybar-super-hold

    # SUPER+p: select an area, save to ~/Downloads/screencapture and copy to clipboard
    (writeShellScriptBin "screencap" ''
      set -eu
      dir="$HOME/Downloads/screencapture"
      mkdir -p "$dir"
      # slurp exits non-zero on Esc -> abort without writing a file
      geom=$(${slurp}/bin/slurp) || exit 0
      file="$dir/$(date +%Y-%m-%d_%H%M%S).png"
      ${grim}/bin/grim -g "$geom" "$file"
      ${wl-clipboard}/bin/wl-copy --type image/png < "$file"
    '')
  ];
}
