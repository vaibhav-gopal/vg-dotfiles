#!/usr/bin/env bash
# shellcheck disable=SC2016 # the single-quoted argument is a Nix expression: its ${...} is Nix's
# Only GitHub's webhook path is public on vgkraken: buildbot-reach.nix's settings, run through the
# tailscale Clan service's serve role as Clan would (its interface's defaults, then its NixOS module),
# give a boot script with exactly one `tailscale funnel`, for /change_hook/github on 8443, on a port
# no `tailscale serve` route uses (Funnel opens a whole port), and no failed assertion. The controls:
# a funnel on `/`, and one sharing the web UI's port, must each be refused by an assertion.
# Evaluates two files of nix/clan with nixpkgs' lib; vgkraken needn't be in the clan. Builds nothing.
# Usage: bash nix/scripts/tests/funnel.test.sh   (exit 1 on a failed check)
# tend: vg-dotfiles/Clan/buildbot-nix
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)" # the repo root

got="$(nix --extra-experimental-features "nix-command flakes" eval --json --no-write-lock-file --impure --expr '
  let
    root = "'"$root"'";
    lib = (builtins.getFlake "git+file://${root}?dir=nix").inputs.nixpkgs.lib;
    reach = import "${root}/nix/clan/buildbot-reach.nix";
    serveRole = (import "${root}/nix/clan/services/tailscale" { }).roles.serve;
    # the serve role on a machine with these settings: its boot script lines and failed assertions
    run = settings:
      let
        resolved = (lib.evalModules { modules = [ serveRole.interface { config = settings; } ]; }).config;
        m = (serveRole.perInstance { settings = resolved; }).nixosModule {
          inherit lib;
          config.services.tailscale = { enable = true; package = "/ts"; };
        };
        lines = map lib.strings.trim (lib.splitString "\n" m.systemd.services.tailscale-serve.script);
      in {
        funnel = builtins.filter (lib.hasInfix "tailscale funnel") lines;
        serve = builtins.filter (lib.hasInfix "tailscale serve --bg") lines;
        failed = map (a: a.message) (builtins.filter (a: !a.assertion) m.assertions);
      };
    real = run { inherit (reach) routes funnel; };
    # what the one public line must be: the hook path on 8443, proxied to nginx at the same path
    want = "/ts/bin/tailscale funnel --bg --https=8443 --set-path=${lib.escapeShellArg "/change_hook/github"} "
      + lib.escapeShellArg "http://127.0.0.1:80/change_hook/github";
    rootFunnel = run { inherit (reach) routes; funnel = [ { port = 80; path = "/"; } ]; };
    sharedPort = run { inherit (reach) routes; funnel = [ { port = 80; path = "/change_hook/github"; httpsPort = 443; } ]; };
  in [
    (if real.funnel == [ want ] then "ok" else "the funnel lines are ${builtins.toJSON real.funnel}, not [${want}]")
    (if builtins.any (lib.hasInfix "--https=8443") real.serve then "a serve route uses 8443, the funnel port" else "ok")
    (if real.failed == [ ] then "ok" else "assertions fail: ${builtins.toJSON real.failed}")
    (if rootFunnel.failed != [ ] then "ok" else "control: a funnel on / was not refused")
    (if sharedPort.failed != [ ] then "ok" else "control: a funnel on the web UI port 443 was not refused")
  ]' 2>&1 | tail -n 1)"

if [[ "$got" == '["ok","ok","ok","ok","ok"]' ]]; then
  echo "  ok    only /change_hook/github is public (Funnel on 8443, its own port); / and a shared port are refused"
else
  echo "  FAIL  $got"
  exit 1
fi
