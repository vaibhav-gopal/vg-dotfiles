# tailscale

Joins machines to a tailnet with an auth key, unattended, with Tailscale SSH as a setting, and
serves a machine's local ports on the tailnet over HTTPS (`tailscale serve`).

## Roles

- **default**: `services.tailscale` on, logged in with the auth key from the machine's vars
  (`authKeyFile`, used only while the node isn't logged in yet).
- **serve**: a `tailscale-serve` unit that makes the machine's routes the whole serve config at every
  boot (`tailscale serve reset`, then one `tailscale serve --bg` per route), and resets it when the
  role is taken away. The machine must be in the default role too.

One instance per machine: the vars generator is the machine's `tailscale`, and a machine has one
tailscaled.

## Settings

default role:

| setting | default | what |
| --- | --- | --- |
| `ssh` | `false` | Tailscale SSH (`tailscale set --ssh=…`, at every boot, so `false` also undoes it) |
| `interfaceName` | `"tailscale0"` | the tailnet's interface |
| `trustInterface` | `false` | trust every port arriving over the tailnet |
| `extraSetFlags` | `[ ]` | more `tailscale set` flags |

serve role: `routes`, a list of `{ host ? "127.0.0.1", port, path ? "/", httpsPort ? 443 }`; each is
served at `https://<machine>.<tailnet>.ts.net:<httpsPort><path>`. HTTPS certificates must be on for
the tailnet (admin console, DNS).

## Vars

`tailscale` (per machine) prompts for the auth key (admin console, Settings > Keys; a one-off,
pre-approved key is enough, since it's used only for the first login) and keeps it as the secret
`authKey`. To give a machine a new one:

```sh
clan vars generate --generator tailscale --regenerate <machine>
```

## Example

```nix
inventory.instances.tailscale = {
  module = { name = "@vg/tailscale"; input = "self"; };
  roles.default.tags = [ "all" ];
  roles.default.settings = { ssh = true; trustInterface = true; };
  roles.serve.machines.server.settings.routes = [ { port = 8080; } { port = 3000; path = "/grafana"; } ];
};
```
