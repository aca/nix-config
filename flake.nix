{
  inputs = {
    llm-agents.url = "github:numtide/llm-agents.nix";

    direnv-nix = {
      url = "github:aca/direnv.nix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    # NOTES: check https://status.nixos.org/ and specify the revision for cache
    nixpkgs.url = "https://channels.nixos.org/nixos-26.11/nixexprs.tar.xz";

    nixpkgs-unstable.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.xz";

    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/release";

    ffmpeg-bin = {
      url = "github:aca/ffmpeg-builds.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # kime develop: 3.1.1 (nixpkgs) kime-wayland leaves Backspace stuck
    # pressed after a held Backspace runs past the preedit (fixed in #772)
    kime = {
      url = "github:Riey/kime/develop";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # no follows: keeps the derivation identical to shq's CI so kata.cachix.org hits.
    shq.url = "github:aca/shq";
    entish.url = "github:aca/entish";

    # kata.url = "github:aca/kata/main";

    qwer = {
      inputs.nixpkgs.follows = "nixpkgs-unstable";
      url = "github:aca/qwer/main";
    };

    nixos-hardware.url = "github:NixOS/nixos-hardware/master";

    nix-alien.url = "github:thiagokokada/nix-alien";

    nix-weather = {
      url = "github:cafkafk/nix-weather";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-plist-manager = {
      url = "github:aca/nix-plist-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    nixos-facter-modules.url = "github:numtide/nixos-facter-modules";

    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    agenix = {
      url = "github:ryantm/agenix/main";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    comin = {
      url = "github:nlewo/comin";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    tmux-remote = {
      url = "github:danyim/tmux-remote/master";
      flake = false;
    };

    tmux = {
      url = "github:aca/tmux";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    sway-workspace = {
      url = "github:matejc/sway-workspace/master";
      flake = false;
    };

    rs-gopls = {
      url = "github:o0olele/rs-gopls/v0.1.3";
      flake = false;
    };

    ghostty = {
      url = "github:ghostty-org/ghostty";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
      inputs.zig.follows = "zig";
    };

    zterm = {
      url = "github:aca/zterm";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/stable.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    templ = {
      url = "github:a-h/templ";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    elvish = {
      url = "github:aca/elvish/master";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    zig = {
      url = "github:mitchellh/zig-overlay";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    zls = {
      url = "github:zigtools/zls";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    # no nixpkgs.follows: overriding it would rebuild neovim instead of
    # hitting the nix-community cachix cache.
    neovim-nightly-overlay.url = "github:nix-community/neovim-nightly-overlay";

    android-nixpkgs = {
      url = "github:tadfisher/android-nixpkgs";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Rust toolchains and rust-analyzer nightly for Nix
    fenix = {
      url = "github:nix-community/fenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # llm-agents 패키지는 numtide 캐시에만 있다. flake 가 직접 substituter 를
  # 들고 다녀야 첫 빌드부터(= nix.settings 가 아직 live 가 아닌 시점에도) 적용된다.
  nixConfig = {
    extra-substituters = [
      "https://cache.numtide.com"
      "https://nix-community.cachix.org"
    ];
    extra-trusted-public-keys = [
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    ];
  };

  # Host configurations live in the private `servers` repo, which consumes
  # this flake as the `nix-config` input and reuses its inputs/lock.
  outputs =
    { nixpkgs, rs-gopls, ... }:
    let
      forAllSystems = nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          rs-gopls = pkgs.callPackage ./pkgs/rs-gopls.nix { src = rs-gopls; };
        }
        // nixpkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
          shoe = pkgs.callPackage ./pkgs/shoe.nix { };
        }
      );

      checks = forAllSystems (system: import ./tests { pkgs = nixpkgs.legacyPackages.${system}; });
    };
}
