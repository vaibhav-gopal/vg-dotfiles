#!/usr/bin/env bash
# shellcheck disable=SC2016 # the single-quoted arguments are Nix expressions: their ${...} is Nix's
# The two locks agree: the root flake takes nix/ as its `machines` input (so the clan CLI, which reads
# the flake at the git root, finds the clan), and its flake.lock carries a copy of every pin under it.
# Each pin under `machines` in flake.lock must equal the same input in nix/flake.lock, or the root's
# `clan machines update` would build other inputs than `nixos-rebuild --flake ./nix#<host>`.
# nix/scripts/lock-root.sh writes the copy (`dot update` runs it). Reads the two lock files; fetches
# and builds nothing.
# Usage: bash nix/scripts/tests/locks.test.sh   (exit 1 when they differ)
# tend: vg-dotfiles/Composition
set -uo pipefail

root="${LOCKS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)}" # the repo root

got="$(nix --extra-experimental-features "nix-command flakes" eval --raw --impure --expr '
  let
    read = f: builtins.fromJSON (builtins.readFile f);
    rootLock = read "'"$root"'/flake.lock";
    nixLock = read "'"$root"'/nix/flake.lock";
    # an input is a node name, or a follows path from the lock'"'"'s root: the node it ends at
    resolve = lock: ref:
      if builtins.isString ref then ref
      else builtins.foldl'"'"' (node: name: resolve lock lock.nodes.${node}.inputs.${name}) lock.root ref;
    # every input below a node, as "<input path> <its locked attrs>"
    pins = lock: path: node:
      let inputs = lock.nodes.${node}.inputs or { }; in
      builtins.concatLists (map (name:
        let child = resolve lock inputs.${name}; in
        [ "${path}/${name} ${builtins.toJSON (lock.nodes.${child}.locked or null)}" ]
        ++ pins lock "${path}/${name}" child) (builtins.attrNames inputs));
    machines = rootLock.nodes.${rootLock.root}.inputs.machines or null;
    want = pins nixLock "" nixLock.root;
    have = if machines == null then [ ] else pins rootLock "" (resolve rootLock machines);
    missing = builtins.filter (p: !builtins.elem p have) want;
    extra = builtins.filter (p: !builtins.elem p want) have;
  in
  if machines == null then "flake.lock has no machines input: run `nix flake lock` at the repo root, then bash nix/scripts/lock-root.sh"
  else if missing != [ ] then "flake.lock lacks nix/flake.lock'"'"'s ${builtins.head missing} (bash nix/scripts/lock-root.sh)"
  else if extra != [ ] then "flake.lock has ${builtins.head extra}, which nix/flake.lock hasn'"'"'t (bash nix/scripts/lock-root.sh)"
  else "ok"' 2>&1 | tail -n 1)"

if [[ "$got" == ok ]]; then
  echo "  ok    flake.lock's machines pins equal nix/flake.lock's"
else
  echo "  FAIL  $got"
  exit 1
fi
