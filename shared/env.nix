{ pkgs, lib, ... }:
let
  path = lib.strings.concatStringsSep ":" [
    "$HOME/src/git.internal/bin"
    "$HOME/src/git.internal/system/bin"
    "$HOME/src/git.internal/system/nix-config/pkgs/scripts"
    "$HOME/src/git.internal/xxx/bin"
    "$HOME/src/codeberg.org/aca/nix-config/pkgs/scripts"
    "$HOME/src/go.googlesource.com/go/bin"
    "$HOME/bin"
    "$HOME/.local/bin"
    "$HOME/.cargo/bin"
  ];
in
{
  # Deduplicate direct imports and legacy symlink paths.
  key = ./env.nix;
  environment.variables = {
    "GOTOOLCHAIN" = "local"; # gopls ignore go version
    "NIXPKGS_ALLOW_UNFREE" = "1";

    "DIRENV_NIX_ALLOW_DIRS" = lib.strings.concatStringsSep ":" [
      "/home/rok/src/git.internal"
      "/home/rok/src/github.com/aca"
      "/home/rok/src/codeberg.org/aca"
      "/home/rok/src/codeberg.org/yaklib"
    ];

    DISABLE_FEEDBACK_COMMAND = "1";

    "CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN" = "1";
    "CLAUDE_CODE_DISABLE_ARTIFACT" = "1";
    "CLAUDE_CODE_NO_FLICKER" = "1";

    "PULUMI_CONFIG_PASSPHRASE" = "";
    "LC_ALL" = "en_US.UTF-8";

    "COLORTERM" = "truecolor";
    "VISUAL" = "nvim";
    "EDITOR" = "nvim";
    "MANPAGER" = "nvim +Man!";
    "MANWIDTH" = "90";
    "GOPATH" = "$HOME";
    "GOPROXY" = "direct";

    "NODE_OPTIONS" =
      "--experimental-fetch --experimental-top-level-await --experimental-modules --no-warnings";
    "NPM_CONFIG_GLOBALCONFIG" = "~/.npmrc.global";
    "DENO_NO_UPDATE_CHECK" = "1";

    "GHQ_ROOT" = "$HOME/src";
    "RIPGREP_CONFIG_PATH" = "$HOME/.config/ripgrep/rc";
    "FZF_DEFAULT_COMMAND" = "${pkgs.fd}/bin/fd -L --hidden --type f --type symlink";
    "FZF_DEFAULT_OPTS" =
      "--min-height 15 --reverse --color gutter:-1 --info=inline --no-scrollbar --no-separator --cycle -m --bind ctrl-a:toggle-all --bind ctrl-n:down --bind ctrl-d:page-down --bind ctrl-u:page-up --bind ctrl-p:up --bind ctrl-w:toggle-preview";
    "FZF_ALT_C_COMMAND" = "${pkgs.fd}/bin/fd --hidden --type d --max-depth 10 --no-ignore";
    PATH = path + lib.optionalString pkgs.stdenv.hostPlatform.isDarwin ":/opt/homebrew/bin:$PATH";
  };
}
