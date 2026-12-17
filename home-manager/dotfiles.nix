{
  config,
  lib,
  pkgs,
  ...
}:
let
  dotfilesDir = "${config.home.homeDirectory}/src/github.com/aca/dotfiles";
in
{
  home.activation.cloneDotfiles = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -d "${dotfilesDir}/.git" ]; then
      run ${pkgs.git}/bin/git clone --depth 1 https://github.org/aca/dotfiles "${dotfilesDir}"
    fi
  '';

  xdg.configFile."nvim".source = config.lib.file.mkOutOfStoreSymlink "${dotfilesDir}/.config/nvim";
  xdg.configFile."mpv".source = config.lib.file.mkOutOfStoreSymlink "${dotfilesDir}/.config/mpv";
}
