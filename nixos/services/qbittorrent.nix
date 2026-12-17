{
  config,
  pkgs,
  lib,
  ...
}:
rec {
  services.qbittorrent.user = "rok";
  services.qbittorrent.group = "qbittorrent";

  systemd.services.qbittorrent.serviceConfig.ProtectHome = lib.mkForce "false";

  # 모듈의 ExecStartPre(serverConfig → qBittorrent.conf 덮어쓰기) 뒤에 실행.
  # 인터페이스를 비워두면 libtorrent 가 tailscale0 포함 모든 인터페이스로 나가서
  # exit node 없는 호스트에선 절반이 타임아웃 → 디폴트 라우트 인터페이스로 고정.
  systemd.services.qbittorrent.serviceConfig.ExecStartPre = lib.mkAfter [
    (pkgs.writeShellScript "qbittorrent-set-interface" ''
      conf="${config.services.qbittorrent.profileDir}/qBittorrent/config/qBittorrent.conf"
      iface=$(${pkgs.iproute2}/bin/ip -4 route show default | ${pkgs.gawk}/bin/awk '{print $5; exit}')
      [ -n "$iface" ] || exit 0
      ${pkgs.gnused}/bin/sed -i "/^\[BitTorrent\]/a Session\\\\Interface=$iface\nSession\\\\InterfaceName=$iface" "$conf"
    '')
  ];

  systemd.services.qbittorrent-restart = {
    description = "Restart qbittorrent service";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${config.systemd.package}/bin/systemctl restart qbittorrent.service";
    };
  };
  systemd.timers.qbittorrent-restart = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "4h";
      OnUnitActiveSec = "4h";
    };
  };

  systemd.services.qbittorrent.serviceConfig.Nice = 19;
  # too much
  # systemd.services.qbittorrent.serviceConfig.CPUSchedulingPolicy = "idle";
  systemd.services.qbittorrent.serviceConfig.IOSchedulingClass = "idle";
  services.qbittorrent.webuiPort = 8080;
  services.qbittorrent.enable = true;
  # services.qbittorrent.package = pkgs.qbittorrent-enhanced;
  services.qbittorrent.serverConfig = {
    BitTorrent = {
      Session = {
        AddExtensionToIncompleteFiles = true;
        AddTorrentToTopOfQueue = true;
        AddTorrentStopped = true;
        QueueingSystemEnabled = false;
        AddTrackersFromURLEnabled = true;
        TempPath = "/home/rok/tor";
        TempPathEnabled = true;
        TorrentExportDirectory = "/home/rok/tor.torrent/tmp";
        FinishedTorrentExportDirectory = "/home/rok/tor.torrent/complete";
        ResumeDataStorageType = "SQLite";
        TorrentStopCondition = "FilesChecked";
        AdditionalTrackersURL = "https://fastly.jsdelivr.net/gh/XIU2/TrackersListCollection/all.txt";
        DefaultSavePath = "/home/rok/Downloads";
        MaxUploads = 1;
        MaxUploadsPerTorrent = 1;

        uTPRateLimited = true;
        IgnoreLimitsOnLAN = true;
        IncludeOverheadInLimits = true;
        GlobalUPSpeedLimit = 500;

        ExcludedFileNamesEnabled = true;
        ExcludedFileNames = "*.txt, *.url";
      };
    };
    AutoRun = {
      enabled = true;
      program = ''
        "/run/current-system/sw/bin/curl -d \"hashes=%I&deleteFiles=false\"  \"http://localhost:8080/api/v2/torrents/delete\""
      '';
      # program = "/run/current-system/sw/bin/curl -d 'hashes=%I' 'http://localhost:8080/api/v2/torrents/delete'";
    };
    Core = {
      AutoDeleteAddedTorrentFile = "Never";
    };
    Preferences = {
      WebUI = {
        AuthSubnetWhitelist = "100.0.0.0/8";
        AuthSubnetWhitelistEnabled = true;
        LocalHostAuth = false;
      };
      Advanced = {
        RecheckOnCompletion = true;
      };
    };
  };
}
