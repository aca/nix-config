{ ... }:
{
  # sudo 로그 비활성화
  security.sudo.extraConfig = ''
    Defaults !syslog
    Defaults !logfile
  '';

  time.timeZone = "Asia/Seoul";
}
