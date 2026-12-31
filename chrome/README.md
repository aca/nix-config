# Personal browser extension

This extension combines keyboard navigation with automatic download organization. It appears as `rok` in the browser's extension list.

## Installation

Home Manager installs the extension in `~/.local/share/rok-chrome`. When you first apply the configuration or switch from the previous launcher, quit Vivaldi completely and reopen it with the `vivaldi` launcher.

For subsequent updates, update the `nix-config` input in `servers` and apply the Home Manager configuration. If **Developer mode** is enabled at `vivaldi://extensions` in the default profile, the extension checks for updates hourly and loads new builds automatically. Otherwise, changes take effect the next time you start Vivaldi. Reload existing tabs to apply shortcut changes.

Home Manager registers the `rok.download` native messaging host in the default profile directories for Chrome and Vivaldi via `home-manager/vivaldi.nix`. Nix provides Python, tmux, and curl.

In Chrome, apply the configuration, enable **Developer mode** at `chrome://extensions`, click **Load unpacked**, and select this directory. If the extension is already installed, reload it and review any new permissions.

## Downloads

The extension runs `curl` in tmux for HTTP and HTTPS downloads. It organizes files by the local date and the hostname after redirects, for example `~/Downloads/2026-12-20/cdn.example.net/file.mp4`. To customize the curl command, edit `command` in `native/download.py`.

The extension opens a new pane below the current tmux pane. If no session exists, it creates one named `downloads`. Run `tmux attach -t downloads` to view it. Once the pane opens, the extension cancels the browser download. Check tmux for any subsequent curl errors.

The extension passes the browser's User-Agent and the cookies for the final download URL to curl. It sends cookies through standard input. If the server redirects the request again, curl stops. Grant access to cookies and sites when you reload the extension.

## Keyboard shortcuts

| Key | Action |
| --- | --- |
| `Alt+V` | Toggle the extension's navigation shortcuts on the current page |
| `h` `j` `k` `l` | Scroll 70 px left, down, up, or right, respectively |
| `d` / `u` | Scroll down or up by half a screen in the page or the scrollable area at the center of the screen |
| `H` / `L` | Go back or forward in the current tab (Shift + h / l) |
| `gg` / `G` | Jump to the top or bottom of the page or the scrollable area at the center of the screen (`G` is Shift + g) |
| `f` | Show hints for visible links, buttons, input fields, and other interactive elements |
| `F` (Shift + f) | Open the selected link in a new tab to the right and switch to it |
| `gf` | Open the selected link in a new tab to the right and stay on the current tab |
| `i` | Focus the first visible editable field, or the first offscreen field if none are visible |
| `:` | Enter command mode |
| `Esc` | Exit command mode, dismiss hints, or leave an input field |
| `[[` / `]]` | Switch to the tab on the left or right in the same window, wrapping around at either end |
| `Ctrl+1` through `Ctrl+8` | Select tabs 1 through 8 (built-in Chrome shortcuts) |
| `Ctrl+9` | Select the last tab (built-in Chrome shortcut) |

Press `:` on a page to see suggested commands and their descriptions. Type the first few letters of a command, press `Tab` to complete it, then press `Enter` to run it. In an input field, pressing `:` inserts a literal colon.

For example, press `:o` → `Tab` → `Enter` to run `:only`. This closes every other tab in the current window, including pinned tabs. Other windows are unaffected.

To select an element, type the letters in its hint in order. `F` and `gf` show hints only for HTTP and HTTPS links. Shortcuts use the physical key positions of the English keyboard layout even when Korean input is active.

`Alt+V` also works in input fields and embedded frames. When shortcuts are off, the page receives every keystroke except `Alt+V`. This setting affects only the current tab. Reloading the page or opening a new document turns shortcuts back on.

For `gg`, `gf`, `[[`, and `]]`, press the second key within two seconds of the first. Even when shortcuts are on, only `Alt+V` and `Esc` work in input fields and editable areas.

The numbers at the start of tab titles (`[1]`, `[2]`, …) indicate each tab's position in the current window. The extension changes page titles directly, so the numbers may also appear in browsing history and bookmark names.

## New tabs

In regular Chrome and Vivaldi windows, new tabs open with a black background and focus in the address bar. You can type a URL or search query immediately. History suggestions follow your browser settings.

The Home Manager configuration for Vivaldi centers the address bar on new tabs only. When you navigate to another page, the address bar returns to the tab bar at the bottom of the window. Chrome keeps the address bar in its default position.

Click the black background to switch tabs with `[[` and `]]`.

Tab numbers and extension shortcuts work on this new tab page and on HTTP and HTTPS pages. Shortcuts also work in the focused frame. The extension does not support new tabs in incognito windows or internal `chrome://` pages.
