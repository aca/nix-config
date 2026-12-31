{
  lib,
  rustPlatform,
  go,
  src,
}:
let
  inherit ((builtins.fromTOML (builtins.readFile "${src}/Cargo.toml")).package) version;
in
rustPlatform.buildRustPackage {
  pname = "rs-gopls";
  inherit version src;

  cargoLock.lockFile = "${src}/Cargo.lock";
  env.RS_GOPLS_GIT_SHA = src.rev;

  # Tests invoke go build and go test, which need a writable cache.
  nativeCheckInputs = [ go ];
  preCheck = ''
    export HOME="$TMPDIR"
  '';

  meta = {
    description = "Go language server written in Rust";
    homepage = "https://github.com/o0olele/rs-gopls";
    license = with lib.licenses; [
      mit
      asl20
    ];
    mainProgram = "rs-gopls";
  };
}
