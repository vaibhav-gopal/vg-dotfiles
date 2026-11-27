# llama-swap: a Clan service for local LLMs on a machine's GPU (from manyhands). NixOS's
# services.llama-swap runs the proxy, on 127.0.0.1; each model is a role (nix/clan/llm-roles.nix):
# a llama-server llama-swap starts on the first request for it and stops after `idleUnload`
# seconds idle, never at boot, since the GPU is shared with games. A model's GGUF is fetched on its
# first start (or ahead of it: `systemctl start llama-swap-fetch`). Phase 1 serves from NixOS-WSL
# only: the GPU through /dev/dxg and the Windows driver's libraries. README.md is the manual;
# docs/llm-serving.md the tuning.
# tend: vg-dotfiles/Clan
{ ... }:
{
  _class = "clan.service";
  manifest.name = "llama-swap";
  manifest.description = "Local LLMs with llama.cpp behind llama-swap: each model starts on its first request and stops when idle";
  manifest.categories = [ "System" ];
  manifest.readme = builtins.readFile ./README.md;
  manifest.exports.out = [ ];

  roles.server = {
    description = "Serves the instance's models on 127.0.0.1:<port> (OpenAI-compatible), each loaded on demand";
    interface = { lib, ... }: {
      options = {
        models = lib.mkOption {
          type = lib.types.attrsOf (lib.types.submodule {
            options = {
              description = lib.mkOption { type = lib.types.str; description = "What the model is for"; };
              backend = lib.mkOption {
                type = lib.types.enum [ "cuda" ];
                description = "llama.cpp's build: cuda (phase 1: NixOS-WSL with an NVIDIA card)";
              };
              model = {
                repo = lib.mkOption { type = lib.types.str; description = "Hugging Face repo"; };
                rev = lib.mkOption { type = lib.types.str; description = "Its revision (a commit)"; };
                file = lib.mkOption { type = lib.types.str; description = "The GGUF file"; };
                sha256 = lib.mkOption { type = lib.types.str; description = "The file's sha256"; };
              };
              context = lib.mkOption { type = lib.types.ints.positive; description = "-c, the context in tokens"; };
              expertsInRam = lib.mkOption {
                type = lib.types.nullOr lib.types.ints.unsigned;
                default = null;
                description = "--n-cpu-moe: expert layers kept in RAM (never repeat it in args: repeats add up)";
              };
              args = lib.mkOption { type = lib.types.listOf lib.types.str; default = [ ]; description = "llama-server's other arguments"; };
            };
          });
          description = "The models it serves, by the name clients ask for (llm-roles.nix)";
        };
        port = lib.mkOption {
          type = lib.types.port;
          default = 8080;
          description = "llama-swap's port on 127.0.0.1 (opencode's baseURL)";
        };
        idleUnload = lib.mkOption {
          type = lib.types.ints.positive;
          default = 600;
          description = "Seconds a model may sit idle before llama-swap stops it and frees the GPU";
        };
        firstStartTimeout = lib.mkOption {
          type = lib.types.ints.positive;
          default = 3600;
          description = "Seconds llama-swap waits for a model to come up (healthCheckTimeout): its first start downloads tens of GB";
        };
      };
    };

    perInstance = { settings, ... }: {
      nixosModule = { config, lib, options, pkgs, ... }:
        let
          launch = import ./launcher.nix { inherit lib; };
          stateDir = "/var/lib/llama-swap";
          modelsDir = "${stateDir}/models";
          llamaCpp.cuda = pkgs.llama-cpp.override { cudaSupport = true; };
          isWsl = (options ? wsl.enable) && config.wsl.enable;

          fetch = name: role: pkgs.writeShellApplication {
            name = "llama-swap-fetch-${name}";
            runtimeInputs = [ pkgs.coreutils pkgs.curl pkgs.util-linux ];
            text = launch.fetchText modelsDir role;
          };
          launcher = name: role: pkgs.writeShellApplication {
            name = "llama-swap-${name}";
            runtimeInputs = [ pkgs.coreutils pkgs.curl pkgs.util-linux llamaCpp.${role.backend} ];
            text = launch.launcherText modelsDir name role;
          };
        in
        {
          config = lib.mkMerge [
          {
            assertions = [{
              assertion = isWsl;
              message = "llama-swap: phase 1 serves from NixOS-WSL only (the GPU through /dev/dxg); a bare-metal machine needs /dev/dri and the render group in this service first (docs/llm-serving.md)";
            }];

            services.llama-swap = {
              enable = true;
              inherit (settings) port;
              settings = {
                healthCheckTimeout = settings.firstStartTimeout;
                # no hooks.on_startup.preload: nothing loads until it's asked for
                models = lib.mapAttrs (name: role: {
                  cmd = "${launcher name role}/bin/llama-swap-${name} --port \${PORT}";
                  ttl = settings.idleUnload;
                }) settings.models;
              };
            } // lib.optionalAttrs (options.services.llama-swap ? listenAddress) {
              listenAddress = "127.0.0.1";
            };

            # one static user, so the models the fetch unit downloads are the server's
            users.users.llama-swap = { isSystemUser = true; group = "llama-swap"; home = stateDir; };
            users.groups.llama-swap = { };

            systemd.services.llama-swap.serviceConfig = {
              DynamicUser = lib.mkForce false;
              User = "llama-swap";
              Group = "llama-swap";
              StateDirectory = "llama-swap";
              # the GPU: CUDA under WSL opens /dev/dxg, maps memory executable and uses ioctls the
              # module's hardening may filter
              PrivateDevices = lib.mkForce false;
              DeviceAllow = lib.mkForce [ "/dev/dxg rw" ];
              MemoryDenyWriteExecute = lib.mkForce false;
              SystemCallFilter = lib.mkForce [ ];
            };

            # every model fetched ahead of its first request; started by hand, never at boot
            systemd.services.llama-swap-fetch = {
              description = "Download llama-swap's models (ahead of their first start)";
              after = [ "network-online.target" ];
              wants = [ "network-online.target" ];
              serviceConfig = {
                Type = "oneshot";
                User = "llama-swap";
                Group = "llama-swap";
                StateDirectory = "llama-swap";
              };
              script = lib.concatStringsSep "\n"
                (lib.mapAttrsToList (name: role: "${fetch name role}/bin/llama-swap-fetch-${name}") settings.models);
            };
          }
          # the Windows driver's libraries (libcuda) at /run/opengl-driver/lib, where nixpkgs' CUDA looks
          (lib.optionalAttrs (options ? wsl.useWindowsDriver) {
            wsl.useWindowsDriver = true;
            hardware.graphics.enable = true;
          })
          ];
        };
    };
  };
}
