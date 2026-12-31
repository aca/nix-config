# JetBrains' official Kotlin LSP (github.com/Kotlin/kotlin-lsp), standalone
# "kotlin-server" archive. Not in nixpkgs; replaces the archived
# fwcd/kotlin-language-server. Ships its own JBR, so only patchelf is needed
# (nothing on darwin).
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeBinaryWrapper,
  unzip,
  zlib,
  freetype,
  alsa-lib,
  wayland,
  libxkbcommon,
  libGL,
  libx11,
  libxext,
  libxi,
  libxrender,
  libxtst,
}:
let
  version = "263.7084.0";
  srcs = {
    x86_64-linux = {
      url = "https://download.jetbrains.com/language-server/kotlin-server/${version}/kotlin-server-${version}.tar.gz";
      hash = "sha256-rgxLAeF6tzpKUienjqmebcvj5JlgAxWyJ1mk5M3dEd8=";
    };
    aarch64-linux = {
      url = "https://download.jetbrains.com/language-server/kotlin-server/${version}/kotlin-server-${version}-aarch64.tar.gz";
      hash = "sha256-RQq3wdgOSBBqpCm0jLQibYLKEqiiQARHrgI4Z5R4DKw=";
    };
    # .sit is a plain zip; rename so the unzip setup hook picks it up
    aarch64-darwin = {
      url = "https://download.jetbrains.com/language-server/kotlin-server/${version}/kotlin-server-${version}-aarch64.sit";
      name = "kotlin-server-${version}-aarch64.zip";
      hash = "sha256-tAO/ilS9RY47pnMc+KuzNAvgi0OcA1dt/AKxP682lLg=";
    };
  };
in
stdenv.mkDerivation {
  pname = "kotlin-lsp";
  inherit version;

  src = fetchurl srcs.${stdenv.hostPlatform.system};

  nativeBuildInputs = [
    makeBinaryWrapper
  ]
  ++ lib.optional stdenv.hostPlatform.isLinux autoPatchelfHook
  ++ lib.optional stdenv.hostPlatform.isDarwin unzip;

  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    stdenv.cc.cc.lib
    zlib
    freetype
    alsa-lib
    wayland
    libxkbcommon
    libGL
    libx11
    libxext
    libxi
    libxrender
    libxtst
  ];

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/kotlin-lsp $out/bin
    cp -r . $out/share/kotlin-lsp
    # lspconfig kotlin_lsp runs `intellij-server --stdio`
    makeBinaryWrapper $out/share/kotlin-lsp/bin/intellij-server $out/bin/intellij-server
    runHook postInstall
  '';

  meta = {
    description = "Official Kotlin language server by JetBrains";
    homepage = "https://github.com/Kotlin/kotlin-lsp";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = builtins.attrNames srcs;
    mainProgram = "intellij-server";
  };
}
