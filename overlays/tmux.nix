{ inputs }:
final: prev: {
  tmux-nightly = prev.tmux.overrideAttrs (old: {
    pname = "tmux";
    patches = [ ];
    src = prev.fetchFromGitHub {
      owner = "tmux";
      repo = "tmux";
      inherit (inputs.tmux) rev;
      hash = inputs.tmux.narHash;
    };
    # master reports "next-3.8"; the inherited version string (3.6a) no
    # longer matches, so skip nixpkgs' versionCheckPhase.
    doCheck = false;
    doInstallCheck = false;
    # master's configure on darwin aborts unless jemalloc is explicitly
    # enabled or disabled (macOS calloc(3) zeroing workaround).
    configureFlags =
      (old.configureFlags or [ ])
      ++ prev.lib.optionals prev.stdenv.hostPlatform.isDarwin [ "--disable-jemalloc" ];
  });
}
