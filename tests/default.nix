{ pkgs }:
let
  inherit (pkgs) lib;
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  # Consumers may still import both paths. The module must be applied once.
  scripts = lib.evalModules {
    specialArgs = { inherit pkgs; };
    modules = [
      {
        options.environment.systemPackages = lib.mkOption { type = lib.types.listOf lib.types.package; };
      }
      ../pkgs/scripts.nix
      ../shared/scripts.nix
    ];
  };
  names = map (pkg: pkg.name) scripts.config.environment.systemPackages;
  byName = builtins.groupBy lib.id names;
  duplicates = builtins.attrNames (lib.filterAttrs (_: entries: builtins.length entries > 1) byName);

  swayConfig =
    osConfig:
    let
      module = import ../pkgs/sway/config.nix {
        inherit lib osConfig;
        config.xdg.configHome = ".config";
      };
    in
    module.home.file.".config/sway/config".text;
  base = builtins.readFile ../home-manager/sway/config;
in
{
  scripts =
    assert lib.assertMsg (
      duplicates == [ ]
    ) "Duplicate script names: ${lib.concatStringsSep ", " duplicates}";
    assert builtins.elem "batt" names == isDarwin;
    assert builtins.elem "set-hostname" names == isDarwin;
    assert builtins.elem "pbcopy" names == pkgs.stdenv.hostPlatform.isLinux;
    assert builtins.elem "pbpaste" names == pkgs.stdenv.hostPlatform.isLinux;
    pkgs.writeText "script-names" (lib.concatLines names);

  sway =
    assert swayConfig null == base;
    assert swayConfig { networking.hostName = "without-overrides"; } == base;
    assert
      swayConfig { networking.hostName = "root"; }
      == base + builtins.readFile ../home-manager/sway/config-root;
    pkgs.writeText "sway-config" base;
}
