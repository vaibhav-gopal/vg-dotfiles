#!/usr/bin/env bash
# shellcheck disable=SC2016 # the single-quoted argument is a Nix expression: its ${...} is Nix's
# A buildbot-nix worker's builds reach the internet only: vgkraken (as its sub-flake builds it) with
# nix/clan/build-egress.nix and a worker turned on gets the core.egress rule for the build users
# (nixbld), rejecting the tailnet and the LAN. The control: the same machine without the worker has
# no such rule (vgkraken runs no guest isolation, which would add it too; checked here as well).
# The rule's effect is tested in a VM by nix/nixos/tests/isolation.nix (the same core.egress).
# Usage: bash nix/scripts/tests/build-egress.test.sh   (evaluates vgkraken; builds nothing)
# tend: vg-dotfiles/Clan/buildbot-nix
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)" # the repo root

got="$(nix --extra-experimental-features "nix-command flakes" eval --json --no-write-lock-file --impure --expr '
  let
    root = "'"$root"'";
    f = builtins.getFlake "git+file://${root}?dir=nix";
    lib = f.inputs.nixpkgs.lib;
    base = f.nixosConfigurations.vgkraken;
    # the worker option stands in for upstream'"'"'s module: only its enable is read
    withWorker = worker: (base.extendModules {
      modules = [
        (/. + "${root}/nix/clan/build-egress.nix")
        { options.services.buildbot-nix.worker.enable = lib.mkOption { type = lib.types.bool; default = false; };
          config.services.buildbot-nix.worker.enable = worker; }
      ];
    }).config;
    rules = c: c.networking.firewall.extraCommands;
    nixbldHooked = c: lib.hasInfix "--gid-owner nixbld --suppl-groups -j guest-egress" (rules c);
    rejectsTailnet = c: lib.hasInfix "-d 100.64.0.0/10 -j REJECT" (rules c);
    on = withWorker true;
    off = withWorker false;
  in [
    (if nixbldHooked on && rejectsTailnet on then "ok" else "a worker'"'"'s build users aren'"'"'t kept off the tailnet and LAN")
    (if !(nixbldHooked off) then "ok" else "control: without a worker (or with guest isolation on vgkraken) nixbld is already restricted")
  ]' 2>&1 | tail -n 1)"

if [[ "$got" == '["ok","ok"]' ]]; then
  echo "  ok    a buildbot worker's builds (nixbld) reach the internet only; without a worker, no rule"
else
  echo "  FAIL  $got"
  exit 1
fi
