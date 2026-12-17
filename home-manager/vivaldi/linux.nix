{
  fetchurl,
  python3,
  runCommand,
  squashfs-tools,
  stdenv,
  vivaldi-ffmpeg-codecs,
  vivaldi,
  writeShellScript,
}:
let
  flags = import ./launch.nix;

  # Vivaldi 8.3's update-ffmpeg selects snap 120 on x86_64 Linux.
  # nixpkgs' vivaldi-ffmpeg-codecs still uses the older snap 118.
  snap = fetchurl {
    url = "https://api.snapcraft.io/api/v1/snaps/download/XXzVIXswXKHqlUATPqGCj2w2l7BxosS8_120.snap";
    hash = "sha256-9UED3F3emp71xP7KZ6Uxdpu1xjkHNXapjRsykn3T50I=";
  };
  codecs = runCommand "vivaldi-ffmpeg-127365" { } ''
    mkdir -p "$out/lib"
    ${squashfs-tools}/bin/unsquashfs -cat ${snap} \
      chromium-ffmpeg-127365/chromium-ffmpeg/libffmpeg.so > "$out/lib/libffmpeg.so"
  '';
  browser = vivaldi.override {
    proprietaryCodecs = true;
    vivaldi-ffmpeg-codecs = if stdenv.hostPlatform.isx86_64 then codecs else vivaldi-ffmpeg-codecs;
  };
  launcher = writeShellScript "vivaldi" ''
    VIVALDI_PREFS_DEFINITIONS=${browser}/opt/vivaldi/resources/vivaldi/prefs_definitions.json \
      ${python3}/bin/python3 ${./vivaldi-settings.py} "$@" || echo "Could not apply managed Vivaldi settings" >&2
    exec ${browser}/bin/vivaldi ${flags} "$@"
  '';
in
# The desktop entry uses "Exec=vivaldi" so GUI launches also go through the wrapper.
runCommand "vivaldi" { meta.mainProgram = "vivaldi"; } ''
  mkdir -p "$out/bin"
  ln -s ${launcher} "$out/bin/vivaldi"
  ln -s ${browser}/share "$out/share"
''
