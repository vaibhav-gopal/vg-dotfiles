# Internet only: the processes of some groups (and some users' rootless containers) reach the
# internet and MagicDNS from this host, never the tailnet or the LAN. One OUTPUT-chain rule set,
# owned here and turned on by what needs it: guest isolation (isolation.nix: the guests and the
# Nix build users) and CI (nix/clan/build-egress.nix: the build users of a buildbot worker, whose
# fixed-output derivations, the only builds with network, would otherwise reach the LAN and the
# tailnet for whoever opened the pull request). Groups add up from every module that sets them.
# The build users (nixbld) cover every fixed-output download; substitution runs as root and flake
# inputs as the user, so neither is affected. Tested in a VM: nix/nixos/tests/isolation.nix.
# tend: vg-dotfiles/NixOS/Core
{ config, lib, usrlib, pkgs, ... }:
let
  cfg = config.core.egress;

  # MagicDNS (the host's only resolver) stays reachable inside the blocked ranges
  dns4 = "100.100.100.100";
  dns6 = "fd7a:115c:a1e0::53";
  # the tailnet (CGNAT range, Tailscale's ULA), the LAN (RFC 1918, ULA) and link-local
  blocked4 = [ "100.64.0.0/10" "10.0.0.0/8" "172.16.0.0/12" "192.168.0.0/16" "169.254.0.0/16" ];
  blocked6 = [ "fd7a:115c:a1e0::/48" "fc00::/7" "fe80::/10" ];
  groups = lib.unique cfg.groups;
  # A rootless container's own users are its owner's subordinate uids (/etc/subuid, assigned at
  # activation, so read when the firewall starts): with --network host their sockets are theirs, not
  # the owner's, and would pass the group match
  subRanges = ''
    for u in ${lib.escapeShellArgs cfg.subuidUsers}; do
      ${pkgs.gawk}/bin/awk -F: -v u="$u" '$1 == u { print $2 "-" $2 + $3 - 1 }' /etc/subuid 2>/dev/null
    done
  '';
  # the chain keeps its first name (from guest isolation), so a host switching to this module
  # unhooks and replaces the same rules rather than adding a second set
  chain = "guest-egress";
  unhook = ipt: lib.concatMapStrings (g: ''
    ${ipt} -D OUTPUT -m owner --gid-owner ${g} --suppl-groups -j ${chain} 2>/dev/null || true
  '') groups + ''
    for r in $(${subRanges}); do ${ipt} -D OUTPUT -m owner --uid-owner "$r" -j ${chain} 2>/dev/null || true; done
  '';
  egressRules = ipt: dns: blocked: ''
    ${ipt} -N ${chain} 2>/dev/null || ${ipt} -F ${chain}
    ${ipt} -A ${chain} -d ${dns} -p udp --dport 53 -j RETURN
    ${ipt} -A ${chain} -d ${dns} -p tcp --dport 53 -j RETURN
    ${lib.concatMapStrings (net: "${ipt} -A ${chain} -d ${net} -j REJECT\n") blocked}
    ${unhook ipt}
    ${lib.concatMapStrings (g: "${ipt} -I OUTPUT 1 -m owner --gid-owner ${g} --suppl-groups -j ${chain}\n") groups}
    for r in $(${subRanges}); do ${ipt} -I OUTPUT 1 -m owner --uid-owner "$r" -j ${chain}; done
  '';
  egressStop = ipt: ''
    ${unhook ipt}
    ${ipt} -F ${chain} 2>/dev/null || true
    ${ipt} -X ${chain} 2>/dev/null || true
  '';
in {
  options.core.egress = {
    groups = usrlib.mkListOfStringsOption "groups whose processes reach the internet only, never the tailnet or the LAN (e.g. nixbld: every build's downloads)" [ ];
    subuidUsers = usrlib.mkListOfStringsOption "users whose rootless containers (their subordinate uids) reach the internet only" [ ];
  };

  config = lib.mkIf (cfg.groups != [ ] || cfg.subuidUsers != [ ]) {
    networking.firewall.extraCommands = egressRules "iptables" dns4 blocked4 + egressRules "ip6tables" dns6 blocked6;
    networking.firewall.extraStopCommands = egressStop "iptables" + egressStop "ip6tables";
  };
}
