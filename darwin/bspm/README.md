# bspm

A minimal tiling window manager for macOS, written in Zig. It has no dependencies or configuration file.
To customize it, edit the settings at the top of `main.zig`.

| Key (hold left Cmd) | Action | With Shift |
|---|---|---|
| `1` - `9` | Select a desktop on the current display | Move the window there |
| `;` / `'` | Switch to the previous / next desktop | Move the window there |
| `[` / `]` | Switch to the previous / next display, ordered left to right | Move the window there |
| `h j k l` | Focus the neighboring window | Swap places with it |
| `z` | Enter resize mode | Pass through to the app |
| `f` | Toggle full screen | Pass through to the app |
| `Enter` | Open the app launcher | Pass through to the app |
| `Tab` | Cycle through windows in order of most recent use | Cycle in reverse |
| `x` / `c` | Switch to ZTerm / Vivaldi | Pass through to the app |

On the default trackpad, swipe left with three fingers for the next desktop or right for
the previous one. Both desktops follow your fingers. Release after moving at least 20% of
the screen width to switch, or drag back before lifting to cancel. Each swipe moves at most one desktop.
The windows move through Accessibility, so slow apps can lag behind and windows may
temporarily extend onto a neighboring display. Lift all fingers
before swiping again. If macOS also switches Spaces, set “Swipe between full-screen
applications” to four fingers or turn it off in System Settings > Trackpad > More Gestures.

The ZTerm and Vivaldi shortcuts focus the app's most recently used window. If it has no windows,
bspm launches the app. It uses Home Manager's `Vivaldi Launcher` to preserve extensions and launch
options. Edit `app_keys` in `main.zig` to change the apps and their shortcuts.

- Each new window splits the last focused tile in half along its longer dimension, forming a spiral.
- Dialogs and windows that can't be resized float. If you drag a tiled window, it snaps back when you let go.
- Full-screen windows fill the area below the menu bar. bspm skips the native macOS full-screen
  animation and lets you switch desktops as usual. Focusing another tile on the same desktop exits
  full screen. While in full screen, `h j k l` have no effect.
- bspm intercepts only left Cmd. For app shortcuts such as `Cmd+1`, `Cmd+l`, `Cmd+f`, `Cmd+z`,
  `Cmd+x`, and `Cmd+c`, use Caps Lock, which keyremap maps to right Cmd. These shortcuts are
  unavailable in terminals and editors where Caps Lock acts as Ctrl.

Each display shows its desktop number in the menu bar, just left of the notch. Displays without a
notch use the same position. The number is bright on the active display and dim on the others.
Clicks pass through to the menu bar. To adjust the position, edit `place` in `bar.zig`.

## Installation

`default.nix` is a Home Manager module. Add `"${inputs.nix-config}/darwin/bspm"` to `imports` in
`mac.home-manager.nix` and switch the configuration. Enable `~/Applications/bspm.app` under
**System Settings > Privacy & Security > Accessibility**. It starts within two seconds of
receiving permission.

Home Manager runs `install.sh` before loading the GUI agent. It signs each new build with a
per-user certificate and installs it at `~/Applications/bspm.app`. macOS recognizes the app by
its identifier and certificate, so permission carries over to new versions.

The signing keychain lives in `$XDG_STATE_HOME/bspm` (usually `~/.local/state/bspm`). If you delete it, the next
switch generates a new pair and you'll need to grant permission again. **Do not copy the private key.**
Programs signed with it can use bspm's permissions. Removing the module leaves the app and key in
place. Delete them manually to finish uninstalling.

When migrating from nix-darwin, remove the system module and switch the full Mac configuration
once. Grant permission to the new app even if the old `/Applications/bspm.app` was authorized.
The old app and its root-owned keychain in `/var/db/bspm` are unused by Home Manager.

```sh
~/Applications/bspm.app/Contents/MacOS/bspm <pid>      # Manage only this app's windows for testing
launchctl kickstart -k gui/$(id -u)/org.nixos.bspm     # Restart bspm
launchctl bootout gui/$(id -u)/org.nixos.bspm          # Stop bspm and restore all hidden windows
```

## Resizing

