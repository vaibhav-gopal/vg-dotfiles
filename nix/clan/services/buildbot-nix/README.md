# buildbot-nix

CI for Nix flakes with [buildbot-nix](https://github.com/nix-community/buildbot-nix). The master
watches the GitHub repos its GitHub App is installed on (those with the topic, or an allowlist),
evaluates each push's and pull request's flake checks with nix-eval-jobs, has the workers build
them, and reports every check back to GitHub on the commit. Upstream's NixOS modules
(`buildbot-master`, `buildbot-worker`) do the work; this service gives them their secrets as Clan
vars and connects the workers to the master.

## Roles

- **master** (one per instance): `services.buildbot-nix.master` with the GitHub backend (GitHub App
  and OAuth login), its PostgreSQL database and its web UI behind nginx on `domain`, as upstream
  sets them up. Upstream's nginx virtual host is plain HTTP on port 80: TLS is whoever stands in
  front (tailscale serve, or `enableACME`/`forceSSL` on the virtual host for a public name). When a
  worker is on another machine, the workers' port (9989) opens on `workerInterface` only.
- **worker**: `services.buildbot-nix.worker`, `cores` worker processes, connecting to the master
  (`localhost` when it's the same machine, else the master's name, its tailnet name under MagicDNS)
  with the instance's password. Its name on the master is the machine's name.

## Settings

Master:

| setting | default | what |
| --- | --- | --- |
| `domain` | none | the name it's reached at: the nginx virtual host, and the base of the webhook (`https://<domain>/change_hook/github`) and OAuth callback URLs |
| `webhookBaseUrl` | upstream's (the master's URL) | where GitHub's webhooks reach it, with a trailing slash (`<webhookBaseUrl>change_hook/github`): a public Funnel port when the master itself is tailnet-only |
| `useHTTPS` | `true` | whether `domain` is reached over HTTPS (it is behind tailscale serve) |
| `admins` | `[ ]` | GitHub users who may administer buildbot |
| `topic` | `"build-with-buildbot"` | build every repo the app is installed on that has this topic; `null`: no topic filter |
| `repoAllowlist` | `null` | only these `owner/name` repos |
| `buildSystems` | `[ "x86_64-linux" ]` | the systems whose checks it builds |
| `evalWorkerCount` | upstream's | parallel evaluation workers |
| `evalMaxMemorySize` | `4096` | MiB per evaluation worker |
| `workerInterface` | `"tailscale0"` | where remote workers connect from |

Worker:

| setting | default | what |
| --- | --- | --- |
| `cores` | none | builds it runs at once; set it from `nproc` on the machine |

## Vars

On the master, `buildbot-github`, all prompted (docs/clan.md says where each comes from):

| file | secret | what |
| --- | --- | --- |
| `appId` | no (read at evaluation) | the GitHub App's ID |
| `appSecretKey` | yes | the app's private key (`.pem`) |
| `webhookSecret` | yes | the secret buildbot-nix signs the hooks it creates on each repo with (the App's own webhook stays off) |
| `oauthId` | no (read at evaluation) | the app's Client ID |
| `oauthSecret` | yes | the app's client secret |

The two public ones are read when the master evaluates, so `clan vars generate <master>` comes
before the master's first evaluation (`check.sh` included).

Made by `clan vars generate`, no prompt:

- `buildbot-worker-<instance>` (shared): the workers' password, the same on the master and every
  worker.
- `buildbot-workers-<instance>` (master): `workers.json`, each worker's name, `cores` and the
  password; remade when the workers or their cores change.

## Example

```nix
inventory.instances.buildbot = {
  module = { name = "@vg/buildbot-nix"; input = "self"; };
  roles.master.machines.big-box.settings = {
    domain = "big-box.example-tailnet.ts.net";
    webhookBaseUrl = "https://big-box.example-tailnet.ts.net:8443/";
    admins = [ "your-github-name" ];
  };
  roles.worker.machines.big-box.settings.cores = 16;
};
# the web UI and the OAuth login on the tailnet, over HTTPS; only the webhook path public, on 8443
inventory.instances.tailscale.roles.serve.machines.big-box.settings = {
  routes = [ { port = 80; } ];
  funnel = [ { port = 80; path = "/change_hook/github"; httpsPort = 8443; } ];
};
```

## Notes

- The service is called with the `buildbot-nix` flake input (`nix/flake.nix`), whose modules it
  imports. The `services.buildbot-nix.*` option names it sets are upstream's at that pin: they're
  checked by evaluating the master (docs/clan.md gives the commands), on every bump of the pin too.
- GitHub must reach the webhook (`/change_hook/github`) to start builds on pushes and PRs: tailscale
  serve is tailnet-only, so that path alone is made public with the tailscale service's `funnel`
  routes, on a port of its own, and `webhookBaseUrl` points there (docs/clan.md; the example below).
- What the workers build stays in their machines' stores: no binary cache is set up here
  (upstream can push to one; see its README).
