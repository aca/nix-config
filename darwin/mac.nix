# Common macOS settings (nix-darwin). Import it and set system.primaryUser.
# Needs this flake's inputs as specialArgs.inputs.
#
# Every service listed in `disabled` is turned off. Comment a line out and
# switch to turn it back on. With SIP on, running services can't be stopped, so
# changes take effect after a reboot. Turning one back on always needs a reboot.
{ config, lib, pkgs, inputs, ... }:
let
  # user/ is a LaunchAgent, system/ a LaunchDaemon. The com.apple. prefix is omitted.
  # Never add trustd, tccd, syspolicyd, securityd, configd, opendirectoryd,
  # runningboardd or WindowServer: login, HTTPS or launching programs can break.
  # Leave cloudd on: other services keep retrying without it.
  disabled = [
    # iCloud Drive와 동기화
    "user/bird" "user/icloudwebd" "user/iCloudNotificationAgent" "user/iCloudUserNotificationsd"
    "user/cloudsettingssyncagent" "user/syncdefaultsd" "user/protectedcloudstorage.protectedcloudkeysyncing"
    "user/SecureBackupDaemon" "user/transparencyd" "user/swtransparencyd" "user/replicatord"
    "user/networkserviceproxy" # Private Relay

    # 나의 찾기
    "user/findmy.findmylocateagent" "user/findmymacmessenger"
    "user/icloud.findmydeviced.findmydevice-user-agent" "user/icloud.searchpartyuseragent"
    "system/findmymacd" "system/findmy.findmybeaconingd" "system/icloud.findmydeviced" "system/icloud.searchpartyd"

    # Siri, Apple Intelligence
    "user/assistantd" "user/assistant_cdmd" "user/assistant_service" "user/siriactionsd" "user/siriappintentsd"
    "user/siriinferenced" "user/siriknowledged" "user/sirittsd" "user/SiriTTSTrainingAgent" "user/siriusergroundingd"
    "user/siri.context.service" "user/campo" "user/generativeexperiencesd" "user/GenerativeFunctions.agentstored"
    "user/intelligencecontextd" "user/intelligenceflowd" "user/intelligenceplatformd" "user/intelligencetasksd"
    "user/knowledgeconstructiond" "user/ModelCatalogAgent" "user/parsecd" "user/parsec-fbf" "user/privatecloudcomputed"
    "user/proactived" "user/proactiveeventtrackerd" "user/suggestd" "user/textunderstandingd"
    "user/visualintelligenced" "user/voicebankingd" "user/imageplaygroundd" "user/triald" "user/mlhostd" "user/ciphermld"
    "system/modelmanagerd" "system/modelcatalogd" "system/corespeechd_system" "system/triald.system"

    # 사용 습관 학습과 추천
    "user/knowledge-agent" "user/duetexpertd" "user/ContextStoreAgent" "user/routined" "user/recentsd"
    "user/synapse.contentlinkingd" "user/liveactivitiesd" "user/biomesyncd" "system/coreduetd"

    # 앱
    "user/photoanalysisd" "user/photolibraryd" "user/cloudphotod" "user/mediaanalysisd" # 사진
    "user/itunescloudd" "user/AMPLibraryAgent" "user/AMPArtworkAgent" # 음악
    "user/homed" "user/homeenergyd" "user/homeeventsd" # 홈
    "user/weatherd" "user/tipsd" "user/financed" "user/newsd" # 날씨, 팁, 주식, 뉴스
    "user/email.maild" "user/icloudmailagent" # 메일
    "user/calaccessd" "user/remindd" "user/dataaccess.dataaccessd" # 캘린더, 미리 알림
    "user/Maps.mapspushd" "user/Maps.mapssyncd" "user/maps.destinationd" # 지도
    "user/translationd" # 번역
    "user/passd" "system/nfcd" "system/seld" "system/nearbyd" # Apple Pay, NFC, UWB
    "system/GameController.gamecontrollerd" "system/gamepolicyd" # 게임 컨트롤러

    # 메시지, FaceTime
    "user/imagent" "user/imcore.imtransferagent" "user/stickersd" "user/StatusKitAgent" "user/sociallayerd"
    "user/businessservicesd" "user/telephonyutilities.callservicesd" "user/identityservicesd" "user/amsengagementd"
    "user/CallHistorySyncHelper" "user/facetimemessagestored" "user/imautomatichistorydeletionagent"

    # 스크린 타임, 가족 공유
    "user/ScreenTimeAgent" "user/ScreenTimeSettingsAgent" "user/UsageTrackingAgent" "user/askpermissiond"
    "user/AskPermissionUI" "user/familycircled" "user/familynotificationd" "user/familycontrols.useragent"
    "user/FamilyControlsAgent" "user/ManagedSettingsAgent" "user/studentd" "user/assessmentagent" "system/familycontrols"

    # AirPlay 수신, iPhone 카메라 연동과 동기화
    "user/AirPlayReceiverLaunchAgent" "user/AirPlayUIAgent"
    "user/cmio.ContinuityCaptureAgent" "user/AMPDeviceDiscoveryAgent"

    # 분석 전송, 광고 (크래시 리포트는 남는다)
    "user/analyticsagent" "user/inputanalyticsd" "user/geoanalyticsd" "user/feedbackd" "user/metrickitd"
    "user/dprivacyd" "user/ndoagent" "system/dprivacyd" "system/audioanalyticsd" "system/cloudtelemetryd"
    "system/rtcreportingd" "system/SubmitDiagInfo"
    "user/ap.promotedcontentd" "user/ap.adprivacyd" "system/adid"

    # NetBIOS, Kerberos 서버
    "system/netbiosd" "system/Kerberos.kdc"

    # ---- 아래는 기본으로 켜 둔다. 끄려면 주석을 푼다. ----

    # AirDrop, Handoff
    # "user/sharingd" "user/rapportd" "user/intelligentroutingd" "system/rapportd"

    # App Store
    # "user/appstoreagent" "user/amsaccountsd" "user/amsondevicestoraged" "user/appplaceholdersyncd"
    # "system/appstored" "system/AppStoreDaemon.StorePrivilegedODRService"

    # Apple 푸시 알림
    # "system/apsd"

    # 알림 배너, 알림 센터, 집중 모드
    # "user/notificationcenterui.agent" "user/usernoted" "user/usernotificationsd" "user/donotdisturbd"

    # 위젯, 제어 센터 일부
    # "user/chronod"

    # Spotlight (색인은 sudo mdutil -a -i off 로 따로 끈다)
    # "user/Spotlight" "user/corespotlightd" "user/managedcorespotlightd" "user/corespotlightservice"
    # "user/spotlightknowledged" "user/spotlightknowledged.importer" "user/spotlightknowledged.updater"
    # "user/metadata.mdbulkimport" "user/metadata.mdwrite" "user/hybridsearchd" "system/metadata.mds"

    # Time Machine
    # "system/backupd" "system/backupd-helper"

    # 화면 공유, 원격 관리 (SSH는 별개)
    # "user/RemoteDesktop.agent" "user/screensharing.agent" "user/screensharing.menuextra"
    # "user/screensharing.MessagesAgent" "user/ssinvitationagent" "user/screensharing.liveactivityextra"
    # "system/screensharing" "system/RemoteDesktop.PrivilegeProxy"

    # 위치 서비스, 자동 시간대
    # "user/CoreLocationAgent" "user/geodMachServiceBridge" "system/locationd"

    # 블루투스
    # "system/bluetoothd"

    # macOS 업데이트 (보안 업데이트도 오지 않는다)
    # "user/SoftwareUpdateNotificationManager" "user/betaenrollmentagent"
    # "system/softwareupdated" "system/mobile.softwareupdated" "system/mobileassetd" "system/betaenrollmentd"
  ];
