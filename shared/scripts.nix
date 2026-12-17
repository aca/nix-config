{ pkgs, lib, ... }:
let
  directory = ../pkgs/scripts;
  ignored = [
    ".gitignore"
    "tsconfig.json"
    "bun.lockb"
    "package.json"
  ];
  scripts = lib.filterAttrs (name: type: type == "regular" && !(builtins.elem name ignored)) (
    builtins.readDir directory
  );
  install =
    name: _:
    pkgs.writeTextFile {
      inherit name;
      text = builtins.readFile (directory + "/${name}");
      executable = true;
      destination = "/bin/${name}";
    };
in
{
  # Deduplicate direct imports and legacy symlink paths.
  key = ./scripts.nix;
  environment.systemPackages = [
    pkgs.rsync
  ]
  ++ import ../pkgs/shell-tools.nix { inherit pkgs; }
  ++ lib.optionals pkgs.stdenv.hostPlatform.isDarwin (
    import ../pkgs/darwin-tools.nix { inherit pkgs; }
  )
  ++ lib.mapAttrsToList install scripts;
}
