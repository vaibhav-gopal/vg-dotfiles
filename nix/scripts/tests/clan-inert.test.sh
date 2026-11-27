#!/usr/bin/env bash
# shellcheck disable=SC2016 # the single-quoted argument is a Nix expression: its ${...} is Nix's
# Moving a machine under Clan changes nothing on it but what this repo asks for. vgwsl2 as the clan
# builds it (nix#nixosConfigurations.vgwsl2) against vgwsl2 as its sub-flake builds it without Clan
# (wsl-src's mkNixos, what main deployed):
# - the networking and nix settings Clan's recommended defaults would change (useNetworkd, resolved,
#   nix.settings, ...) must be equal, always: that's the misstep this test exists for (the control:
#   with those defaults forced back on, they must differ);
# - then the toplevel drvPaths must be equal, or every difference this test can name (the units,
#   /etc files and packages added or removed) must be in `intended` below, with its reason. A
#   toplevel that differs in nothing it can name fails too: find it with
#   nix run nixpkgs#nix-diff -- <the two drvPaths it prints>.
# Evaluates both systems (no build). Usage: bash nix/scripts/tests/clan-inert.test.sh
# tend: vg-dotfiles/Clan
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)" # the repo root
host="${CLAN_INERT_HOST:-vgwsl2}"

got="$(nix --extra-experimental-features "nix-command flakes" eval --json --no-write-lock-file --impure --expr '
  let
    f = builtins.getFlake "git+file://'"$root"'?dir=nix";
    lib = f.inputs.nixpkgs.lib;
    host = "'"$host"'";
    clan = f.nixosConfigurations.${host}.config;
    plain = (f.inputs.wsl-src.outputs.mkNixos { rootSelf = f; inherit (f) configurations; }).${host}.config;

    # differences Clan may make, each with why: only what a Clan service this repo runs on vgwsl2
    # asks for (Clan itself adds nothing: inert.nix). When another puts vgwsl2 in a role (the
    # builders client, once vgkraken joins),
    # what it asks for goes here: its units/etc/packages in `intended`, its nix.settings keys
    # (distributedBuilds, builders-use-substitutes, ...) in `intendedSettings`
    intended = [
      # the llm instance (llama-swap) on vgwsl2: the proxy, which loads no model until asked for,
      # and the by-hand model download (never started at boot)
      "unit +llama-swap"
      "unit +llama-swap-fetch"
    ];
    intendedSettings = [ ];

    # what recommended defaults touch, compared value for value
    watched = {
      "networking.useNetworkd" = c: c.networking.useNetworkd;
      "networking.useDHCP" = c: c.networking.useDHCP;
      "networking.nameservers" = c: c.networking.nameservers;
      "networking.hostName" = c: c.networking.hostName;
      "networking.hostId" = c: c.networking.hostId;
      "networking.firewall.enable" = c: c.networking.firewall.enable;
      "services.resolved.enable" = c: c.services.resolved.enable;
      "systemd.network.enable" = c: c.systemd.network.enable;
      "nix.settings" = c: builtins.toJSON (removeAttrs c.nix.settings intendedSettings);
      "services.openssh.enable" = c: c.services.openssh.enable;
      "services.tailscale.enable" = c: c.services.tailscale.enable;
    };
    watchedFor = c: lib.concatLists (lib.mapAttrsToList (name: get:
      lib.optional (get c != get plain)
        "${name}: ${builtins.toJSON (get plain)} without Clan, ${builtins.toJSON (get c)} with it") watched);
    watchedDiffs = watchedFor clan;
    # the control: with Clan'"'"'s recommended defaults back on, the watched settings must differ
    withDefaults = (f.nixosConfigurations.${host}.extendModules {
      modules = [ { clan.core.enableRecommendedDefaults = lib.mkForce true; } ];
    }).config;
    controlFails = watchedFor withDefaults != [ ];

    # what differs in sets of names: what Clan added (+) or took away (-)
    setDiff = what: names:
      let a = names plain; b = names clan; in
      map (n: "${what} +${n}") (builtins.filter (n: !builtins.elem n a) b)
      ++ map (n: "${what} -${n}") (builtins.filter (n: !builtins.elem n b) a);
    enabled = set: builtins.attrNames (lib.filterAttrs (_: v: v.enable or true) set);
    named = setDiff "unit" (c: enabled c.systemd.services)
      ++ setDiff "etc" (c: enabled c.environment.etc)
      ++ setDiff "package" (c: map lib.getName c.environment.systemPackages);

    drv = c: c.system.build.toplevel.drvPath;
    same = drv clan == drv plain;
    unintended = builtins.filter (d: !builtins.elem d intended) named;
  in
    if !controlFails then { ok = false; why = "control: with Clan'"'"'s recommended defaults on, the watched settings still matched, so this test can'"'"'t see them"; diffs = [ ]; }
    else if watchedDiffs != [ ] then { ok = false; why = "Clan changed what it must not"; diffs = watchedDiffs; }
    else if same then { ok = true; why = "toplevel identical"; diffs = [ ]; }
    else if unintended != [ ] then { ok = false; why = "toplevel differs: these are not in intended"; diffs = unintended; }
    else if named == [ ] then { ok = false; why = "toplevel differs in nothing this test names: nix-diff ${drv plain} ${drv clan}"; diffs = [ ]; }
    else { ok = true; why = "toplevel differs only as intended"; diffs = named; }
' 2>&1 | tail -n 1)"

if [[ "$got" == '{"diffs":'*'"ok":true'* ]]; then
  echo "  ok    $host under Clan is $host without it: $got"
else
  echo "  FAIL  $host under Clan: $got"
  exit 1
fi
