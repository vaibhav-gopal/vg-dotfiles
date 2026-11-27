# builders: a Clan service for Nix remote builds. A `builder` accepts builds over SSH from the
# instance's clients (nix.sshServe's nix-ssh user, trusted by its daemon, its system-features set);
# a `client` sends its builds to every builder in the instance, with each one's systems and features.
# The SSH key is one pair per instance, shared by its machines and made by `clan vars generate`.
# README.md is the manual.
# tend: vg-dotfiles/Composition
{ ... }:
let
  # the instance's client key, one generator shared by every machine in the instance: the clients
  # deploy the private key, the builders trust the public one
  generatorName = instanceName: "builders-${instanceName}";
  keyGenerator = pkgs: instanceName: {
    share = true;
    files."id_ed25519" = { secret = true; };
    files."id_ed25519.pub" = { secret = false; };
    runtimeInputs = [ pkgs.openssh ];
    script = ''
      ssh-keygen -t ed25519 -N "" -C "nix-builders-${instanceName}" -f "$out/id_ed25519"
    '';
  };
in
{
  _class = "clan.service";
  manifest.name = "builders";
  manifest.description = "Nix remote builders: clients send their builds over SSH to the builders, with each builder's systems and features";
  manifest.categories = [ "System" ];
  manifest.readme = builtins.readFile ./README.md;
  manifest.exports.out = [ ];

  roles.builder = {
    description = "Accepts remote builds from the instance's clients over SSH (nix-ssh, a trusted user)";
    interface = { lib, ... }: {
      options = {
        hostName = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "How clients reach this builder over SSH; null: the machine's name (its tailnet name under MagicDNS)";
        };
        systems = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ "x86_64-linux" ];
          description = "The systems it builds for";
        };
        maxJobs = lib.mkOption {
          type = lib.types.ints.positive;
          default = 1;
          description = "How many builds a client sends it at once (nix.buildMachines' maxJobs)";
        };
        speedFactor = lib.mkOption {
          type = lib.types.ints.positive;
          default = 1;
          description = "How much faster than the others it is; clients prefer the fastest free builder";
        };
        supportedFeatures = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ "kvm" "nixos-test" "big-parallel" ];
          description = "The builder's nix system-features, and what clients may send it (add \"benchmark\" for a quiet machine)";
        };
        publicHostKey = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Its SSH host key, base64 (`base64 -w0 /etc/ssh/ssh_host_ed25519_key.pub` on it), so clients know it; null: root's known_hosts must have it";
        };
        connectTimeout = lib.mkOption {
          type = lib.types.ints.positive;
          default = 5;
          description = "Seconds a client's SSH waits to reach it (ConnectTimeout) before giving up on it for that build: an offline builder (a dual-boot machine in its other OS) then costs each build that long, not the TCP timeout";
        };
      };
    };

    perInstance = { instanceName, settings, ... }: {
      nixosModule = { config, lib, pkgs, ... }: {
        clan.core.vars.generators.${generatorName instanceName} = keyGenerator pkgs instanceName;

        # nix-ssh: a user whose only command is the nix daemon, for the instance's key
        nix.sshServe = {
          enable = true;
          protocol = "ssh-ng";
          write = true;
          keys = [
            (lib.removeSuffix "\n" config.clan.core.vars.generators.${generatorName instanceName}.files."id_ed25519.pub".value)
          ];
        };
        # trusted, so clients can hand it unsigned derivations and paths
        nix.settings.trusted-users = [ "nix-ssh" ];
        nix.settings.system-features = settings.supportedFeatures;
      };
    };
  };

  roles.client = {
    description = "Sends its builds to every builder in the instance (itself excepted)";

    perInstance = { instanceName, roles, machine, ... }: {
      nixosModule = { config, lib, pkgs, ... }:
        let
          builders = lib.filterAttrs (name: _: name != machine.name) (roles.builder.machines or { });
          isBuilder = (roles.builder.machines or { }) ? ${machine.name};
          key = config.clan.core.vars.generators.${generatorName instanceName}.files."id_ed25519".path;
          hostOf = name: builder: if builder.settings.hostName != null then builder.settings.hostName else name;
        in
        {
          # a builder declares the generator already (and needs no client key for itself)
          clan.core.vars.generators = lib.optionalAttrs (!isBuilder) {
            ${generatorName instanceName} = keyGenerator pkgs instanceName;
          };

          nix.distributedBuilds = true;
          # a builder fetches what the caches have rather than having it copied from the client
          nix.settings.builders-use-substitutes = true;
          # the daemon's SSH to each builder gives up after its connectTimeout: an offline builder
          # stalls a build seconds, not minutes (the trailing `Host *` keeps later lines global)
          programs.ssh.extraConfig = lib.concatStrings (lib.mapAttrsToList (name: builder: ''
            Host ${hostOf name builder}
              ConnectTimeout ${toString builder.settings.connectTimeout}
          '') builders) + lib.optionalString (builders != { }) "Host *\n";

          nix.buildMachines = lib.mapAttrsToList (name: builder: {
            hostName = hostOf name builder;
            sshUser = "nix-ssh";
            sshKey = key;
            protocol = "ssh-ng";
            inherit (builder.settings) systems maxJobs speedFactor supportedFeatures;
          } // lib.optionalAttrs (builder.settings.publicHostKey != null) {
            inherit (builder.settings) publicHostKey;
          }) builders;
        };
    };
  };
}
