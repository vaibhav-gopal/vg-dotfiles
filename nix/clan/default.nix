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

  inventory = {
    machines = lib.mapAttrs (name: entry: entry // {
      deploy.targetHost = "root@${name}";
    }) machines;

    instances = { };
  };
}
