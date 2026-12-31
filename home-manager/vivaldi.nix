{
  config,
  pkgs,
  lib,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  profileRoot =
    if isDarwin then
      "${config.home.homeDirectory}/Library/Application Support/Vivaldi"
    else
      "${config.xdg.configHome}/vivaldi";
  chromeRoot =
    if isDarwin then
      "${config.home.homeDirectory}/Library/Application Support/Google/Chrome"
    else
      "${config.xdg.configHome}/google-chrome";
  downloadHost = pkgs.writeShellScript "rok-download" ''
    export PATH=${pkgs.tmux}/bin:${pkgs.curl.bin}/bin:$PATH
    exec ${pkgs.python3}/bin/python3 ${../chrome/native/download.py} "$@"
  '';
  downloadManifest.text = builtins.toJSON {
    name = "rok.download";
    description = "Download files in tmux";
    path = toString downloadHost;
    type = "stdio";
    # Bound to the public key in chrome/manifest.json.
    allowed_origins = [ "chrome-extension://lahbboplicndgfogafibhpbpaedjneih/" ];
  };

  # Stable IDs of Vivaldi's built-in search providers.
  google = "485bf7d3-0215-45af-87dc-538868000001";
  bing = "485bf7d3-0215-45af-87dc-538868000003";
  extensions = [
    "ddkjiahejlhfcafbddmgiahcphecmpfh" # uBlock Origin Lite
    "mpiodijhokgodhhofbcjdecpffjipkle" # SingleFile
  ];
in
{
  imports = [
    ./vivaldi/css.nix # vivaldicss/main.css
    ./vivaldi/darwin.nix
  ];

  home.packages = lib.optional pkgs.stdenv.hostPlatform.isLinux (
    pkgs.callPackage ./vivaldi/linux.nix { }
  );
  home.sessionVariables.BROWSER = lib.mkDefault "vivaldi";

  home.activation.rokExtension = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run ${pkgs.python3}/bin/python3 ${./vivaldi/install-extension.py} \
      ${../chrome} ${lib.escapeShellArg profileRoot}
  '';

  # Let Vivaldi install and update extensions in the main user-data directory.
  home.file =
    lib.listToAttrs (
      map (id: {
        name = "${profileRoot}/External Extensions/${id}.json";
        value.text = builtins.toJSON {
          external_update_url = "https://clients2.google.com/service/update2/crx";
        };
      }) extensions
    )
    // {
      "${profileRoot}/NativeMessagingHosts/rok.download.json" = downloadManifest;
      "${chromeRoot}/NativeMessagingHosts/rok.download.json" = downloadManifest;
    };

  xdg.configFile."vivaldi-settings.json".text = builtins.toJSON {
    inherit profileRoot;
    experiments = [ "vivaldi-css-mods@1" ];
    localState = lib.optionalAttrs isDarwin {
      performance_tuning = {
        battery_saver_mode.state = 3; # Always Save Energy
        high_efficiency_mode = {
          state = 2; # Enable automatic tab hibernation
          aggressiveness = 2; # Maximum Savings
        };
      };
    };
    # Turn off the built-in ad blocker; uBlock Origin Lite does the blocking.
    # The key must be null: Vivaldi falls back to blocking when it is absent.
    adBlockState."ad-blocking"."global-blocking-category" = null;
    shortcuts = {
      COMMAND_TOGGLE_PANEL = [ "ctrl+shift+p" ];
      COMMAND_DEVTOOLS_CONSOLE = [ ];
    };
    preferences = {
      default_search_provider = {
        guid_private = google;
        guid_search_field = google;
        guid_search_field_private = google;
        guid_speeddials = google;
        guid_speeddials_private = google;
        guid_image = bing;
      };
      intl = {
        accept_languages = "en-US,en,ko";
        selected_languages = "en-US,en,ko";
      };
      translate.enabled = true;
      translate_blocked_languages = [
        "en"
        "ko"
      ];
      vivaldi = {
        appearance.css_ui_mods_directory = "${config.xdg.configHome}/vivaldicss";
        address_bar.visible = false;
        bookmarks.bar.visible = false;
        auto_hide = {
          enabled = true;
          address_bar = false;
          bookmarks_bar = false;
          panel = false;
          status_bar = false;
          tab_bar = false;
        };
        tabs = {
          activation.prefer_related = false;
          bar.position = 3; # Bottom
          confirm_closing_tabs = false;
          focus_webview = false; # Focus the address field on new tabs
          new_page.link = 3; # Extension (chrome/newtab.html)
          show_close_button = false;
          stacking.mode = 3; # Accordion
          visible = true;
        };
        toolbars = {
          tabbar_before = [ ];
          tabbar_after = [ "AddressField" ];
        };
        panels = {
          as_overlay.enabled = true;
          position = 0; # Left
          show_close_button = false;
          show_folder_badge = false;
          show_toggle = false;
          window_defaults = {
            barVisible = true;
            contentVisible = false;
            selectedPanel = "PanelDownloads";
            width = 260;
          };
        };
        status_bar = {
          display = 2; # Overlay
          minimized = 1;
        };
        theme.schedule.o_s = {
          light = "Vivaldi2";
          dark = "Vivaldi2";
        };
        downloads = {
          avoid_target_filenamecollisions_when_saving_as = false;
          open_panel_on_new = false;
          start_automatically = true;
          update_default_download_when_saving_as = true;
        };
        keyboard.shortcuts.alt_opens_menu = false;
        quick_commands.show_calculator = false;
        show_extensions_banner = false;
        startpage.navigation = 1;
        startup = {
          check_is_default = false;
          has_seen_welcome_page = true;
        };
        system.show_exit_confirmation_dialog = false;
        translate = {
          enabled = true;
          target_language = "ko";
        };
      };
    };
  };
}