Press left `Cmd+z` to enter resize mode and `Esc` to leave. You can release Cmd. Resize mode has
no timeout. Use `h j k l` to move a window boundary left, down, up, or right. The opposite key moves
it back. For example, start with two equal tiles side by side and focus the right tile. From that
starting point, `hhh` widens it to 65% or `lll` narrows it to 35%.

If the window has a boundary on both sides, the most recent split moves. Hold `Shift` to move the
other boundary. Any other key exits resize mode and works as usual.

Each keystroke moves the boundary shared with a neighboring tile by 5% of the split area, leaving
at least 10% on each side. Resize mode leaves screen edges, full-screen windows, and floating
windows alone.

## App launcher

Press `Cmd+Enter`, type a few letters of the app's name, then press `Enter`. The launcher searches
English filenames. It ranks matches at the start of the name first, followed by word prefixes,
substrings, and letters in order with gaps (such as `vsc`).

Use `↑`, `↓`, `Tab`, `Ctrl+n/p`, or `Ctrl+j/k` to select a result. Press `Ctrl+u` to clear the query.
The launcher closes on `Esc`, `Cmd+Enter`, a click, or 10 seconds of inactivity.

It searches `/Applications`, `/System/Applications`, `~/Applications`, and their immediate
subdirectories. It also includes Finder.

## Window switcher

Tap `Cmd+Tab` to return to the previous window. Hold Cmd to see windows from all desktops,
most recently used first. Use `Tab` and `Shift+Tab` to select a window, then release Cmd to focus it.
Press `Esc` to cancel. The switcher omits minimized and hidden windows.

## Architecture

- `wm.zig` manages layout and focus. Each app has a dedicated queue that handles all communication
  with it. The main thread never waits for apps, so an unresponsive app delays only its own windows.
  Every notification triggers the same steps. Read the app's state again and apply only the changes.
- `os.zig` wraps macOS calls. It makes no window management decisions and uses no AppKit.
- `main.zig` handles shortcuts, system events, startup, and shutdown. macOS pauses all input until
  the key handler responds, so a dedicated thread handles keys even when the main thread is busy.
- `swipe.zig` uses the private MultitouchSupport framework. If it can't open the device or
  resolve the required symbols, keyboard shortcuts still work.
- `launch.zig` implements the app launcher. It uses no resources while closed. Each time it opens,
  it scans the directories in `places` and draws directly through WindowServer. It receives keys
  from the event tap without taking focus, so searches use the English keyboard layout regardless
  of the active input method.
- `switch.zig` implements the window switcher. It requests window titles on each app's own queue.
  If an app stops responding, only its titles stay blank.
- `bar.zig` draws desktop numbers in the menu bar. It redraws only when a number, the active
  display, or the position changes.
- `panel.zig` creates windows and draws text for the launcher and desktop numbers directly through
  WindowServer without AppKit.
- `fake.zig` simulates macOS for tests. It randomly generates user actions, delayed or overlapping
  notifications, unresponsive apps, tabs, and display changes. Whenever activity settles, it checks
  every window and verifies focus.

```sh
zig test fake.zig -O ReleaseSafe -lc                   # SEEDS=n sets the count, SEED=n the first seed, TRACE=1 prints the trace
```

## Notes and limitations

- bspm implements its own desktops. It moves hidden windows offscreen, leaving one pixel visible
  in a bottom corner of the display. Use a single native Space if possible. The API for switching
  Spaces requires disabling System Integrity Protection (SIP).
- Three seconds after you press Cmd or use the last shortcut, bspm stops intercepting keys until
  you press Cmd again. At that point, `Cmd+h` reaches the app and hides it.
- Outside the launcher and resize mode, bspm intercepts keys only while Cmd is down. It may miss
  a key pressed within about 3 ms of pressing Cmd.
- Shortcuts are unavailable when Secure Input is active, such as in password fields.
- On an empty desktop, bspm brings Finder to the front without opening a window so hidden windows
  don't receive keystrokes.
- On restart, bspm gathers all windows on the current desktop of each display. It doesn't save
  window positions.
- Desktop numbers can obscure menu items in apps with very long menus. If the menu bar hides
  automatically, the numbers disappear too.
- There is no border to indicate focus.
