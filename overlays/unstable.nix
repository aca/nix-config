{ unstable }:
final: prev: {
  inherit unstable;
  # Only replace the selected attributes. In particular, replacing
  # rust-analyzer globally would also rebuild rusty-v8 and deno.
  inherit (unstable)
    basedpyright
    bash-language-server
    bkt
    clang-tools
    claude-code-bin
    firefox
    firefox-devedition
    fzf
    google-chrome
    gopls
    haskell-language-server
    kotlin
    linuxPackages_testing
    linuxPackages_zen
    lua-language-server
    nil
    nixd
    nohang
    odin
    ols
    omnissa-horizon-client
    perses
    pueue
    pyrefly
    qbittorrent-enhanced-nox
    ripgrep
    sway
    syncthing
    tailscale
    taplo
    tinymist
    tmux
    ty
    vifm
    vivaldi
    vscode-langservers-extracted
    yazi
    ;
  # Compatibility aliases for old consumers. Dotted names are literal keys.
  linuxPackages-latest = unstable.linuxPackages_latest;
  "jetbrains.datagrip" = unstable.datagrip;
}
