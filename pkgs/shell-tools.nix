{ pkgs }:
let
  removeSmall =
    size:
    pkgs.writeShellScriptBin "rm.small.${size}" "${pkgs.fd}/bin/fd --type file --hidden --size -${size} --threads=1 -x rm -v --";
  editFiles =
    name:
    pkgs.writeShellScriptBin name ''
      ${pkgs.fd}/bin/fd --type f | sort -n | ${pkgs.moreutils}/bin/vidir -
    '';
in
[
  (pkgs.writeShellScriptBin "bak" ''mv -v -n "$1" "$1"$(date +%y%m%dT%H%M%S)'')
  (pkgs.writeShellScriptBin "nvimlog" "tail -f ~/.cache/nvim/plenary.log")
  (pkgs.writeShellScriptBin "pdfmerge" "${pkgs.poppler-utils}/bin/pdfunite")
  (pkgs.writeShellScriptBin "pdfsplit" "${pkgs.poppler-utils}/bin/pdfseparate")
  (pkgs.writeShellScriptBin "svc" ''sudo systemctl "$@" '')
  (pkgs.writeShellScriptBin "svcu" ''systemctl --user "$@" '')
  (pkgs.writeShellScriptBin "zl" ''
    set -euo pipefail
    logdir="$HOME/src/zk/log/$USER"
    cd "$logdir" || mkdir -p "$logdir" && cd "$logdir"
    $EDITOR "$logdir/$(date '+%Y-%m-%d').md"
  '')

  (pkgs.writeShellScriptBin "whichvim" ''
    $EDITOR $(which "$1")
  '')

  (pkgs.writeShellScriptBin "whichcat" ''
    ${pkgs.bat}/bin/bat $(which "$1")
  '')
  (pkgs.writeShellScriptBin "gogen" "go generate ./...")

  (pkgs.writeShellScriptBin "git.rmhistory" ''
    set -x
    set -euxo pipefail
    branch_cur=$(git rev-parse --abbrev-ref HEAD)
    branch="rmhistory"
    git branch -D $branch || true
    git checkout --orphan $branch
    git add -A
    git commit --allow-empty-message -m ""
    git branch -D $branch_cur
    git branch -m $branch_cur
    git gc --aggressive --prune=all
  '')

  # git quick
  (pkgs.writeShellScriptBin "ga" ''
    set -x
    git add -v -A
  '')
  (pkgs.writeShellScriptBin "gc" ''
    set -x
    git commit --allow-empty-message -m ""
  '')
  (pkgs.writeShellScriptBin "gac" ''
    set -x
    git add -v -A
    git commit --allow-empty-message -m ""
  '')
  (pkgs.writeShellScriptBin "gacp" ''
    set -x
    git add -v -A
    git commit --allow-empty-message -m ""
    git push
  '')
  (pkgs.writeShellScriptBin "gpr" ''
    git pull --rebase "$@"
  '')
  (pkgs.writeShellScriptBin "gst" ''git stats "$@"'')

  (pkgs.writeShellScriptBin "extract" ''
    for e in "$@"
    do
      ${pkgs.atool}/bin/aunpack "$e"
    done
  '')

  (pkgs.writeShellScriptBin "tar.gz9" ''
    for e in "$@"
    do
      tar c "$e" | gzip --best > "$e.tar.gz"
    done
  '')

  (pkgs.writeShellScriptBin "tar.dir" ''
    set -euo pipefail
    for e in "$@"
    do
      e="''${e%/}"
      tar cvf "$e".tar "$e"
      rm -rf -- "$e"
    done
  '')

  (pkgs.writeShellScriptBin "osc7" ''
    printf "\e]7;$1\e\\"
  '')

  (pkgs.writeShellScriptBin "nix.hash" ''
    echo 'nix hash to-sri --type sha256 $(nix-prefetch-url https://xxx.zip)'
    nix hash to-sri --type sha256 $(nix-prefetch-url ''$1)
  '')

  (pkgs.writeShellScriptBin "fzf.src" ''
    set -euo pipefail
    if [ ! -f ~/.cache/src.index ]; then
      src.updateindex
    fi

    d=$(cat ~/.cache/src.index | ${pkgs.fzf}/bin/fzf)

    if [ -z "$d" ]; then
      echo $PWD
    else
      echo ~/src/$d
    fi
    # rund src.updateindex
  '')

  (pkgs.writeShellScriptBin "yt-dlp" ''
    ${pkgs.uv}/bin/uv tool run yt-dlp[default,curl-cffi]@latest "$@"
  '')

  (pkgs.writeShellScriptBin "p" ''mpv --playlist=- --msg-level=file=no "$@" '')
  (pkgs.writeShellScriptBin "sp" ''shuf | p "$@"'')

  (pkgs.writeShellScriptBin "fda" ''${pkgs.fd}/bin/fd --threads=1 --hidden --no-ignore "$@"'')
  (pkgs.writeShellScriptBin "fdf" ''${pkgs.fd}/bin/fd --threads=1 --type f --hidden "$@"'')
  (pkgs.writeShellScriptBin "fdfa" ''${pkgs.fd}/bin/fd --threads=1 --type f --hidden --no-ignore "$@"'')
  (pkgs.writeShellScriptBin "fdd" ''${pkgs.fd}/bin/fd --type d --no-ignore --hidden "$@"'')
  (pkgs.writeShellScriptBin "ff" ''${pkgs.fd}/bin/fd -0 --type f --hidden | ${pkgs.fzf}/bin/fzf --read0 -m --ansi --preview "${pkgs.bat}/bin/bat --color=always --style=header,grid --line-range :250 -- {}"'')
  (pkgs.writeShellScriptBin "mv.flat" "mkdir -p _flat && ${pkgs.fd}/bin/fd --hidden --threads 1 --type f -x mv -v -n -- {} _flat && ${pkgs.fd}/bin/fd --threads 1 --hidden --type f -x mv -v -n -- {} . &&  ${pkgs.fd}/bin/fd --type empty --threads 1 -x rm -rfv --")

  # tmux
  (pkgs.writeShellScriptBin "t" "${pkgs.tmux}/bin/tmux new -s main || tmux attach -t main")
  (pkgs.writeShellScriptBin "tk" "${pkgs.tmux}/bin/tmux kill-session -t main")
  (pkgs.writeShellScriptBin "tkk" "${pkgs.tmux}/bin/tmux kill-server")
  (pkgs.writeShellScriptBin "td" "${pkgs.tmux}/bin/tmux detach")

  # pueue
  (pkgs.writeShellScriptBin "pus" "pueue status")

  (pkgs.writeShellScriptBin "jqr" ''${pkgs.jq}/bin/jq -r "$@"'')

  (pkgs.writeShellScriptBin "rm.empty" "${pkgs.fd}/bin/fd --type empty --threads=1 -x rm -rfv -- ")

  (removeSmall "10m")
  (removeSmall "50m")

  (pkgs.writeTextFile {
    name = "work.antisleep";
    text = ''
      #!/usr/bin/env -S ${pkgs.bun}/bin/bun run
      import robot from "@hurdlegroup/robotjs";

      function sleep(ms) { Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms); }
      while (true) {
      robot.keyTap('tab', 'command');
      robot.keyTap('enter');
      sleep(5000)
      robot.moveMouse(1115, 483);
      robot.mouseClick();
      }
    '';
    executable = true;
    destination = "/bin/work.antisleep";
  })

  (pkgs.writeShellScriptBin "ci" "pbcopy")
  (pkgs.writeShellScriptBin "co" "pbpaste")

  (
    if pkgs.stdenv.hostPlatform.isDarwin then
      # vol 30 (or 30%) -> output volume 30%. "output volume" is 0-100;
      # the old "set Volume" was a 0-7 scale.
      pkgs.writeShellScriptBin "vol" ''
        set -eu
        osascript -e "set volume output volume ''${1%\%}"
      ''
    else
      # pipewire: wpctl talks to wireplumber (pactl needs pipewire-pulse + pulseaudio pkg)
      pkgs.writeShellScriptBin "vol" ''
        set -eu
        ${pkgs.wireplumber}/bin/wpctl set-volume @DEFAULT_AUDIO_SINK@ "''${1%\%}%"
      ''
  )

  (pkgs.writeShellScriptBin "cppath" ''
    test "$#" -eq 0 \
        && pwd | pbcopy \
        || realpath "$1" | tr -d '\n' | pbcopy
    pbpaste
  '')

  (pkgs.writeShellScriptBin "vvim" ''
    cd ~/src/github.com/aca/dotfiles
    nvim .config/nvim/init.lua
  '')

  (editFiles "vif")
  (editFiles "vifile")

  (pkgs.writeShellScriptBin "audio-device-switch" ''
    set -euxo pipefail

    sink=$(pactl list short sinks |awk '{print $2}' | fzf)
    pactl set-default-sink $sink

    for i in $(pactl list short sink-inputs | awk '{print $1}')
    do
        pactl move-sink-input $i $sink
    done
  '')
]
