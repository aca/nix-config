{
  lib,
  stdenvNoCC,
  fetchurl,
  _7zz,
}:
# The released app, not a local build: it is notarized and includes shoed for
# Linux, which Shoe installs on the machines it reaches over SSH.
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "shoe";
  version = "1.2.4";

  src = fetchurl {
    url = "https://github.com/gobijan/shoe/releases/download/v${finalAttrs.version}/Shoe-${finalAttrs.version}.dmg";
    hash = "sha256-taZ8Dyi34yczww+QG7lUgCZtnCGDFqtOVGCG6EfwN/E=";
  };

  # undmg does not support this image.
  nativeBuildInputs = [ _7zz ];
  sourceRoot = ".";
  unpackPhase = ''
    runHook preUnpack
    # Skip extended attributes, which 7zz writes as name:attribute files.
    7zz x -snld $src -xr'!*:*'
    runHook postUnpack
  '';

  # Any change to the bundle breaks its signature.
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/Applications $out/bin
    cp -R */Shoe.app $out/Applications/
    for exe in shoe shoeclient; do
      ln -s $out/Applications/Shoe.app/Contents/MacOS/$exe $out/bin/$exe
    done
    runHook postInstall
  '';

  meta = {
    description = "Persistent terminal emulator and multiplexer for macOS, based on foot";
    homepage = "https://github.com/gobijan/shoe";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = lib.platforms.darwin;
    mainProgram = "shoe";
  };
})
