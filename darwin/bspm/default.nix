# Home Manager module. The tiling window manager needs Accessibility once.
{ config, lib, pkgs, ... }:
let
  plist = pkgs.writeText "Info.plist" (lib.generators.toPlist { escape = true; } {
    CFBundleIdentifier = "local.bspm";
    CFBundleName = "bspm";
    CFBundleExecutable = "bspm";
    CFBundlePackageType = "APPL";
    LSUIElement = true;
  });
  bspm = pkgs.runCommandCC "bspm.app" { nativeBuildInputs = [ pkgs.zig ]; } ''
    export ZIG_GLOBAL_CACHE_DIR=$TMPDIR ZIG_LOCAL_CACHE_DIR=$TMPDIR
    cp ${./main.zig} main.zig; cp ${./wm.zig} wm.zig; cp ${./os.zig} os.zig; cp ${./fake.zig} fake.zig
    cp ${./launch.zig} launch.zig; cp ${./panel.zig} panel.zig; cp ${./bar.zig} bar.zig
    cp ${./switch.zig} switch.zig; cp ${./swipe.zig} swipe.zig
    zig test swipe.zig -O ReleaseSafe -lc
    zig test fake.zig -O ReleaseSafe -lc
    zig test launch.zig -O ReleaseSafe -lc
    zig test switch.zig -O ReleaseSafe -lc
    mkdir -p "$out/Contents/MacOS"
    cp ${plist} "$out/Contents/Info.plist"
    zig build-exe main.zig -O ReleaseSmall -fstrip -lc -fallow-shlib-undefined \
      --sysroot "$SDKROOT" -F/System/Library/Frameworks -L/usr/lib \
      -framework Carbon -framework ApplicationServices -femit-bin="$out/Contents/MacOS/bspm"
  '';
  app = "${config.home.homeDirectory}/Applications/bspm.app";
  keys = "${config.xdg.stateHome}/bspm";
in
{
  # Sign outside the Nix store before launchd starts or restarts the app.
  home.activation.installBspm = lib.hm.dag.entryBetween [ "setupLaunchAgents" ] [ "writeBoundary" ] ''
    run /bin/bash ${./install.sh} ${bspm} ${lib.escapeShellArg app} ${lib.escapeShellArg keys}
  '';
  launchd.agents.bspm = {
    enable = true;
    config = {
      Label = "org.nixos.bspm";
      ProgramArguments = [ "${app}/Contents/MacOS/bspm" ];
      EnvironmentVariables.BSPM_BUILD = "${bspm}"; # a new version restarts the agent
      LimitLoadToSessionType = "Aqua";
      ProcessType = "Interactive";
      KeepAlive = true;
    };
  };
}
