# buildbot-nix: a Clan service for CI on Nix (nix-community/buildbot-nix). The `master` evaluates
# every flake check of the GitHub repos it's given (a GitHub App, the topic or an allowlist) and
# reports each one back to GitHub on the commit or PR; `worker`s build them. The GitHub App's
# credentials are vars prompts on the master; the workers' password is one shared var per
# instance. Upstream's NixOS modules do the work: this wires them to Clan's vars and roles.
# README.md is the manual; docs/clan.md says how to set up the GitHub App.
# tend: vg-dotfiles/Composition
#
# Called with the pinned buildbot-nix flake (nix/flake.nix's input), whose modules it imports. The
# services.buildbot-nix.* names below are upstream's at that pin: evaluating the master checks
# them (docs/clan.md: CI with buildbot-nix), and so does every bump of the pin.
{ buildbot-nix }:
{ ... }:
let
  # the buildbot master's port for workers (upstream's services.buildbot-master.pbPort default):
  # a worker on another machine connects to it over the tailnet
  pbPort = 9989;

  # one password per instance, shared by the master (workers.json) and every worker
  passwordGenerator = instanceName: "buildbot-worker-${instanceName}";
  passwordVars = pkgs: {
    share = true;
    files.password = { secret = true; };
    runtimeInputs = [ pkgs.openssl ];
    script = ''printf '%s' "$(openssl rand -hex 32)" > "$out/password"'';
  };
