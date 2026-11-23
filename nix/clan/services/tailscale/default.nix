# tailscale: a Clan service that joins machines to a tailnet with an auth key (a vars prompt), with
# Tailscale SSH as a setting, and serves local ports on the tailnet (`tailscale serve`) from a
# machine's routes. README.md is the manual.
# tend: vg-dotfiles/Composition
{ ... }:
{
  _class = "clan.service";
  manifest.name = "tailscale";
  manifest.description = "Joins machines to a tailnet with an auth key, with optional Tailscale SSH, and serves local ports on it";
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
    description = "Serves local ports on the tailnet over HTTPS (`tailscale serve`); the machine joins through the default role";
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
    };

    perInstance = { settings, ... }: {
      nixosModule = { config, lib, ... }:
        let
          tailscale = "${config.services.tailscale.package}/bin/tailscale";
          serve = r: "${tailscale} serve --bg --https=${toString r.httpsPort} --set-path=${lib.escapeShellArg r.path} "
            + lib.escapeShellArg "http://${r.host}:${toString r.port}";
        in
        {
          assertions = [{
            assertion = config.services.tailscale.enable;
            message = "tailscale's serve role needs the machine on the tailnet: put it in the default role too";
          }];

          # the routes are the whole serve config: reset, then each one; stopping (the role removed) resets it
          systemd.services.tailscale-serve = {
            description = "Serve this machine's routes on the tailnet";
            after = [ "tailscaled.service" "tailscaled-autoconnect.service" ];
            wants = [ "tailscaled.service" ];
            wantedBy = [ "multi-user.target" ];
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStop = "${tailscale} serve reset";
            };
            script = ''
              # wait (up to a minute) for the node to be logged in and up
              for _ in $(seq 60); do
                ${tailscale} status >/dev/null 2>&1 && break
                sleep 1
              done
              ${tailscale} serve reset
              ${lib.concatMapStringsSep "\n" serve settings.routes}
            '';
          };
        };
    };
  };
}
