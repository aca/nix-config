{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.local.kanata;
  linuxCompatAppIdsArg = lib.concatStringsSep "," cfg.linuxCompatAppIds;
  linuxCompatAppVirtualKeys = lib.concatMapStringsSep "\n" (
    id: "      ${id} nop0"
  ) cfg.linuxCompatAppIds;
  linuxCompatAppConditions = lib.concatMapStringsSep "\n" (
    id: "          (input virtual ${id})"
  ) cfg.linuxCompatAppIds;

  kanataVkAgent = pkgs.stdenvNoCC.mkDerivation {
    pname = "kanata-vk-agent";
    version = "0.1.0";
    src = pkgs.fetchurl {
      url = "https://github.com/devsunb/kanata-vk-agent/releases/download/v0.1.0/kanata-vk-agent_aarch64.tar.gz";
      hash = "sha256-Vum45YJVLOL+Bar9/vFWbDWzsoNlCjbpiuGOeTr1pYk=";
    };
    sourceRoot = ".";
    installPhase = ''
      runHook preInstall
      install -Dm755 kanata-vk-agent "$out/bin/kanata-vk-agent"
      runHook postInstall
    '';
  };

  kanataConfig = pkgs.writeText "kanata.kbd" ''
        ;; Left Command uses Right Control as a carrier only while UTM is frontmost;
        ;; the guest maps that carrier back to Win/Super. Right Command stays macOS
        ;; Command, and Left Command is also normal Command outside UTM.
        (defcfg
          process-unmapped-keys yes
          macos-dev-names-exclude (
            "Karabiner DriverKit VirtualHIDKeyboard 1.8.0"
          )
        )

        (defsrc)

        ;; kanata-vk-agent holds exactly one of these keys while a matching app is
        ;; frontmost. Caps Lock becomes Control there, and Command elsewhere.
        (defvirtualkeys
    ${linuxCompatAppVirtualKeys}
        )

        (defalias
          caps-app (switch
            ((or
    ${linuxCompatAppConditions}
            )) lctl break
            () lmet break
          )

          lcmd-app (switch
            ((input virtual com.utmapp.UTM)) rctl break
            () lmet break
          )
        )

        (deflayermap (base)
          caps @caps-app
          fn (layer-while-held fn-layer)
          lmet @lcmd-app
          rmet lmet
        )

        ;; Replaces Karabiner's fn+number-row function-key rule.
        (deflayermap (fn-layer)
          1 f1
          2 f2
          3 f3
          4 f4
          5 f5
          6 f6
          7 f7
          8 f8
          9 f9
          0 f10
          - f11
          = f12
          ___ _
        )
  '';
in
{
  options.local.kanata = {
    user = lib.mkOption {
      type = lib.types.str;
      default = "rok";
      description = "macOS user whose Karabiner-Elements agents are disabled.";
    };
    linuxCompatAppIds = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      description = "Bundle IDs of apps where Caps Lock acts as Control (Linux-style) instead of Command.";
      default = [
        "com.apple.Terminal"
        "com.googlecode.iterm2"
        "com.jetbrains.datagrip"
        "com.microsoft.VSCode"
        "com.mitchellh.ghostty"
        "com.mitchellh.ghostty.debug"
        "com.utmapp.UTM"
        "com.vmware.fusion"
        "net.kovidgoyal.kitty"
        "io.alacritty"
        "org.alacritty"
        "org.qt-project.Qt.QtWebEngineCore"
      ];
    };
  };

  config = {
    # Kanata needs root on macOS to access the Karabiner VirtualHID daemon.
    launchd.daemons.kanata.command = lib.escapeShellArgs [
      "${pkgs.kanata}/bin/kanata"
      "--nodelay"
      "--no-wait"
      "--release-grab-on-lock"
      "--quiet"
      "--port"
      "127.0.0.1:5829"
      "--cfg"
      "${kanataConfig}"
    ];

    launchd.daemons.kanata.serviceConfig = {
      UserName = "root";
      RunAtLoad = true;
      KeepAlive = true;
      ThrottleInterval = 5;
      StandardOutPath = "/dev/null";
      StandardErrorPath = "/var/log/kanata-err.log";
    };

    launchd.user.agents.kanata-vk-agent.command = lib.escapeShellArgs [
      "${kanataVkAgent}/bin/kanata-vk-agent"
      "--port"
      "5829"
      "--bundle-ids"
      linuxCompatAppIdsArg
    ];

    launchd.user.agents.kanata-vk-agent.serviceConfig = {
      RunAtLoad = true;
      KeepAlive = true;
      ThrottleInterval = 5;
      StandardOutPath = "/dev/null";
      StandardErrorPath = "/tmp/kanata-vk-agent.log";
    };

    # Karabiner-Elements cannot grab the same keyboard as Kanata. Keep only its
    # standalone VirtualHID system daemon, which Kanata requires for output.
    system.activationScripts.extraActivation.text = ''
      user_id=$(/usr/bin/id -u ${cfg.user})
      for label in \
        org.pqrs.service.agent.Karabiner-Core-Service \
        org.pqrs.service.agent.karabiner_console_user_server \
        org.pqrs.service.agent.karabiner_session_monitor \
        org.pqrs.service.agent.Karabiner-NotificationWindow \
        org.pqrs.service.agent.Karabiner-Menu; do
        /bin/launchctl disable "gui/$user_id/$label" || true
        /bin/launchctl bootout "gui/$user_id/$label" 2>/dev/null || true
      done

      /bin/launchctl disable system/org.pqrs.service.daemon.Karabiner-Core-Service || true
      /bin/launchctl bootout system/org.pqrs.service.daemon.Karabiner-Core-Service 2>/dev/null || true
    '';
  };
}
