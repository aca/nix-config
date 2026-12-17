{ inputs, system }:
final: prev:
let
  withoutTests =
    package:
    package.overrideAttrs (_: {
      doCheck = false;
      doInstallCheck = false;
    });
  unstable = inputs.nixpkgs-unstable.legacyPackages.${system};
in
{
  go-nightly = unstable.go_1_27;
  rust-analyzer-unstable = unstable.rust-analyzer;
  shq = inputs.shq.packages.${system}.default;
  entish = inputs.entish.packages.${system}.default;
  kanata-mac = withoutTests (inputs.nixpkgs-2605 or inputs.nixpkgs).legacyPackages.${system}.kanata;
  teleport_14 = prev.callPackage ../pkgs/teleport.nix { };
  kime-nightly = inputs.kime.packages.${system}.default;
  neovim-nightly = withoutTests (
    inputs.neovim-nightly-overlay.packages.${system}.default.override {
      tree-sitter = unstable.tree-sitter;
    }
  );
  agenix = withoutTests inputs.agenix.packages.${system}.default;
  zls = withoutTests inputs.zls.packages.${system}.default;
}
