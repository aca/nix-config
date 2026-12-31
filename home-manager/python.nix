# User-level Python that behaves like on a conventional distro, backed by uv.
#
# How it works
#   `python`/`python3`/`py` are one tiny static Zig binary (python-dispatch.zig,
#   ~4KB, raw syscalls, no libc, ~80us dispatch overhead) that picks an
#   interpreter per invocation:
#
#     1. $VIRTUAL_ENV set          -> exec $VIRTUAL_ENV/bin/python
#     2. uv project found          -> walk up from $PWD looking for
#                                     uv.lock / pyproject.toml, then:
#        a. <proj>/.venv exists    -> exec <proj>/.venv/bin/python directly
#                                     (fast path: no uv, no syncing, no writes)
#        b. no .venv yet           -> exec `uv run --project <proj> python`,
#                                     which creates the venv once.
#     In both uv cases UV_PYTHON_PREFERENCE=only-managed keeps uv from
#     picking this dispatcher off PATH and recursing into itself.
#     3. user venv exists          -> exec ~/.local/share/python-user/bin/python
#                                     (created by `pip`, see below)
#     4. otherwise                 -> exec `uv run --no-project python`
#                                     (uv-managed CPython, downloaded once).
#                                     Not nixpkgs python3: it loads extension
#                                     modules through the nix loader, which
#                                     ignores nix-ld, so pip-installed wheels
#                                     fail (libstdc++.so.6 not found).
#
#   The dispatcher execs with argv[0] set to the real interpreter path so
#   sys.executable never points at the dispatcher (otherwise `python -m venv`
#   would create venvs symlinking the dispatcher).
#
#   `pip`/`pip3` outside an activated venv act like `pip install --user` on a
#   conventional distro: they manage ~/.local/share/python-user (a venv on
#   uv-managed CPython, created on first use) and symlink the installed
#   commands into ~/.local/bin. The venv's bin/ is not put on PATH because
#   its python would shadow the dispatcher.
#
#   uv-managed CPython builds and manylinux wheels are ordinary dynamically
#   linked ELF binaries that expect /lib64/ld-linux-x86-64.so.2, which NixOS
#   does not provide. nix-ld installs a shim at that loader path and resolves
#   shared libraries from programs.nix-ld.libraries, so .venv/bin/python runs
#   natively - from a shell, an IDE, or a shebang - with no FHS wrapper.
#   nix-ld is a NixOS option; the host config must enable it and list the
#   libraries (see servers/root.nix).
#
# Caveats
#   - The .venv fast path skips `uv sync`: after editing pyproject.toml, run
#     `uv sync` (or `uv run`) once to pick up dependency changes.
#   - Building sdists needs a compiler/headers; use an ad-hoc nix-shell.
#     Wheels (the common case) just work via nix-ld.
#   - Dispatch is cwd-sensitive: a `#!/usr/bin/env python3` script run inside
#     a uv project gets that project's interpreter. Use an explicit interpreter
#     path in shebangs of system scripts.
{
  pkgs,
  ...
}:
let
  pythonDispatch = pkgs.callPackage ../pkgs/python-dispatch/python-dispatch.nix { };

  pip = pkgs.writeShellScriptBin "pip" ''
    if [ -n "''${VIRTUAL_ENV:-}" ]; then
      exec "$VIRTUAL_ENV/bin/python" -m pip "$@"
    fi

    venv="$HOME/.local/share/python-user"
    bin="$HOME/.local/bin"
    if [ ! -x "$venv/bin/python" ]; then
      UV_PYTHON_PREFERENCE=only-managed ${pkgs.uv}/bin/uv venv -q --seed "$venv" || exit
    fi
    "$venv/bin/python" -m pip "$@" || exit

    # expose installed commands, skip existing files
    mkdir -p "$bin"
    for f in "$venv"/bin/*; do
      case ''${f##*/} in pip*) continue ;; esac
      head -c 256 "$f" 2>/dev/null | grep -q "^#!$venv/bin/python" || continue
      [ -e "$bin/''${f##*/}" ] || [ -L "$bin/''${f##*/}" ] || ln -s "$f" "$bin/"
    done
    # drop links to uninstalled commands
    for l in "$bin"/*; do
      [ -L "$l" ] && [ ! -e "$l" ] || continue
      case $(readlink "$l") in "$venv"/bin/*) rm "$l" ;; esac
    done
  '';
in
{
  home.packages = with pkgs; [
    uv

    pythonDispatch
    pip
    (pkgs.runCommand "pip3" { } "mkdir -p $out/bin && ln -s ${pip}/bin/pip $out/bin/pip3")
  ];
}
