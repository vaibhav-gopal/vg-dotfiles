#!/usr/bin/env bash
# Writes the root flake.lock's `machines` subtree (every pin under the root flake's nix/ input) from
# nix/flake.lock, so nix/flake.lock is the one source of the machines' pins and the root carries an
# exact copy. Nix doesn't keep them equal on its own: locking or updating the root's `machines` input
# (`path:./nix`) resolves its inputs again, and the root's pins drifted from nix/flake.lock's when it
# did. The root's own inputs (flake-utils; its nixpkgs follows machines/nixpkgs) keep their pins.
# A lock Nix later rewrites keeps this subtree: an input whose flakeref didn't change keeps its lock.
# `dot update` runs it after updating nix/flake.lock; nix/scripts/tests/locks.test.sh checks the result.
# Usage: bash nix/scripts/lock-root.sh   (needs jq: in the root dev shell, `nix develop`)
# tend: vg-dotfiles/Composition
set -euo pipefail

root="${LOCK_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)}" # the repo root
command -v jq >/dev/null || { echo "lock-root.sh needs jq (nix develop at the repo root has it)" >&2; exit 1; }
[[ -f "$root/flake.lock" ]] || { echo "no flake.lock at the repo root: run nix flake lock there first" >&2; exit 1; }
[[ -f "$root/nix/flake.lock" ]] || { echo "no nix/flake.lock: run nix flake lock ./nix first" >&2; exit 1; }

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

# shellcheck disable=SC2016 # the $names are jq's
jq -S --slurpfile sub "$root/nix/flake.lock" '
  # every node reachable from $start in $nodes (by node name; follows paths name no node)
  def closure($nodes; $start):
    { seen: [], todo: $start }
    | until(.todo == [];
        .todo[0] as $x
        | .todo |= .[1:]
        | if any(.seen[]; . == $x) then .
          else .seen += [$x] | .todo += [($nodes[$x].inputs // {})[] | select(type == "string")]
          end)
    | .seen;
  # nix/flake.lock'"'"'s node names in the root lock: its root becomes `machines`, the rest are prefixed
  def rename($nixRoot; $k): if $k == $nixRoot then "machines" else "machines_" + $k end;
  # an input: a node name, or a follows path (from the lock'"'"'s root, so it starts at machines now)
  def ref($nixRoot): if type == "string" then rename($nixRoot; .) else ["machines"] + . end;

  . as $lock
  | $sub[0] as $nix
  | $lock.root as $r
  # the root lock'"'"'s own nodes: those its inputs other than machines reach
  | closure($lock.nodes;
      [$lock.nodes[$r].inputs | to_entries[] | select(.key != "machines") | .value | select(type == "string")]) as $own
  | ($nix.nodes | to_entries | map(
      .key as $k | .value as $v
      | { key: rename($nix.root; $k),
          value: (
            (if $k == $nix.root
             then { locked: { path: "./nix", type: "path" }, original: { path: "./nix", type: "path" }, parent: [] }
             else $v end)
            + (if $v.inputs then { inputs: ($v.inputs | map_values(ref($nix.root))) } else {} end)
            # a relative path input is relative to its parent node, now below machines
            + (if $k != $nix.root and ($v | has("parent")) then { parent: (["machines"] + $v.parent) } else {} end)
          ) })
      | from_entries) as $machines
  | $lock
  | .nodes = (
      ($lock.nodes | with_entries(select(.key as $k | any($own[]; . == $k))))
      + $machines
      + { ($r): ($lock.nodes[$r] | .inputs.machines = "machines") })
' "$root/flake.lock" > "$tmp"

cp "$tmp" "$root/flake.lock"
echo "flake.lock: machines pinned from nix/flake.lock"
