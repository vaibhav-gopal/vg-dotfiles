# CI's builds reach the internet only: on a clan machine that runs a buildbot-nix worker, the Nix
# build users (nixbld) get core.egress (nix/nixos/modules/core/egress.nix), so a pull request's
# fixed-output derivations (the only builds with network) can't reach the LAN or the tailnet. The
# same holds for remote builds other machines send there (the builders service). Glue, like
# estate.nix: the Clan services are written for any clan and know nothing of this repo's modules.
# Imported on NixOS machines only (core.egress is the NixOS core's; nix/clan/default.nix).
# tend: vg-dotfiles/Clan/buildbot-nix
{ config, lib, ... }:
{
  config = lib.mkIf (config.services.buildbot-nix.worker.enable or false) {
    core.egress.groups = [ "nixbld" ];
  };
}
