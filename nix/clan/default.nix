# The clan (clan.lol): the machines Clan manages and deploys, and which Clan services each runs (the
# inventory). Machines move in one at a time: a host here is built from its sub-flake's modules
# (mkClanMachine) plus Clan's, and every other host stays on its sub-flake's nixosSystem/darwinSystem;
# the master flake merges both into one nixosConfigurations. Vars (keys, prompts) live in nix/vars and
# nix/sops, made by `clan vars generate`. docs/clan.md says how to add a machine and deploy one.
# tend: vg-dotfiles/Composition
{ self, clan-core, lib, nixos-src, wsl-src, baseArgs }:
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
in
clan-core.lib.clan {
  inherit self;
  meta.name = "vg";
  # one set for every machine: a host's own args come in as module args (mkClanMachine)
  specialArgs = { };

  machines = lib.mapAttrs (name: _: {
    imports = [
      (fromSubFlake name)
      ./estate.nix
    ];
  }) machines;

  # this repo's Clan services (nix/clan/services/<name>, laid out as clan-community's)
  modules = {
    "@vg/builders" = import ./services/builders;
  };

  inventory = {
    machines = lib.mapAttrs (name: entry: entry // {
      deploy.targetHost = "root@${name}";
    }) machines;

    instances =
      # Remote builds on vgkraken for every other machine. Waits on vgkraken joining the clan: an
      # instance can't name a machine outside it, so this turns on when vgkraken is added above.
      # Its maxJobs and speedFactor are set from the machine then, and its publicHostKey from
      # `base64 -w0 /etc/ssh/ssh_host_ed25519_key.pub` on it.
      lib.optionalAttrs (machines ? vgkraken) {
        builders = {
          module = { name = "@vg/builders"; input = "self"; };
          roles.builder.machines.vgkraken.settings = {
            supportedFeatures = [ "kvm" "nixos-test" "big-parallel" ];
          };
          roles.client.tags = [ "all" ];
        };
      };
  };
}
