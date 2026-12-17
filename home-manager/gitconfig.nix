{ config, ... }:
{
  home.file."${config.home.homeDirectory}/.gitconfig".text = builtins.readFile ./gitconfig;
  home.file."${config.home.homeDirectory}/.gitconfig.git.internal".text = ''
    [init]
        # for cgit to work
        defaultBranch = master
    [receive]
        # allow push into checked-out branch; updates the work tree,
        # refused if it has uncommitted changes
        denyCurrentBranch = updateInstead
  '';
}
