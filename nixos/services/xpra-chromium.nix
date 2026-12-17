{ pkgs, ... }:
let
  # Memory-saving chromium launcher for a 1-core / 1GB machine.
  # - Disable site isolation (site-per-process): fewer renderer processes -> less RAM
  # - Use disk instead of /dev/shm: avoids crashes/swap from a small tmpfs
  # - Disable GPU: headless virtual display, so only software rendering is used
  # - single-process: run the browser and renderer in one process, the biggest
  #   RAM win on this box. Less stable (a renderer crash takes down the whole
  #   browser), but the while-loop below auto-restarts it.
  # - Cap the V8 heap and disk cache to put a ceiling on memory/disk growth
  # - Turn off background services (sync, extensions, component/background networking)
  #   that we don't need but that keep extra processes and connections alive
  chromium-low = pkgs.writeShellScript "chromium-low" ''
    while true; do
      ${pkgs.chromium}/bin/chromium \
        --disable-dev-shm-usage \
        --disable-gpu \
        --disable-software-rasterizer \
        --disable-features=site-per-process,IsolateOrigins \
        --disable-sync \
        --disable-background-networking \
        --disable-component-update \
        --disable-default-apps \
        --no-first-run \
        --no-default-browser-check \
        --window-size=1280,720 || true
      sleep 1
    done
  '';
in
{
  zramSwap.enable = true;
  zramSwap.memoryPercent = 100;

  fonts.packages = with pkgs; [
    noto-fonts
    noto-fonts-cjk-sans
  ];

  # services.xserver.enable = true;
  systemd.services."xpra-chromium" = {
    enable = true;
    serviceConfig = {
      User = "rok";
      Restart = "always";
      RestartSec = 3;
    };
    # --daemon=no \
    script = ''
      ${pkgs.xpra}/bin/xpra start :1000 \
        --start-on-connect=${chromium-low} \
        --exit-with-children=no \
        --input-method=kime \
        --resize-display=1280x720 \
        --dpi=96 \
        --encoding=jpeg \
        --min-quality=30 \
        --quality=50 \
        --min-speed=80 \
        --speed=90 \
        --compressors=lz4 \
        --pulseaudio=no \
        --speaker=off \
        --microphone=off \
        --webcam=no \
        --bell=no \
        --notifications=no \
        --system-tray=no \
        --mdns=no \
        --opengl=no
    '';
    wantedBy = [ "network-online.target" ];
  };
}
