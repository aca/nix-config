{ pkgs, inputs, ... }:
{
  programs.direnv = {
    enable = true;
    nix-direnv.enable = false;
    package = inputs.direnv-nix.packages.${pkgs.stdenv.hostPlatform.system}.default;
  };

  environment.systemPackages = with pkgs; [
    pkg-config
    gdu
    git
    git-lfs
    bun
    cargo
    file
    bat
    zsh
    fish
    caddy
    fastfetch
    hexyl
    htop
    iftop
    btop
    procps
    delta
    difftastic
    stow
    wget
    entr
    httpie
    hyperfine
    coreutils-full
    findutils
    moreutils
    autoconf
    automake
    m4
    atool
    curl
    luit
    diskus
    stylua
    imagemagick
    fzf
    bkt
    nnn
    ttyd
    tig
    just
    openssh
    fd
    bmon
    nload
    ripgrep
    ghq
    vifm
    vim
    gron
    aria2
    pueue
    age
    gettext
    gh
    ninja
    meson
    clang
    socat
    gnumake
    cmake
    ncurses
  ];
}