in
{
  imports = [
    inputs.nix-plist-manager.darwinModules.default
    ../shared/vivaldi.nix
  ];

  programs.nix-plist-manager = {
    enable = true;
    options.applications.systemSettings = {
      general.sharing = {
        fileSharing = false;
        printerSharing = false;
        contentCaching = false;
        remoteApplicationScripting = false;
      };
      privacyAndSecurity.analyticsAndImprovements = {
        shareMacAnalytics = false;
        shareWithAppDevelopers = false;
      };
    };
  };

  # The server stays locked with the lid closed.
  system.defaults.CustomSystemPreferences."/Library/Preferences/com.apple.loginwindow".UsesLargeDateTime = false;
  system.defaults.CustomUserPreferences."com.apple.loginwindow".UsesLargeDateTime = false;

  system.defaults = {
    NSGlobalDomain = {
      InitialKeyRepeat = 15; # 225 ms
      KeyRepeat = 2; # 30 ms
      ApplePressAndHoldEnabled = false; # a held key repeats instead of offering accents
      AppleShowAllExtensions = true;
      NSAutomaticWindowAnimationsEnabled = false;
      NSDocumentSaveNewDocumentsToCloud = false;
      "com.apple.mouse.tapBehavior" = 1;
    };
    finder = {
      _FXSortFoldersFirst = true;
      FXDefaultSearchScope = "SCcf"; # the current folder
      FXEnableExtensionChangeWarning = false;
      ShowPathbar = true;
    };
    screencapture.disable-shadow = true;
    screencapture.show-thumbnail = false;
    trackpad.Clicking = true;
    LaunchServices.LSQuarantine = false; # no "downloaded from the internet" check
    CustomUserPreferences = {
      # Square AppKit corners. A radius of zero restores the system default.
      NSGlobalDomain.NSConvolutionOverride1 = 0.01; # windows
      NSGlobalDomain.NSConvolutionOverride2 = 0.01; # utility panels
      NSGlobalDomain."com.apple.mouse.linear" = true; # no pointer acceleration
      NSGlobalDomain."com.apple.sound.uiaudio.enabled" = 0;
      NSGlobalDomain.TSMLanguageIndicatorEnabled = false; # popup at the cursor on input source change
      "com.apple.finder".DisableAllAnimations = true;
      "com.apple.desktopservices".DSDontWriteNetworkStores = true;
    };
  };

  system.startup.chime = false;

  environment.systemPackages = [
    pkgs.ghostty-bin.terminfo
    pkgs.google-chrome # unfree, allowed by overlay.nix
  ];

  # The state file remembers what was disabled, so removed lines are enabled again.
  system.activationScripts.extraActivation.text = ''
    mac_state=/var/db/mac-nix-disabled
    mac_disabled=${pkgs.writeText "mac-disabled" (lib.concatLines disabled)}
    mac_uid=$(/usr/bin/id -u ${config.system.primaryUser})
    mac_target() { # user/x or system/x, domain of user services
      case $1 in
        user/*) echo "$2/$mac_uid/com.apple.''${1#user/}" ;;
        system/*) echo "system/com.apple.''${1#system/}" ;;
      esac
    }
    if [[ -e $mac_state ]]; then
      while read -r svc; do
        /usr/bin/grep -qxF "$svc" "$mac_disabled" && continue
        echo "enabling $svc after reboot"
        /bin/launchctl enable "$(mac_target "$svc" user)" || true
      done < "$mac_state"
    fi
    while read -r svc; do
      /bin/launchctl disable "$(mac_target "$svc" user)" || echo "could not disable $svc" >&2
      # Fails when it isn't running, or while SIP is on.
      /bin/launchctl bootout "$(mac_target "$svc" gui)" >/dev/null 2>&1 || true
    done < "$mac_disabled"
    /usr/bin/install -m 644 "$mac_disabled" "$mac_state"
  '';
}
