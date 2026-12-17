{ config, lib, ... }:
{
  imports = [
    ./elvish/elvish.nix
  ];

  xdg.configFile."user-tmpfiles.d/default.conf".text = ''
    d %h/bin 0755 - - -
    d %h/src 0755 - - -
    d %h/.local/share/nvim/site 0755 - - -
    d %h/.ssh 0755 - - -
    d %h/.config/vifm 0755 - - -
    d %h/.config/fish 0755 - - -
    d %h/.local/Trash 0755 - - -
    d %h/.kube 0755 - - -
    d %h/.aws 0755 - - -
  '';

  # Let Home Manager install and manage itself.
  programs.home-manager.enable = true;

  # Comments below document the config in this source file; they are stripped
  # from the generated ~/.inputrc (see stripComments at the bottom of the
  # string).
  home.file."${config.home.homeDirectory}/.inputrc".text =
    let
      stripComments =
        text:
        lib.concatMapStrings (line: line + "\n") (
          lib.filter (line: line != "" && !(lib.hasPrefix "#" line)) (lib.splitString "\n" text)
        );
    in
    stripComments ''

      set enable-bracketed-paste Off

      # disable quoted-insert
      "\C-v": ""

      set bell-style none

      # By default, if filename completion is performed on a symbolic link pointing
      # to a directory, append a slash.
      set mark-symlinked-directories

      # Hit tab to show a list of possible completions, ignoring case>
      set completion-ignore-case
      set show-all-if-ambiguous
      set visible-stats
      set Colored-stats

      # Using the Up/Down arrow keys.
      "\e[A": history-search-backward
      "\e[B": history-search-forward

      # Enable 8-bit input (do not strip 8th bit from input).
      set meta-flag

      # Synonym for meta-flag.
      set input-meta

      # Display 8-bit characters directly (rather than as a meta-prefixed escape sequence).
      set output-meta

      # Do not convert 8-bit characters into ASCII key sequences.
      set convert-meta off

      # Show which vi mode we are in. Without this the mode strings below are never
      # rendered and there is no way to tell insert mode from command mode.
      # set show-mode-in-prompt on

      # Non-printing sequences must be wrapped in \1 ... \2 so readline does not count
      # them towards the prompt width. Leaving the colour escapes unwrapped makes
      # readline miscalculate the cursor column and backspace appears to eat the
      # wrong characters.
      # set vi-ins-mode-string \1\e[1;31m\2<(ins)>\1\e[0m\e[5 q\2
      # set vi-cmd-mode-string \1\e[1;30m\2<(cmd)>\1\e[0m\e[1 q\2

      # In vi command mode backspace is unbound by default, so it silently does
      # nothing (and flashes because of bell-style visible). Make it delete.
      set keymap vi-command
      "\C-?": backward-delete-char
      "\C-h": backward-delete-char

      # Leave vi-insert as the active keymap. `set keymap` changes the live keymap,
      # not just the binding target, so this must be the last keymap line in the file
      # (.bashrc runs `set -o vi`, so vi-insert is the correct resting state).
      set keymap vi-insert
      "\C-?": backward-delete-char
      "\C-h": backward-delete-char

    '';
  home.file."${config.home.homeDirectory}/.curlrc".text = ''
    insecure
  '';
  home.file."${config.home.homeDirectory}/.sqliterc".text = ''
    .headers on
    .mode column
  '';
  home.file."${config.home.homeDirectory}/.npmrc.global".text = ''
    prefix=~/
  '';
  home.file."${config.xdg.configHome}/aria2/aria2.conf".text = ''
    auto-file-renaming=false
    user-agent=Mozilla/5.0 (Macintosh; Intel Mac OS X 10_13_6) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/72.0.3602.2 Safari/537.36
    seed-time=0
    rpc-save-upload-metadata=false
    max-upload-limit=1K
    max-overall-upload-limit=1K
    max-download-limit=5M
    max-concurrent-downloads=100
    check-certificate=false
  '';

  home.file."${config.xdg.configHome}/bat/config".text = ''
      # Set the theme to "TwoDark"
    --theme="1337"

    # Show line numbers, Git modifications and file header (but no grid)
    # --style="numbers,changes,header"
    # --style="plain"

    # Use italic text on the terminal (not supported on all terminals)
    --italic-text=always

    # Add mouse scrolling support in less (does not work with older
    # versions of "less")
    # --pager="less -FR"

    # Use C++ syntax (instead of C) for .h header files
    # --map-syntax h:cpp

    # Use "gitignore" highlighting for ".ignore" files
    # --map-syntax .ignore:.gitignore
  '';

  home.file."${config.xdg.configHome}/fd/ignore".text = ''
      vendor
    .git
    .stfolder
    .sync
    node_modules
    .DocumentRevisions-V100
    .cache
    .Trash-502
    .parcel-cache
    dist
    @eaDir
  '';

  home.file."${config.xdg.configHome}/ripgrep/rc".text = ''
    --smart-case
    --follow
    --hidden

    --colors=line:fg:243
    --colors=line:style:nobold
    --colors=path:fg:243
    --colors=path:style:nobold
    --colors=match:fg:black
    --colors=match:bg:yellow
    --colors=match:style:nobold

    # --glob=!.stfolder/**
    # --glob=!.DocumentRevisions-V100/**
    # --glob=!.git/**
    # --glob=!vendor/**
    # --glob=!**/vendor/**
    # --glob=!node_modules/**
    # --glob=!.parcel-cache/**
    # --glob=!yarn.lock
    # --glob=!package.json
    # --glob=!dist/**
    # --glob=!fish_history
  '';
  home.file."${config.xdg.configHome}/yt-dlp/config".text = builtins.readFile ./youtube-dl;
  home.file."${config.xdg.configHome}/youtube-dl/config".text = builtins.readFile ./youtube-dl;

  home.file."${config.xdg.configHome}/git/gitignore".text = builtins.readFile ./gitignore;
}
