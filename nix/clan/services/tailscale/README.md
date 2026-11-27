# tailscale

Joins machines to a tailnet with an auth key, unattended, with Tailscale SSH as a setting, and
serves a machine's local ports on the tailnet over HTTPS (`tailscale serve`), and single paths on
the internet (`tailscale funnel`).

## Roles

- **default**: `services.tailscale` on, logged in with the auth key from the machine's vars
  (`authKeyFile`, used only while the node isn't logged in yet).
- **serve**: a `tailscale-serve` unit that makes the machine's routes and funnel routes the whole
  serve config at every boot (`tailscale serve reset`, then one `tailscale serve --bg` per route and
  one `tailscale funnel --bg` per funnel route), and resets it when the role is taken away. The
  machine must be in the default role too. It can't hang a deploy: it fails if the node isn't up
  within 60 s, each `tailscale` call is killed after 20 s (`tailscale funnel` waits forever when
  the policy doesn't allow Funnel), and the unit has a start timeout over all of it.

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
served at `https://<machine>.<tailnet>.ts.net:<httpsPort><path>`, on the tailnet only. HTTPS
certificates must be on for the tailnet (admin console, DNS).

serve role, `funnel`: a list of `{ host ? "127.0.0.1", port, path, httpsPort ? 8443 }`, each one path
made public on the internet through Tailscale Funnel (`tailscale funnel --bg`), at
`https://<machine>.<tailnet>.ts.net:<httpsPort><path>`, proxied to `http://<host>:<port><path>`.
Funnel opens a whole HTTPS port, everything served on it, not a path: so a funnel route's
`httpsPort` (443, 8443 or 10000, the ports Funnel offers) must be one no serve route uses, and its
`path` can't be `/`; the role's assertions refuse either. The tailnet policy must give the machine
the `funnel` node attribute, or `tailscale funnel` waits for it, and fails the unit after 20 s.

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
