{ pkgs, lib, ... }:
let
  directory = ../pkgs/scripts;
  ignored = [
    ".gitignore"
    "tsconfig.json"
    "bun.lockb"
    "package.json"
  ];
  scripts = lib.filterAttrs (name: type: type == "regular" && !(builtins.elem name ignored)) (
    builtins.readDir directory
  );
  install =
    name: _:
    pkgs.writeTextFile {
      inherit name;
      text = builtins.readFile (directory + "/${name}");
      executable = true;
      destination = "/bin/${name}";
    };
in
{
  # Deduplicate direct imports and legacy symlink paths.
  key = ./scripts.nix;
  environment.systemPackages = [
    pkgs.perl # pbpaste-osc52
    pkgs.rsync
    (pkgs.writeShellApplication {
      name = "clip.png";
      runtimeInputs =
        [ pkgs.coreutils ]
        ++ (if pkgs.stdenv.hostPlatform.isDarwin then
          [ pkgs.pngpaste ]
        else
          [ pkgs.wl-clipboard pkgs.xclip pkgs.imagemagick ]);
      text = ''
        stamp=$(date +%Y%m%d%H%M%S)
        tmp=$(mktemp .clip.png.XXXXXXXX)
        trap 'rm -f "$tmp"' EXIT
        ${if pkgs.stdenv.hostPlatform.isDarwin then ''
          pngpaste - > "$tmp"
        '' else ''
          if [[ -n ''${WAYLAND_DISPLAY:-} ]]; then
            wl-paste --type image | magick '-[0]' png:- > "$tmp"
          else
            xclip -selection clipboard -out -target image/png > "$tmp"
          fi
        ''}
        if [[ ! -s $tmp ]]; then
          echo "No image on clipboard" >&2
          exit 1
        fi

        file="$stamp.png"
        i=0
        until ln -T "$tmp" "$file" 2>/dev/null; do
          if [[ ! -e $file && ! -L $file ]]; then
            echo "Cannot create $file" >&2
            exit 1
          fi
          i=$((i + 1))
          file="$stamp-$i.png"
        done
        echo "$file"
      '';
    })
  ]
  ++ import ../pkgs/shell-tools.nix { inherit pkgs; }
  ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    # Prefer the terminal's clipboard, including inside SSH and tmux.
    # Desktop jobs without a controlling terminal still use Wayland or X11.
    (pkgs.writeShellScriptBin "pbpaste" ''
      if [ -z "$PBPASTE_NATIVE_ONLY" ] && { : <> /dev/tty; } 2>/dev/null; then exec pbpaste-osc52; fi
      if [ -n "$WAYLAND_DISPLAY" ]; then exec ${pkgs.wl-clipboard}/bin/wl-paste --no-newline; fi
      [ -n "$DISPLAY" ] || exit 1
      exec ${pkgs.xsel}/bin/xsel --clipboard --output
    '')
    (pkgs.writeShellScriptBin "pbcopy" ''
      if { : > /dev/tty; } 2>/dev/null; then exec pbcopy-osc52; fi
      if [ -n "$WAYLAND_DISPLAY" ]; then exec ${pkgs.wl-clipboard}/bin/wl-copy; fi
      [ -n "$DISPLAY" ] || exit 1
      exec ${pkgs.xsel}/bin/xsel --clipboard --input
    '')
  ]
  ++ lib.optionals pkgs.stdenv.hostPlatform.isDarwin (
    import ../pkgs/darwin-tools.nix { inherit pkgs; }
  )
  ++ lib.mapAttrsToList install scripts;
}
