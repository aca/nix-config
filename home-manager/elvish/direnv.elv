# Inlined `direnv hook elvish` (direnv.nix): no hook process at startup.
# Included only when programs.direnv is enabled; nix substitutes the binary path.
# No .envrc pre-check in elvish: a parent-dir walk costs more than the ~0.3ms
# direnv.nix spawn inside a project.
set edit:before-readline = [$@edit:before-readline {
  try {
    var code = (@direnv@ export elvish | slurp)
    if (not-eq $code '') { eval $code }
  } catch {
    # Nix failures are silent here; `direnv reload` shows them.
  }
}]
