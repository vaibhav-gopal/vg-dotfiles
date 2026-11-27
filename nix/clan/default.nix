# The clan (clan.lol): the machines Clan manages and deploys, and which Clan services each runs (the
# inventory). Machines move in one at a time: a host here is built from its sub-flake's modules
# (mkClanMachine) plus Clan's, and every other host stays on its sub-flake's nixosSystem/darwinSystem;
# the master flake merges both into one nixosConfigurations. Vars (keys, prompts) live in vars/ and
# sops/ at the repo root, made by `clan vars generate`. docs/clan.md says how to add a machine and
# deploy one.
# tend: vg-dotfiles/Composition
{ self, clan-core, lib, nixos-src, wsl-src, buildbot-nix, baseArgs }:
let
  inherit (baseArgs) configurations;

  # which sub-flake builds a host's modules, by its nixType in `configurations`
  subFlakes = { nixos = nixos-src; nixos-wsl = wsl-src; };
  fromSubFlake = name: subFlakes.${configurations.${name}.nixType}.outputs.mkClanMachine baseArgs name;

  # the machines in the clan, with their inventory entries. Clan reaches each by its tailnet name
  # (MagicDNS), as root: `clan machines update <host>`.
  machines = {
    # NixOS-WSL: updated only (`clan machines install` doesn't apply to WSL)
    vgwsl2 = { };
    # offline for now; joins the tailnet through the tailscale instance below once it's installed
    vgnixmini = { };
  };

  # The tailnet's MagicDNS suffix (`<name>.ts.net`, the admin console's DNS page): a machine's
  # name on the tailnet is `<host>.<tailnetDomain>`. Read only by what needs a full name (the
  # buildbot master's URL); set it before vgkraken joins.
  tailnetDomain = throw "nix/clan/default.nix: set tailnetDomain to the tailnet's MagicDNS suffix (the admin console's DNS page, e.g. tail1234.ts.net)";

  # the buildbot master's reach: the web UI on the tailnet, GitHub's webhook path alone through Funnel
  buildbotReach = import ./buildbot-reach.nix;

  # The GitHub repos CI builds (owner/name), listed one by one: a repo here that also has the
  # topic gets every push and every pull request evaluated and built on vgkraken, a fork's PR
  # included, by whoever opened it (its builds reach the internet only: build-egress.nix). List
  # private repos, or public ones where that's acceptable (docs/clan.md: who can run code on
  # vgkraken). The user's to choose before vgkraken joins.
  ciRepos = throw "nix/clan/default.nix: list the GitHub repos CI builds in ciRepos (owner/name; docs/clan.md: who can run code on vgkraken)";
in
clan-core.lib.clan {
  inherit self;
  # The clan's folder, where machines read their vars (vars/, sops/): the repo root, not nix/. The
  # clan CLI only works against the root flake (it re-exports this clan; flake.nix says why) and
  # writes vars beside the flake it's given, so both sides agree only at the root. A path, so it's
  # the root of the same source tree whether nix/ is evaluated as `./nix` or through the root flake.
  directory = ../..;
  meta.name = "vg";
  # one set for every machine: a host's own args come in as module args (mkClanMachine)
  specialArgs = { };

  machines = lib.mapAttrs (name: _: {
    imports = [
      (fromSubFlake name)
      ./estate.nix
      # moving under Clan changes nothing on a machine but what this repo asks for
      ./inert.nix
    ]
    # a CI worker's builds reach the internet only (core.egress, the NixOS core's)
    ++ lib.optional (configurations.${name}.nixType == "nixos") ./build-egress.nix;
  }) machines;

  # this repo's Clan services (nix/clan/services/<name>, laid out as clan-community's)
  modules = {
    "@vg/builders" = import ./services/builders;
    "@vg/tailscale" = import ./services/tailscale;
    # called with the pinned buildbot-nix flake, whose NixOS modules it imports
    "@vg/buildbot-nix" = import ./services/buildbot-nix { inherit buildbot-nix; };
    "@vg/llama-swap" = import ./services/llama-swap;
  };

  inventory = {
    machines = lib.mapAttrs (name: entry: entry // {
      deploy.targetHost = "root@${name}";
    }) machines;

    instances = {
      # Local LLMs (docs/llm-serving.md), phase 1: the coder on vgwsl2, served on 127.0.0.1:8080
      # for opencode, loaded on its first request and stopped when idle (the GPU is shared with games)
      llm = {
        module = { name = "@vg/llama-swap"; input = "self"; };
        roles.server.machines.vgwsl2.settings.models = { inherit (import ./llm-roles.nix) coder; };
      };

      # The tailnet, joined with an auth key (a vars prompt). Only machines with no tailscale yet:
      # vgwsl2 and the vgsquid servers join through modules.tailscale (an interactive first
      # `tailscale up`), which sets the same services.tailscale; each moves here (and drops
      # modules.tailscale) once it's given a key. Tailscale SSH and the trusted interface match
      # modules.tailscale's defaults.
      tailscale = {
        module = { name = "@vg/tailscale"; input = "self"; };
        roles.default.machines.vgnixmini = { };
        roles.default.settings = { ssh = true; trustInterface = true; };
        # a machine's local services on the tailnet over HTTPS, and single paths public through
        # Funnel: vgkraken's buildbot web UI (its nginx, port 80) at https://vgkraken.<tailnetDomain>,
        # and only GitHub's webhook path public (buildbot-reach.nix), once vgkraken is in the clan
        roles.serve.machines = lib.optionalAttrs (machines ? vgkraken) {
          vgkraken.settings = { inherit (buildbotReach) routes funnel; };
        };
      };
    }
    //
      # Waits on vgkraken joining the clan: an instance can't name a machine outside it, so these
      # turn on when vgkraken is added above.
      lib.optionalAttrs (machines ? vgkraken) {
        # Remote builds on vgkraken for every other machine. Its maxJobs and speedFactor are set
        # from the machine then, and its publicHostKey from
        # `base64 -w0 /etc/ssh/ssh_host_ed25519_key.pub` on it.
        builders = {
          module = { name = "@vg/builders"; input = "self"; };
          # the service's defaults until then: kvm, nixos-test and big-parallel, one job
          roles.builder.machines.vgkraken.settings = { };
          roles.client.tags = [ "all" ];
        };

        # CI (buildbot-nix): master and worker on vgkraken, its web UI on the tailnet (the serve
        # route above). Needs the GitHub App first (docs/clan.md: CI with buildbot-nix), its ids
        # and keys given to `clan vars generate vgkraken`.
        buildbot = {
          module = { name = "@vg/buildbot-nix"; input = "self"; };
          roles.master.machines.vgkraken.settings = {
            domain = "vgkraken.${tailnetDomain}";
            admins = [ "vaibhav-gopal" ];
            # these repos only, listed explicitly (the topic stays on as upstream applies it)
            repoAllowlist = ciRepos;
            # GitHub's webhooks come in through Funnel, on its own port (buildbot-reach.nix)
            webhookBaseUrl = "https://vgkraken.${tailnetDomain}:${toString buildbotReach.hookPort}/";
          };
          roles.worker.machines.vgkraken.settings.cores =
            throw "nix/clan/default.nix: set the buildbot worker's cores from `nproc` on vgkraken";
        };
      };
  };
}
