{ pkgs }:
pkgs.rustPlatform.buildRustPackage {
  name = "sway-workspace";
  version = "0.2.3";
  doCheck = false;
  src = pkgs.fetchFromGitHub {
    owner = "matejc";
    repo = "sway-workspace";
    rev = "master";
    hash = "sha256-8rxO/jvLLRwU7LVX4UxA65+/1BI3rK5uJXkKIGbs5as=";
  };
  cargoHash = "sha256-yHDOmqaU8kw8Kzjf1ouubl8F4zRmfezJZbYsWKsetO8=";
}
