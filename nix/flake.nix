# master flake: composes the NixOS, nix-darwin and NixOS-WSL sub-flakes into one set of machines.
# tend: vg-dotfiles/Composition
{
  description = "Master Flake Composition";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";
    # Local sub-flakes
    nixos-src.url = "path:./nixos";
    darwin-src.url = "path:./nix-darwin";
    wsl-src.url = "path:./nixos-wsl";
    # Clan (clan.lol), the machines it manages (./clan), at its 26.05 release. It keeps its own nixpkgs:
    # Clan's guide says not to make it follow a stable one; its machines build with this flake's
    # `nixpkgs` (the input of that name in the flake Clan is given).
    clan-core.url = "https://git.clan.lol/clan/clan-core/archive/26.05.tar.gz";
    # buildbot-nix's NixOS modules, for the buildbot-nix Clan service (nix/clan/services/buildbot-nix),
    # pinned by flake.lock. Its packages build with the machines' nixpkgs (26.05), so one nixpkgs runs
    # the CI; if a pin needs a newer nixpkgs than that, drop the follows and say so here.
    buildbot-nix.url = "github:nix-community/buildbot-nix";
    buildbot-nix.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { self, nixpkgs, nixos-src, darwin-src, wsl-src, clan-core, buildbot-nix, ... }:
    let
      # attribute set of all configurations
      configurations = {
        vgkraken = {
          username = "vaibhav";
          system = "x86_64-linux";
          hostname = "vgkraken";
          version = "26.05"; # remember this is state version not nixpkgs version! (fresh install on 26.05)
          homedirectory = "/home/vaibhav";
          nixType = "nixos";
        };
        vgnixmini = {
          username = "vaibhav";
          system = "x86_64-linux";
          hostname = "vgnixmini";
          version = "25.11";
          homedirectory = "/home/vaibhav";
          nixType = "nixos";
        };
        vgsquid-azul = {
          username = "vaibhav";
          system = "x86_64-linux";
          hostname = "vgsquid-azul";
          version = "25.11";
          homedirectory = "/home/vaibhav";
          nixType = "nixos";
        };
        vgsquid-onyx = {
          username = "vaibhav";
          system = "x86_64-linux";
          hostname = "vgsquid-onyx";
          version = "25.11";
          homedirectory = "/home/vaibhav";
          nixType = "nixos";
        };
        vgsquid-jade = {
          username = "vaibhav";
          system = "x86_64-linux";
          hostname = "vgsquid-jade";
          version = "26.05"; # fresh install on 26.05
          homedirectory = "/home/vaibhav";
          nixType = "nixos";
        };
        vgwsl2 = {
          username = "vaibhav";
          hostname = "vgwsl2";
          system = "x86_64-linux";
          version = "25.11";
          homedirectory = "/home/vaibhav";
          nixType = "nixos-wsl";
        };
        vgmacbook = {
          username = "vaibhav";
          system = "aarch64-darwin";
          hostname = "vgmacbook";
          version = "25.11"; # remember this is state version not nixpkgs version!
          homedirectory = "/Users/vaibhav";
          nixType = "nix-darwin";
        };
      };

      baseArgs = { 
        inherit configurations;
        rootSelf = self;
      };

      # the clan: the machines Clan manages (nix/clan), each built from its sub-flake's modules
      clan = import ./clan {
        inherit self clan-core nixos-src wsl-src baseArgs buildbot-nix;
        inherit (nixpkgs) lib;
      };

      clanCli = system: { clan-cli = clan-core.packages.${system}.clan-cli; };
    in {
      # EXPORTS: `configurations` and `estate` are read by others (Tend's estate, vg-paradigms' layers
      # above), so their shape is a contract: renaming or removing a field, or changing what one means,
      # bumps `exports.version` (adding a field doesn't). nix/scripts/tests/exports.test.sh checks the shape.
      # The version lives here, not inside them: both are keyed by host name.
      exports = {
        version = 1;
        outputs = [ "configurations" "estate" ];
      };

      # the machine table itself, so scripts can look a host up without evaluating its system
      # (nix/scripts/bootstrap reads its nixType and username before any hardware config exists)
      # Export (exports.version): host = { username, system, hostname, version, homedirectory, nixType }
      inherit configurations;

      # make all nixos configurations: a host in the clan is Clan's (its sub-flake's modules and Clan's),
      # the rest are still their sub-flake's own nixosSystem
      nixosConfigurations = (nixos-src.outputs.mkNixos baseArgs) // (wsl-src.outputs.mkNixos baseArgs)
        // clan.config.nixosConfigurations;
      darwinConfigurations = (darwin-src.outputs.mkNixos baseArgs);

      # what the clan CLI reads, through the root flake's re-export (it evaluates the flake at the git
      # root): `nix run .#clan-cli -- machines list` from the repo root (docs/clan.md)
      inherit (clan.config) clanInternals;
      clan = clan.config;
      packages.x86_64-linux = clanCli "x86_64-linux";
      packages.aarch64-darwin = clanCli "aarch64-darwin";

      # the NixOS VM tests (nix/nixos/tests): `nix build -L ./nix#checks.x86_64-linux.<name>`
      checks = nixpkgs.lib.recursiveUpdate (nixos-src.outputs.mkChecks baseArgs) {
        # the llama-swap service's launchers and model download (nix/clan/checks.nix), no llama.cpp built
        x86_64-linux = import ./clan/checks.nix {
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
          inherit (nixpkgs) lib;
        };
      };

      # make all home-manager configurations 
      # -- NOTE: This should NOT be used for home-manager use! I know, why the fuck does it exist then? Purely for nix-eval so I can debug home-manager options!
      # -- It is MUCH more convenient to use home-manager as a nixos module instead, which is how its configured currently. (See the sub-flakes)
      # -- Hence, we do both!
      homeConfigurations = (nixos-src.outputs.mkHome baseArgs) // (wsl-src.outputs.mkHome baseArgs) // (darwin-src.outputs.mkHome baseArgs);

      # per host: the system services it runs (and where it's hosted), for Tend's estate:
      # `nix eval --json nix#estate` (modules/estate.nix ; a host without its hardware config yet still answers)
      # Export (exports.version): host = { services = [ { name, kind, unit?, tailnet_only?, notes? } ], hosted_on? }
      # what the admin `dot` evaluates per machine (nix/dot/eval.nix)
      dot = nixpkgs.lib.mapAttrs (_: import ./dot/eval.nix) (self.nixosConfigurations // self.darwinConfigurations);

      estate = nixpkgs.lib.mapAttrs (_: sys: sys.config.estate.export)
        (self.nixosConfigurations // self.darwinConfigurations);

      # reusable modules ; use within sub-flakes by accessing rootSelf.nixosModules
      nixosModules = {
        usrlib = import ./modules/usrlib.nix;
        home = import ./modules/home.nix;
        profiles = import ./modules/profiles.nix;
        nix = import ./modules/nix.nix;
        estate = import ./modules/estate.nix;
      };

      homeModules = {
        home = import ../home/default.nix;
      };
    };
}