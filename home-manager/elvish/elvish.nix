{
  # Standalone Home Manager may omit osConfig.
  osConfig ? null,
  pkgs,
  lib,
  ...
}:
{
  home.file.".config/elvish/rc.elv".text = ''
    use str
    use re
  ''
  + lib.concatMapStrings builtins.readFile [
    ./rc.elv
    ./bind.elv
    ./interactive.elv
    ./prompt.elv
    ./qwer.elv
    ./smart-matcher.elv
    ./fish-completer.elv
  ]
  + ''
    fn cp {|@a| e:cp -v $@a}
    fn mv {|@a| e:mv -v $@a}
    fn grep {|@a| ${pkgs.coreutils}/bin/stdbuf -i0 -o0 -e0 ${pkgs.gnugrep}/bin/grep $@a}
    fn f {|@a| cd (${pkgs.vifm}/bin/vifm $@a --choose-dir -)}
  ''
  + (
    if pkgs.stdenv.hostPlatform.isDarwin then
      ''
        fn l {|@a| ${pkgs.coreutils}/bin/ls -1G $@a }
        fn ll {|@a| ${pkgs.coreutils}/bin/ls -1aG $@a }
      ''
    else
      ''
        fn l {|@a| ${pkgs.coreutils}/bin/ls -1 --color=auto $@a }
        fn ll {|@a| ${pkgs.coreutils}/bin/ls -1al --color=auto $@a }
      ''
  )
  + (builtins.readFile ./ghostty.elv)
  + lib.optionalString (osConfig != null && osConfig.programs.direnv.enable) (
    builtins.replaceStrings [ "@direnv@" ] [ "${osConfig.programs.direnv.package}/bin/direnv" ] (
      builtins.readFile ./direnv.elv
    )
  );
}
