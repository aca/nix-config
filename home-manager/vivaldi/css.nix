{
  config,
  lib,
  pkgs,
  ...
}:
{
  # Vivaldi draws its own inset and rounded frame over the web page.
  xdg.configFile = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    "vivaldicss/borderless.css".text = ''
      #browser.auto-hide.unified-ui {
        padding: 0 !important;
      }

      #browser.unified-ui #webpage-stack {
        margin: 0 !important;
        padding: 0 !important;
      }

      #browser.unified-ui #webpage-stack::before,
      #browser.unified-ui #webpage-stack::after {
        content: none !important;
      }
    '';

  };

  home.file."${config.xdg.configHome}/vivaldicss/main.css".text = ''
    /* Keep the top edge hidden on hover when it only contains the window title. */
    #browser.mac.auto-hide.tabs-bottom .auto-hide-wrapper.top:has(> #titlebar:only-child) {
      display: none !important;
    }

    #tabs-tabbar-container.bottom .toolbar-tabbar-before:empty {
      display: none;
    }

    #tabs-tabbar-container.bottom .toolbar-tabbar-after {
      flex: 0 0 30%;
      min-width: 0;
      margin-left: auto;
    }

    /* Override Vivaldi's 300–460px address field limits. */
    #tabs-tabbar-container.bottom .toolbar-tabbar-after .UrlBar-AddressField {
      min-width: 0;
      max-width: none;
    }

    #tabs-tabbar-container.bottom .UrlBar-AddressField .toolbar-insideinput {
      display: none;
    }

    #browser:has(.webpageview.active webview[src="chrome://newtab/"]) #tabs-tabbar-container.bottom .UrlBar-AddressField {
      position: fixed;
      inset: 0;
      margin: auto;
      width: min(560px, 85vw);
      height: 44px;
      padding-inline: 12px;
      border-radius: 12px;

      .UrlBar-UrlField {
        font-size: 16px;
      }

      /* The bottom tab bar normally opens suggestions upward. */
      .OmniDropdown {
        top: calc(100% + 6px);
        bottom: auto;
        max-height: calc(50vh - 40px);
        padding: 4px;
      }
    }

    #panels-container.left {
      display: none !important;
    }

    #panels-container.left:has(.panel.downloads) {
      display: flex !important;
    }
  '';
}
