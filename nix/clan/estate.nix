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
    }
    # Clan's buildbot-nix service (its options exist only where a role imports upstream's module)
    ++ lib.optional (config.services.buildbot-nix.master.enable or false) {
      name = "buildbot-master";
      unit = "buildbot-master.service";
      notes = "CI for the GitHub repos its app is installed on, web UI at ${config.services.buildbot-nix.master.domain} on the tailnet (Clan's buildbot-nix service)";
    }
    ++ lib.optional (config.services.buildbot-nix.worker.enable or false) {
      name = "buildbot-worker";
      unit = "buildbot-worker.service";
      notes = "builds for the buildbot-nix master (Clan's buildbot-nix service)";
    }
    # Clan's llama-swap service
    ++ lib.optional (config.services.llama-swap.enable or false) {
      name = "llama-swap";
      unit = "llama-swap.service";
      notes = "local LLMs (${lib.concatStringsSep ", " (builtins.attrNames config.services.llama-swap.settings.models)}) on 127.0.0.1:${toString config.services.llama-swap.port}, each loaded on its first request and stopped when idle (Clan's llama-swap service)";
    };
}
