{ pkgs, ... }:
let
  qnum = 200;

  # nfqws needs an NFQUEUE redirect rule to receive packets; without it the
  # service runs but does nothing. There are two ways to install that rule:
  #
  #   A) networking.firewall.enable = true + configureFirewall = true
  #      -> the zapret module installs the redirect itself (via
  #         networking.firewall.extraCommands, which only run when the NixOS
  #         firewall service is enabled). Simplest, but turns on inbound
  #         filtering for the whole host.
  #   B) the zapret-redirect unit below
  #      -> installs only the one redirect rule, leaves the firewall off.
  #
  # This host has the firewall disabled (root.configuration.nix), so option A
  # does nothing here. Pick exactly one of A or B — with neither, nothing works.
  ipt = "${pkgs.iptables}/bin/iptables";
  ip6t = "${pkgs.iptables}/bin/ip6tables";
  # First 6 packets of each outbound TCP/443 connection (the TLS ClientHello) go
  # to nfqws. mark 0x40000000 is nfqws' own re-injected traffic, excluded here.
  ruleArgs =
    "-t mangle POSTROUTING -p tcp --dport 443"
    + " -m connbytes --connbytes-dir=original --connbytes-mode=packets --connbytes 1:6"
    + " -m mark ! --mark 0x40000000/0x40000000"
    + " -j NFQUEUE --queue-num ${toString qnum} --queue-bypass";

  redirectStart = pkgs.writeShellScript "zapret-redirect-start" ''
    ${ipt}  -I ${ruleArgs}
    ${ip6t} -I ${ruleArgs} || true
  '';
  redirectStop = pkgs.writeShellScript "zapret-redirect-stop" ''
    ${ipt}  -D ${ruleArgs} 2>/dev/null || true
    ${ip6t} -D ${ruleArgs} 2>/dev/null || true
  '';
in
{
  services.zapret = {
    enable = true;
    inherit qnum;
    # Option A: firewall is enabled (root.configuration.nix), so let the module
    # install the NFQUEUE redirect itself.
    configureFirewall = true;
    params = [
      # multidisorder at split-pos=1,midsld bypasses this DPI on both TLS 1.2 and
      # TLS 1.3. The previous "--dpi-desync-split-pos=2" only worked on TLS 1.3.
      # Re-run `nix-shell -p nftables zapret --command blockcheck` if a site fails.
      "--dpi-desync=multidisorder"
      "--dpi-desync-split-pos=1,midsld"
    ];
  };

}
