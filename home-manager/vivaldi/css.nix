{ config, ... }: {
  home.file."${config.xdg.configHome}/vivaldicss/main.css".text = ''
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

    #panels-container.left {
      display: none !important;
    }

    #panels-container.left:has(.panel.downloads) {
      display: flex !important;
    }
  '';
}
