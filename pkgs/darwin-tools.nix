{ pkgs }:
[
  (pkgs.writeShellScriptBin "batt" ''
    pmset -g batt
  '')
  (pkgs.writeShellScriptBin "ssh.allow" ''
    sudo systemsetup -setremotelogin on
  '')
  (pkgs.writeShellScriptBin "bundle-id" ''
    osascript -e "id of app \"$1\""
  '')
  (pkgs.writeShellScriptBin "build.ghostty" ''
    zig build -Doptimize=ReleaseFast
    cd macos && xcodebuild
  '')
  (pkgs.writeShellScriptBin "click" ''
    osascript <<EOF
    tell application "System Events"
        click at {100,100}
    end tell
    EOF
  '')
  (pkgs.writeShellScriptBin "set-hostname" ''
    set -euxo pipefail

    sudo scutil --set HostName "$1"
    sudo scutil --set LocalHostName "$1"
    sudo scutil --set ComputerName "$1"

    dscacheutil -flushcache
  '')
]
