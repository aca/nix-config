{
  config,
  lib,
  pkgs,
  ...
}:
let
  flags = import ./launch.nix;

  # Use the installed app's resources without modifying its signed bundle.
  applySettings = ''
    app="/Applications/Vivaldi.app/Contents"
    if [[ ! -x "$app/MacOS/Vivaldi" ]]; then
      app="$HOME/Applications/Vivaldi.app/Contents"
    fi
    if [[ -x "$app/MacOS/Vivaldi" ]]; then
      XDG_CONFIG_HOME=${lib.escapeShellArg config.xdg.configHome} \
      VIVALDI_PREFS_DEFINITIONS="$app/Frameworks/Vivaldi Framework.framework/Resources/vivaldi/prefs_definitions.json" \
        ${pkgs.python3}/bin/python3 ${./vivaldi-settings.py} "$@" || echo "Could not apply managed Vivaldi settings" >&2
    else
      echo "Vivaldi.app is not installed, skipping profile settings" >&2
    fi
  '';
in
{
  config = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    # Bootstrap the signed app once. Leave subsequent updates to Vivaldi.
    home.activation.installVivaldi =
      lib.hm.dag.entryBetween [ "vivaldiSettings" ] [ "linkGeneration" ]
        ''
          if [[ ! -e /Applications/Vivaldi.app && ! -e "$HOME/Applications/Vivaldi.app" ]]; then
            run ${pkgs.writeShellScript "install-vivaldi" ''
              set -eu
              tmp=$(/usr/bin/mktemp -d)
              trap '/bin/rm -rf "$tmp"' EXIT
              /usr/bin/tar -xf ${
                pkgs.fetchurl {
                  url = "https://downloads.vivaldi.com/stable-auto/Vivaldi.8.3.4191.64.universal.tar.xz";
                  hash = "sha256-SLauSzI9zLDZs3tJ54xcJdRRCBXEyiYiE1v4W8GMufw=";
                }
              } -C "$tmp"
              /usr/bin/codesign --verify --deep --strict "$tmp/Vivaldi.app"
              /bin/mv "$tmp/Vivaldi.app" /Applications/
            ''}
          fi
        '';

    # Direct launches of the installed app bypass the command-line wrapper.
    home.activation.vivaldiSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      run ${pkgs.writeShellScript "vivaldi-settings" applySettings}
    '';

    home.packages = [
      (pkgs.writeShellScriptBin "vivaldi" ''
        ${applySettings}
        exec "$app/MacOS/Vivaldi" ${flags} "$@"
      '')
      (pkgs.writeTextFile {
        name = "vivaldi-launcher";
        destination = "/Applications/Vivaldi Launcher.app/Contents/MacOS/Vivaldi Launcher";
        executable = true;
        text = ''
          #!${pkgs.runtimeShell}
          ${applySettings}
          exec /usr/bin/open -a Vivaldi --args ${flags}
        '';
      })
    ];
  };
}
