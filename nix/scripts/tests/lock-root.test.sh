#!/usr/bin/env bash
# nix/scripts/lock-root.sh turns a root flake.lock whose `machines` pins drifted from nix/flake.lock
# into one locks.test.sh passes, keeping the root's own pins, the follows and the relative path
# inputs' parents. On two small lock files in a temp folder (the repo's own are never touched):
# locks.test.sh must fail on the drifted one first (the control), then pass.
# Usage: bash nix/scripts/tests/lock-root.test.sh   (needs jq and nix: check.sh runs it in nix develop)
# tend: vg-dotfiles/Composition
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/nix"
failures=0
pass() { printf '  ok    %s\n' "$1"; }
fail() { printf '  FAIL  %s\n' "$1"; failures=$((failures + 1)); }

# nix/flake.lock: nixpkgs, and a relative path subflake whose nixpkgs follows the root's
cat > "$tmp/nix/flake.lock" <<'EOF'
{
  "nodes": {
    "nixpkgs": {
      "locked": { "narHash": "sha256-A", "owner": "nixos", "repo": "nixpkgs", "rev": "aaaa", "type": "github" },
      "original": { "owner": "nixos", "ref": "nixos-26.05", "repo": "nixpkgs", "type": "github" }
    },
    "root": { "inputs": { "nixpkgs": "nixpkgs", "sub": "sub" } },
    "sub": {
      "inputs": { "nixpkgs": [ "nixpkgs" ], "tool": "tool" },
      "locked": { "path": "./sub", "type": "path" },
      "original": { "path": "./sub", "type": "path" },
      "parent": [ ]
    },
    "tool": {
      "locked": { "narHash": "sha256-B", "owner": "x", "repo": "tool", "rev": "bbbb", "type": "github" },
      "original": { "owner": "x", "repo": "tool", "type": "github" }
    }
  },
  "root": "root",
  "version": 7
}
EOF

# the root's flake.lock as Nix left it: its own flake-utils, and machines' nixpkgs resolved again (cccc)
cat > "$tmp/flake.lock" <<'EOF'
{
  "nodes": {
    "flake-utils": {
      "locked": { "narHash": "sha256-U", "owner": "numtide", "repo": "flake-utils", "rev": "uuuu", "type": "github" },
      "original": { "owner": "numtide", "repo": "flake-utils", "type": "github" }
    },
    "machines": {
      "inputs": { "nixpkgs": "nixpkgs_2", "sub": "sub" },
      "locked": { "path": "./nix", "type": "path" },
      "original": { "path": "./nix", "type": "path" },
      "parent": [ ]
    },
    "nixpkgs_2": {
      "locked": { "narHash": "sha256-C", "owner": "nixos", "repo": "nixpkgs", "rev": "cccc", "type": "github" },
      "original": { "owner": "nixos", "ref": "nixos-26.05", "repo": "nixpkgs", "type": "github" }
    },
    "root": { "inputs": { "flake-utils": "flake-utils", "machines": "machines", "nixpkgs": [ "machines", "nixpkgs" ] } },
    "sub": {
      "inputs": { "nixpkgs": [ "machines", "nixpkgs" ], "tool": "tool" },
      "locked": { "path": "./sub", "type": "path" },
      "original": { "path": "./sub", "type": "path" },
      "parent": [ "machines" ]
    },
    "tool": {
      "locked": { "narHash": "sha256-B", "owner": "x", "repo": "tool", "rev": "bbbb", "type": "github" },
      "original": { "owner": "x", "repo": "tool", "type": "github" }
    }
  },
  "root": "root",
  "version": 7
}
EOF

echo "lock-root"
if LOCKS_ROOT="$tmp" bash "$here/locks.test.sh" >/dev/null; then
  fail "control: locks.test.sh passed a drifted lock"
else
  pass "control: locks.test.sh fails on the drifted lock"
fi

if LOCK_ROOT="$tmp" bash "$here/../lock-root.sh" >/dev/null; then pass "lock-root.sh ran"; else fail "lock-root.sh failed"; fi

if out="$(LOCKS_ROOT="$tmp" bash "$here/locks.test.sh")"; then
  pass "locks.test.sh passes after it"
else
  fail "locks.test.sh after lock-root.sh: $out"
fi

# what the root keeps: its own pin, its follows into machines, a subflake's parent and follows
got="$(jq -c '[
    .nodes[.nodes[.root].inputs["flake-utils"]].locked.rev,
    .nodes[.root].inputs.nixpkgs,
    .nodes[.nodes.machines.inputs.sub].parent,
    .nodes[.nodes.machines.inputs.sub].inputs.nixpkgs,
    ([.nodes[] | .locked.rev? // empty] | index("cccc"))
  ]' "$tmp/flake.lock")"
want='["uuuu",["machines","nixpkgs"],["machines"],["machines","nixpkgs"],null]'
if [[ "$got" == "$want" ]]; then
  pass "keeps the root's own pins, follows and parents, and drops the drifted node"
else
  fail "the root lock: got $got, want $want"
fi

cp "$tmp/flake.lock" "$tmp/first.lock"
LOCK_ROOT="$tmp" bash "$here/../lock-root.sh" >/dev/null
if cmp -s "$tmp/first.lock" "$tmp/flake.lock"; then pass "a second run changes nothing"; else fail "a second run changed flake.lock"; fi

if (( failures )); then echo "$failures check(s) failed"; exit 1; fi
echo "all checks passed"
