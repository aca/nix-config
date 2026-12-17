# teleport v14 was dropped from nixpkgs (26.05 ships 16/17/18 only);
# repackage the upstream prebuilt binaries instead of building from source.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
}:
let
  version = "14.3.36";
  sources = {
    x86_64-linux = {
      arch = "amd64";
      hash = "sha256-Bm5kWntud5imbnX42vfDjfSEHxznQD9BI2L/xmj1kXo=";
    };
    aarch64-linux = {
      arch = "arm64";
      hash = "sha256-RXS3Jz2psuFoiIl+GcBQhN4SGRB/O3tOAfRUO+7TKFs=";
    };
  };
  src' = sources.${stdenv.hostPlatform.system};
in
stdenv.mkDerivation {
  pname = "teleport";
  inherit version;

  src = fetchurl {
    url = "https://cdn.teleport.dev/teleport-v${version}-linux-${src'.arch}-bin.tar.gz";
    inherit (src') hash;
  };

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [ stdenv.cc.cc.lib ];

  installPhase = ''
    install -Dm755 -t $out/bin tsh tctl teleport tbot
  '';

  meta = {
    homepage = "https://goteleport.com/";
    license = lib.licenses.agpl3Plus;
    platforms = builtins.attrNames sources;
    mainProgram = "tsh";
  };
}
