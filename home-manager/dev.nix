# Language servers for nvim (~/.config/nvim/lazy/10_lsp.lua).
# Versions come from nixpkgs-unstable via overlay.nix (zls: zls flake input).
{
  pkgs,
  lib,
  ...
}:
let
  kotlin-lsp = pkgs.callPackage ../pkgs/kotlin-lsp.nix { };
in
{
  home.packages = with pkgs; [

    # android
    android-tools

    # go
    gotests
    gopls
    go-nightly
    gotestsum
    # gomod2nix
    gomodifytags
    gofumpt
    sqlc
    graphviz
    golangci-lint

    # git
    # dura
    git-subrepo
    forgejo-cli

    pyrefly
    nixd
    nil
    lua-language-server
    vscode-langservers-extracted # jsonls
    bash-language-server
    taplo # toml
    tinymist # typst
    haskell-language-server
    clang-tools # clangd
    rust-analyzer-unstable
    zls
    ols
    kotlin-lsp # kotlin_lsp (intellij-server)

    kotlin
    openjdk
    typescript
    nodejs

    ghc

    bear # https://github.com/rizsotto/Bear

    fh # flakehub
    nix-index
    # devbox
    # agenix
    # attic-client
    # attic-server
    # nixVersions.latest
    nixfmt
    nix-tree
    alejandra

    odin

    # raku
    nqp
    rakudo

    # zig
    zig_0_17

    (lua5_4_compat.withPackages (
      p: with p; [
        stdlib
        tl
        # teal-language-server  # luv 테스트가 tscm(컨테이너 VM)에서 실패해서 제외
      ]
    ))

    (lib.lowPrio (
      luajit.withPackages (
        p: with p; [
          stdlib
          luarocks
        ]
      )
    ))
  ];
}
