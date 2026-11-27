#!/usr/bin/env bash
# shellcheck disable=SC2016 # the single-quoted argument is a Nix expression: its ${...} is Nix's
# The buildbot-nix Clan service (nix/clan/services/buildbot-nix) sets upstream's options by name, and
# no host runs it yet (it waits on vgkraken), so evaluating the hosts doesn't reach them. This
# evaluates upstream's master and worker modules at nix/flake.lock's pin and checks every option the
# service sets is declared, so a wrong name, or a bump that renames one, fails here. Builds nothing.
# Usage: bash nix/scripts/tests/buildbot-options.test.sh   (exit 1 when one is missing)
# tend: vg-dotfiles/Composition
set -uo pipefail

# nix/ as part of the repo (git+file, dir=nix), as exports.test.sh loads it: a path: copy of nix/
# alone can't reach the repo root, which the clan inside it does. BUILDBOT_FLAKE: another flake reference.
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)" # the repo root
flake="${BUILDBOT_FLAKE:-git+file://$root?dir=nix}"

got="$(nix --extra-experimental-features "nix-command flakes" eval --json --no-write-lock-file --impure --expr '
  let
    f = builtins.getFlake "'"$flake"'";
    sys = f.inputs.nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = with f.inputs.buildbot-nix.nixosModules; [ buildbot-master buildbot-worker ];
    };
    o = sys.options.services.buildbot-nix;
    # an option declared as a submodule has its own options in its type
    sub = opt: if (opt._type or null) == "option" then opt.type.getSubOptions [ ] else opt;
    missing = set: builtins.filter (n: !((sub set) ? ${n}));
  in {
    # the control: a name upstream doesn'"'"'t declare is reported
    control = missing o.master [ "noSuchOption" ];
    # what nix/clan/services/buildbot-nix/default.nix sets, by name
    missing = missing o.master [ "enable" "domain" "useHTTPS" "admins" "authBackend" "buildSystems"
                                 "evalWorkerCount" "evalMaxMemorySize" "workersFile" "github" "webhookBaseUrl" ]
      ++ map (n: "github." + n) (missing o.master.github
           [ "appId" "appSecretKeyFile" "webhookSecretFile" "oauthId" "oauthSecretFile" "topic" "repoAllowlist" ])
      ++ map (n: "worker." + n) (missing o.worker [ "enable" "workers" "workerPasswordFile" "masterUrl" ]);
  }' 2>&1 | tail -n 1)"

if [[ "$got" == '{"control":["noSuchOption"],"missing":[]}' ]]; then
  echo "  ok    every buildbot-nix option the Clan service sets is declared upstream"
else
  echo "  FAIL  not declared by buildbot-nix at the pin (missing), or the evaluation failed: $got"
  exit 1
fi
