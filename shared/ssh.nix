{
  pkgs,
  lib,
  options,
  ...
}:
let
  nixbuildSSH = ''
    # GSSAPIAuthentication yes
    StrictHostKeyChecking no
    UserKnownHostsFile /dev/null
    # ForwardAgent yes
    ControlPath /tmp/ssh-control-%r@%h:%p
    ControlPersist yes
    TCPKeepAlive yes
    Compression yes
    ControlMaster auto

    ServerAliveInterval 15
    ServerAliveCountMax 3
    HostKeyAlgorithms +ssh-rsa
  '';
in
{
  # Deduplicate direct imports and legacy symlink paths.
  key = ./ssh.nix;
  config = lib.mkMerge [
    (lib.mkIf pkgs.stdenv.hostPlatform.isLinux (
      lib.optionalAttrs (options ? programs.ssh.extraConfig) {
        programs.ssh.extraConfig = nixbuildSSH;
      }
    ))
    (lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
      environment.etc."ssh/ssh_config.d/nixbuild".text = nixbuildSSH;
    })
  ];
}
