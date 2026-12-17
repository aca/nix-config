{ pkgs, ... }: {
  environment.systemPackages = with pkgs; [
    zig_0_17
    # zigpkgs.default
  ];
}
