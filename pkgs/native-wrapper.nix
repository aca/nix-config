# For launchers that need runtime logic unsupported by makeBinaryWrapper.
{ stdenv, symlinkJoin, lib }:
{ package, bin, source, buildInputs ? [ ], defines ? { } }:
symlinkJoin {
  inherit (package) name meta;
  paths = [ package ];
  nativeBuildInputs = [ stdenv.cc ];
  inherit buildInputs;
  postBuild = ''
    unlink "$out/bin/${bin}"
    $CC -O2 -Wall -Werror -o "$out/bin/${bin}" ${source} \
      '-DPROGRAM="${package}/bin/${bin}"' \
      ${lib.escapeShellArgs (lib.mapAttrsToList (key: value: ''-D${key}="${value}"'') defines)} \
      ${lib.concatMapStringsSep " " (dep: "-l${dep.pname}") buildInputs}
  '';
}
