{ pkgs, ... }: {
  environment.systemPackages = [
    # pkgs.ffmpeg-full
    pkgs.wine-wayland
  ];
}
