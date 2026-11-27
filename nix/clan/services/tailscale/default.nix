# tailscale: a Clan service that joins machines to a tailnet with an auth key (a vars prompt), with
# Tailscale SSH as a setting, serves local ports on the tailnet (`tailscale serve`) from a
# machine's routes, and makes single paths public (`tailscale funnel`) from its funnel routes, each on
# an HTTPS port of its own. README.md is the manual.
# tend: vg-dotfiles/Composition
{ ... }:
{
  _class = "clan.service";
  manifest.name = "tailscale";
  manifest.description = "Joins machines to a tailnet with an auth key, with optional Tailscale SSH, serves local ports on it, and makes single paths public through Funnel";
  manifest.categories = [ "Network" ];
  manifest.readme = builtins.readFile ./README.md;
  manifest.exports.out = [ ];

  roles.default = {
    description = "Joins the tailnet: tailscaled, logged in with the auth key the machine's vars hold";
    interface = { lib, ... }: {
      options = {
        ssh = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Run Tailscale SSH (`tailscale set --ssh`, applied at every boot, so turning it off undoes it)";
        };
        interfaceName = lib.mkOption {
          type = lib.types.str;
          default = "tailscale0";
          description = "The tailnet's network interface";
        };
        trustInterface = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Trust every port arriving over the tailnet (networking.firewall.trustedInterfaces)";
        };
        extraSetFlags = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "More `tailscale set` flags, applied at every boot";
        };
      };
    };

    perInstance = { settings, ... }: {
      nixosModule = { config, lib, ... }: {
        clan.core.vars.generators.tailscale = {
          prompts.authKey = {
            description = "Tailscale auth key (admin console, Settings > Keys); used only for the first login";
            type = "line";
            persist = false;
          };
          files.authKey = { secret = true; };
          script = ''cat "$prompts/authKey" > "$out/authKey"'';
        };

        services.tailscale = {
          enable = true;
          inherit (settings) interfaceName;
          authKeyFile = config.clan.core.vars.generators.tailscale.files.authKey.path;
          # set flags, not up flags: they're re-applied at every boot, whether or not the node logs in again
          extraSetFlags = [ "--ssh=${lib.boolToString settings.ssh}" ] ++ settings.extraSetFlags;
        };

        networking.firewall.trustedInterfaces = lib.mkIf settings.trustInterface [ settings.interfaceName ];
      };
    };
  };

  roles.serve = {
    description = "Serves local ports on the tailnet over HTTPS (`tailscale serve`), and single paths on the internet (`tailscale funnel`) on ports of their own; the machine joins through the default role";
    interface = { lib, ... }: {
      options.routes = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule {
          options = {
            host = lib.mkOption {
              type = lib.types.str;
              default = "127.0.0.1";
              description = "Where the local service listens";
            };
            port = lib.mkOption {
              type = lib.types.port;
              description = "The local service's port";
            };
            path = lib.mkOption {
              type = lib.types.str;
              default = "/";
              description = "The path it's served at on the tailnet";
            };
            httpsPort = lib.mkOption {
              type = lib.types.port;
              default = 443;
              description = "The tailnet HTTPS port it's served on";
            };
          };
        });
        default = [ ];
        description = "Each local service to serve, as https://<machine>.<tailnet>.ts.net:<httpsPort><path>";
      };

      # Funnel opens a whole HTTPS port to the internet (everything served on it), not a path, so a
      # funnel route takes a port no serve route uses, and only funnel routes are served there.
      options.funnel = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule {
          options = {
            host = lib.mkOption {
              type = lib.types.str;
              default = "127.0.0.1";
              description = "Where the local service listens";
            };
            port = lib.mkOption {
              type = lib.types.port;
              description = "The local service's port";
            };
            path = lib.mkOption {
              type = lib.types.str;
              example = "/change_hook/github";
              description = "The one path made public, passed on to the local service unchanged (http://<host>:<port><path>); never `/`";
            };
            httpsPort = lib.mkOption {
              type = lib.types.enum [ 443 8443 10000 ];
              default = 8443;
              description = "The public HTTPS port (Funnel offers 443, 8443 and 10000); no serve route may use it";
            };
          };
        });
        default = [ ];
        description = "Paths made public on the internet through Tailscale Funnel, as https://<machine>.<tailnet>.ts.net:<httpsPort><path>; the tailnet policy must give the machine the `funnel` node attribute";
      };
    };

    perInstance = { settings, ... }: {
      nixosModule = { config, lib, ... }:
        let
          tailscale = "${config.services.tailscale.package}/bin/tailscale";
          # `tailscale serve`/`funnel` can wait forever (Funnel not allowed in the tailnet policy
          # prints a link and waits for it), so each gets `commandTimeout` seconds, and the unit a
          # start timeout over the whole script: a deploy fails on it instead of hanging
          waitUp = 60;
          commandTimeout = 20;
          bounded = cmd: "timeout ${toString commandTimeout} ${cmd}";
          serve = r: bounded ("${tailscale} serve --bg --https=${toString r.httpsPort} --set-path=${lib.escapeShellArg r.path} "
            + lib.escapeShellArg "http://${r.host}:${toString r.port}");
          # the mount path is stripped before proxying, so the target carries it back
          funnel = r: bounded ("${tailscale} funnel --bg --https=${toString r.httpsPort} --set-path=${lib.escapeShellArg r.path} "
            + lib.escapeShellArg "http://${r.host}:${toString r.port}${r.path}");
          servePorts = map (r: r.httpsPort) settings.routes;
          commands = 1 + builtins.length settings.routes + builtins.length settings.funnel;
        in
        {
          assertions = [{
            assertion = config.services.tailscale.enable;
            message = "tailscale's serve role needs the machine on the tailnet: put it in the default role too";
          }]
          ++ map (r: {
            assertion = !builtins.elem r.httpsPort servePorts;
            message = "tailscale: the funnel route ${r.path} uses HTTPS port ${toString r.httpsPort}, which a serve route uses too: Funnel would make that whole port public";
          }) settings.funnel
          ++ map (r: {
            assertion = lib.hasPrefix "/" r.path && r.path != "/";
            message = "tailscale: a funnel route makes one path public, not `${r.path}`";
          }) settings.funnel;

          # the routes are the whole serve config: reset, then each one; stopping (the role removed) resets it
          systemd.services.tailscale-serve = {
            description = "Serve this machine's routes on the tailnet";
            after = [ "tailscaled.service" "tailscaled-autoconnect.service" ];
            wants = [ "tailscaled.service" ];
            wantedBy = [ "multi-user.target" ];
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              # the wait for the node, every command's bound, and some slack: never a hung deploy
              TimeoutStartSec = waitUp + commandTimeout * commands + 30;
              ExecStop = "${tailscale} serve reset";
            };
            # (NixOS runs a unit's script with `set -e`: the first command that fails fails the unit)
            script = ''
              # wait (up to a minute) for the node to be logged in and up, or fail
              up=
              for _ in $(seq ${toString waitUp}); do
                if ${tailscale} status >/dev/null 2>&1; then up=1; break; fi
                sleep 1
              done
              if [ -z "$up" ]; then
                echo "tailscale-serve: the node isn't up after ${toString waitUp}s (logged out, or tailscaled down): nothing served" >&2
                exit 1
              fi
              ${bounded "${tailscale} serve reset"}
              ${lib.concatMapStringsSep "\n" serve settings.routes}
              ${lib.concatMapStringsSep "\n" funnel settings.funnel}
            '';
          };
        };
    };
  };
}