in
{
  _class = "clan.service";
  manifest.name = "buildbot-nix";
  manifest.description = "CI with buildbot-nix: a master that evaluates the flakes of GitHub repos and reports to GitHub, and workers that build them";
  manifest.categories = [ "System" ];
  manifest.readme = builtins.readFile ./README.md;
  manifest.exports.out = [ ];

  roles.master = {
    description = "The buildbot-nix master: the GitHub App backend, its web UI behind nginx, and the evaluation of each project's flake";
    interface = { lib, ... }: {
      options = {
        domain = lib.mkOption {
          type = lib.types.str;
          example = "vgkraken.example-tailnet.ts.net";
          description = "The name the master is reached at (its nginx virtual host, and the base of the webhook and OAuth URLs)";
        };
        useHTTPS = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether `domain` is reached over HTTPS (behind tailscale serve or a TLS proxy); buildbot builds its URLs with it";
        };
        webhookBaseUrl = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "https://vgkraken.example-tailnet.ts.net:8443/";
          description = "Where GitHub's webhooks reach the master, with a trailing slash (the hook is <webhookBaseUrl>change_hook/github), when that isn't `domain`: a public Funnel port; null: upstream's default, the master's own URL";
        };
        admins = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "GitHub users who may administer buildbot (reload projects, cancel and restart builds)";
        };
        topic = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = "build-with-buildbot";
          description = "Build every repo the GitHub App is installed on that has this topic; null: no topic filter";
        };
        repoAllowlist = lib.mkOption {
          type = lib.types.nullOr (lib.types.listOf lib.types.str);
          default = null;
          example = [ "vaibhav-gopal/vg-dotfiles" ];
          description = "Build only these repos (owner/name); null: every repo the topic selects";
        };
        buildSystems = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ "x86_64-linux" ];
          description = "The systems whose checks it builds (each needs a worker or remote builder for it)";
        };
        evalWorkerCount = lib.mkOption {
          type = lib.types.nullOr lib.types.ints.positive;
          default = null;
          description = "Parallel nix-eval-jobs workers; null: upstream's default";
        };
        evalMaxMemorySize = lib.mkOption {
          type = lib.types.ints.positive;
          default = 4096;
          description = "MiB an evaluation worker may use before it's restarted (nix-eval-jobs --max-memory-size)";
        };
        workerInterface = lib.mkOption {
          type = lib.types.str;
          default = "tailscale0";
          description = "Where workers on other machines connect from: the firewall opens the workers' port there only";
        };
      };
    };

    perInstance = { instanceName, settings, roles, machine, ... }: {
      nixosModule = { config, lib, pkgs, ... }:
        let
          workers = roles.worker.machines or { };
          remoteWorkers = lib.filterAttrs (name: _: name != machine.name) workers;
          github = config.clan.core.vars.generators.buildbot-github.files;
          # a public var's value, as the prompt gave it (read at evaluation: generate the vars first)
          value = file: lib.strings.trim file.value;
        in
        {
          imports = [ buildbot-nix.nixosModules.buildbot-master ];

          assertions = [{
            assertion = builtins.length (builtins.attrNames (roles.master.machines or { })) == 1;
            message = "buildbot-nix: an instance has one master";
          }];

          clan.core.vars.generators = {
            # the GitHub App (docs/clan.md: CI with buildbot-nix): its ids are public, read at evaluation
            buildbot-github = {
              prompts = {
                appId = { description = "GitHub App ID (the app's General page, \"App ID\")"; type = "line"; persist = false; };
                appSecretKey = { description = "GitHub App private key (the .pem the app's \"Generate a private key\" downloads)"; type = "multiline-hidden"; persist = false; };
                webhookSecret = { description = "Webhook secret for the hooks buildbot-nix creates on each repo (make one with `openssl rand -hex 32`; the App's own webhook stays off)"; type = "hidden"; persist = false; };
                oauthId = { description = "GitHub App Client ID (the app's General page, \"Client ID\")"; type = "line"; persist = false; };
                oauthSecret = { description = "GitHub App client secret (\"Generate a new client secret\")"; type = "hidden"; persist = false; };
              };
              files = {
                appId = { secret = false; };
                oauthId = { secret = false; };
                appSecretKey = { secret = true; };
                webhookSecret = { secret = true; };
                oauthSecret = { secret = true; };
              };
              script = ''
                for f in appId appSecretKey webhookSecret oauthId oauthSecret; do
                  cat "$prompts/$f" > "$out/$f"
                done
              '';
            };

            ${passwordGenerator instanceName} = passwordVars pkgs;

            # workers.json: every worker in the instance with the shared password; remade when the
            # workers or their cores change (validation)
            "buildbot-workers-${instanceName}" = {
              dependencies = [ (passwordGenerator instanceName) ];
              files."workers.json" = { secret = true; };
              runtimeInputs = [ pkgs.jq ];
              validation = lib.mapAttrs (_: w: w.settings.cores) workers;
              script = ''
                jq -n --rawfile pass "$in/${passwordGenerator instanceName}/password" \
                  --argjson workers ${lib.escapeShellArg (builtins.toJSON
                    (lib.mapAttrsToList (name: w: { inherit name; inherit (w.settings) cores; }) workers))} \
                  '$workers | map(. + { pass: $pass })' > "$out/workers.json"
              '';
            };
          };

          services.buildbot-nix.master = {
            enable = true;
            inherit (settings) domain useHTTPS admins buildSystems evalMaxMemorySize;
            authBackend = "github";
            workersFile = config.clan.core.vars.generators."buildbot-workers-${instanceName}".files."workers.json".path;
            github = {
              appId = lib.toInt (value github.appId);
              appSecretKeyFile = github.appSecretKey.path;
              webhookSecretFile = github.webhookSecret.path;
              oauthId = value github.oauthId;
              oauthSecretFile = github.oauthSecret.path;
              inherit (settings) topic;
            } // lib.optionalAttrs (settings.repoAllowlist != null) {
              inherit (settings) repoAllowlist;
            };
          } // lib.optionalAttrs (settings.evalWorkerCount != null) {
            inherit (settings) evalWorkerCount;
          } // lib.optionalAttrs (settings.webhookBaseUrl != null) {
            inherit (settings) webhookBaseUrl;
          };

          # workers on other machines reach the master's port over the tailnet, nowhere else
          networking.firewall.interfaces.${settings.workerInterface}.allowedTCPPorts =
            lib.mkIf (remoteWorkers != { }) [ pbPort ];
        };
    };
  };

  roles.worker = {
    description = "A buildbot-nix worker: builds what the instance's master sends it, connecting with the instance's password";
    interface = { lib, ... }: {
      options.cores = lib.mkOption {
        type = lib.types.ints.positive;
        description = "How many builds it runs at once (its worker processes, and its entry in the master's workers.json): set it from `nproc` on the machine";
      };
    };

    perInstance = { instanceName, settings, roles, machine, ... }: {
      nixosModule = { config, lib, pkgs, ... }:
        let
          master = builtins.head (builtins.attrNames (roles.master.machines or { }) ++ [ null ]);
          isMaster = master == machine.name;
        in
        {
          imports = [ buildbot-nix.nixosModules.buildbot-worker ];

          assertions = [{
            assertion = master != null;
            message = "buildbot-nix: a worker needs a master in its instance";
          }];

          # the master declares the password generator already
          clan.core.vars.generators = lib.optionalAttrs (!isMaster) {
            ${passwordGenerator instanceName} = passwordVars pkgs;
          };

          services.buildbot-nix.worker = {
            enable = true;
            workers = settings.cores;
            workerPasswordFile = config.clan.core.vars.generators.${passwordGenerator instanceName}.files.password.path;
            # its name in workers.json is the machine's name, upstream's default (networking.hostName)
            masterUrl = "tcp:host=${if isMaster then "localhost" else master}:port=${toString pbPort}";
          };
        };
    };
  };
}
