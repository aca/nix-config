{ lib, ... }:
let
  # Drop vifm comment lines (those whose first character is `"`)
  # so the generated config is smaller and parses slightly faster.
  # Lines with leading whitespace are left untouched.
  stripComments =
    text:
    lib.concatStringsSep "\n" (
      builtins.filter (line: builtins.match "\"[^\n]*" line == null) (lib.splitString "\n" text)
    );
  readConfig = path: stripComments (builtins.readFile path);
in
{
  # Wrap vifm so every user gets this vifmrc without home-manager.
  # MYVIFMRC takes precedence over $VIFM/vifmrc (~/.config/vifm/vifmrc);
  # vifminfo etc. still live in ~/.config/vifm. --set-default lets a user
  # point MYVIFMRC elsewhere to opt out.
  # mkAfter: must run after overlay.nix swaps vifm for the unstable one.
  nixpkgs.overlays = lib.mkAfter [
    (final: prev: {
      vifm =
        let
          vifmrc = prev.writeText "vifmrc" (
            (readConfig ./vifmrc)
            + "\n"
            + (if prev.stdenv.hostPlatform.isDarwin then readConfig ./vifmrc-osx else readConfig ./vifmrc-linux)
          );
        in
        prev.symlinkJoin {
          name = "vifm-${prev.vifm.version}";
          inherit (prev.vifm) version meta;
          paths = [ prev.vifm ];
          nativeBuildInputs = [ prev.makeBinaryWrapper ];
          postBuild = ''
            wrapProgram $out/bin/vifm --set-default MYVIFMRC ${vifmrc}
          '';
          passthru = {
            unwrapped = prev.vifm;
            inherit vifmrc;
          };
        };
    })
  ];
}
