#!/usr/bin/env bash
# shellcheck disable=SC2016 # the single-quoted argument is a Nix expression: its ${...} is Nix's
# An offline builder doesn't stall a client's builds: the builders Clan service's client role, run
# as Clan would (the builder's settings with its interface's defaults, vgkraken the builder, vgwsl2
# the client), gives the client an ssh_config block for vgkraken with ConnectTimeout 5, and global
# settings after it stay global (a trailing `Host *`). The control: a builder set to 7 gets 7, so
# the value is the setting's, not a constant. Evaluates the service with nixpkgs' lib; builds nothing.
# Usage: bash nix/scripts/tests/builders.test.sh
# tend: vg-dotfiles/Clan/Builders
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)" # the repo root

got="$(nix --extra-experimental-features "nix-command flakes" eval --json --no-write-lock-file --impure --expr '
  let
    root = "'"$root"'";
    lib = (builtins.getFlake "git+file://${root}?dir=nix").inputs.nixpkgs.lib;
    service = import "${root}/nix/clan/services/builders" { };
    sshConfig = builderSettings:
      let
        settings = (lib.evalModules { modules = [ service.roles.builder.interface { config = builderSettings; } ]; }).config;
        m = (service.roles.client.perInstance {
          instanceName = "builders";
          roles.builder.machines.vgkraken = { inherit settings; };
          machine.name = "vgwsl2";
        }).nixosModule {
          inherit lib;
          pkgs = { };
          config.clan.core.vars.generators.builders-builders.files.id_ed25519.path = "/key";
        };
      in m.programs.ssh.extraConfig;
    default = sshConfig { };
    seven = sshConfig { connectTimeout = 7; };
  in [
    (if lib.hasInfix "Host vgkraken\n  ConnectTimeout 5\n" default then "ok" else "no 5 s ConnectTimeout for vgkraken: ${builtins.toJSON default}")
    (if lib.hasSuffix "Host *\n" default then "ok" else "the block isn'"'"'t closed with Host *: ${builtins.toJSON default}")
    (if lib.hasInfix "ConnectTimeout 7" seven then "ok" else "control: connectTimeout = 7 didn'"'"'t reach ssh_config")
  ]' 2>&1 | tail -n 1)"

if [[ "$got" == '["ok","ok","ok"]' ]]; then
  echo "  ok    clients give up on an unreachable builder after its connectTimeout (5 s by default)"
else
  echo "  FAIL  $got"
  exit 1
fi
