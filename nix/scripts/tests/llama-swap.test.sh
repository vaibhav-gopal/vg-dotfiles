#!/usr/bin/env bash
# shellcheck disable=SC2016 # the single-quoted argument is a Nix expression: its ${...} is Nix's
# The llm instance (the llama-swap Clan service) evaluates on vgwsl2 as it means to:
# - the option names it sets exist at this repo's nixpkgs and NixOS-WSL pins (services.llama-swap's
#   enable, port, settings; wsl.useWindowsDriver), so a rename fails here, not on the machine;
# - llama-swap serves the coder on 127.0.0.1:8080, started per request with `--port ${PORT}` and
#   stopped after 600 s idle; nothing preloads at boot, and the model download is never wanted at boot;
# - the unit runs as the static llama-swap user and may open /dev/dxg (the GPU under WSL);
# - none of vgwsl2's assertions fail; the control: the service's module alone, on a machine
#   without NixOS-WSL, fails its NixOS-WSL-only assertion.
# Evaluates vgwsl2 (no build). Usage: bash nix/scripts/tests/llama-swap.test.sh
# tend: vg-dotfiles/Clan
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)" # the repo root

got="$(nix --extra-experimental-features "nix-command flakes" eval --json --no-write-lock-file --impure --expr '
  let
    f = builtins.getFlake "git+file://'"$root"'?dir=nix";
    lib = f.inputs.nixpkgs.lib;
    sys = f.nixosConfigurations.vgwsl2;
    c = sys.config;
    o = sys.options;
    ls = c.services.llama-swap;
    missing = builtins.filter (n: !(o.services.llama-swap ? ${n})) [ "enable" "port" "settings" ];
    coder = ls.settings.models.coder or { };
    unit = c.systemd.services.llama-swap.serviceConfig;
    failed = c: map (a: a.message) (builtins.filter (a: !a.assertion) c.assertions);
    # The control: the service'"'"'s module alone on a machine without NixOS-WSL (no wsl options),
    # only its own assertions read. Not vgwsl2 with wsl.enable forced off: that evaluates every
    # assertion of a machine NixOS-WSL no longer sets up (its home-manager user then has two
    # home directories), which says nothing about this service.
    service = import "'"$root"'/nix/clan/services/llama-swap" { };
    bareMetal = (service.roles.server.perInstance {
      settings = { models = { }; port = 8080; idleUnload = 600; firstStartTimeout = 3600; };
    }).nixosModule { inherit lib; config = { }; options = { }; pkgs = { }; };
    bareMetalRefused = builtins.any
      (a: !a.assertion && lib.hasInfix "llama-swap: phase 1 serves from NixOS-WSL only" a.message)
      (lib.concatMap (part: part.assertions or [ ]) bareMetal.config.contents);
  in [
    (if missing == [ ] && o ? wsl.useWindowsDriver then "ok"
     else "not declared at the pin: ${toString missing}${lib.optionalString (!(o ? wsl.useWindowsDriver)) " wsl.useWindowsDriver"}")
    (if ls.enable && ls.port == 8080 && (!(o.services.llama-swap ? listenAddress) || ls.listenAddress == "127.0.0.1") then "ok"
     else "llama-swap isn'"'"'t on 127.0.0.1:8080")
    (if lib.hasInfix "/bin/llama-swap-coder --port \${PORT}" (coder.cmd or "") && (coder.ttl or 0) == 600 then "ok"
     else "the coder model: ${builtins.toJSON coder}")
    (if !(ls.settings ? hooks) && c.systemd.services.llama-swap-fetch.wantedBy == [ ] then "ok"
     else "something loads or downloads at boot")
    (if unit.User == "llama-swap" && builtins.elem "/dev/dxg rw" (lib.toList unit.DeviceAllow) && c.wsl.useWindowsDriver then "ok"
     else "no GPU for the unit: ${builtins.toJSON { inherit (unit) User DeviceAllow; }}")
    (if failed c == [ ] then "ok" else "assertions fail: ${builtins.toJSON (failed c)}")
    (if bareMetalRefused then "ok"
     else "control: on a machine without NixOS-WSL the service didn'"'"'t refuse")
  ]' 2>&1 | tail -n 1)"

if [[ "$got" == '["ok","ok","ok","ok","ok","ok","ok"]' ]]; then
  echo "  ok    vgwsl2 serves the coder through llama-swap on 127.0.0.1:8080, on demand, with the GPU"
else
  echo "  FAIL  $got"
  exit 1
fi
