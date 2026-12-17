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
