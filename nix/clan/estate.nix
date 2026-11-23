# The estate entries for what Clan's services turn on (nix/modules/estate.nix): this repo's modules
# list their own services where they turn them on, but a Clan service is written for any clan and
# knows nothing of `estate`, so each clan machine gets this glue instead.
# tend: vg-dotfiles/Composition
{ config, lib, ... }:
{
  estate.services =
    # joined by the tailscale Clan service (modules.tailscale lists its own)
    lib.optional (config.services.tailscale.enable && !config.modules.tailscale.enable) {
      name = "tailscale";
      unit = "tailscaled.service";
      notes = "own tailnet node, joined with an auth key by Clan's tailscale service";
    }
    # a builder in Clan's builders service
    ++ lib.optional config.nix.sshServe.enable {
      name = "nix-ssh";
      unit = "sshd.service";
      notes = "accepts remote Nix builds (Clan's builders service)";
    };
}
