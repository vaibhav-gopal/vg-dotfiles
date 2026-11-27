# The clan

Machines are moving under [Clan](https://clan.lol) (clan-core, its 26.05 release), one at a time.
Clan builds and deploys a machine (`clan machines update`), keeps its keys and other vars, and runs
Clan services on it. Remote builders, then buildbot-nix for builds, tests and CI, come through it.

## How it's laid out

| Where | What |
| --- | --- |
| `nix/flake.nix` | the `clan-core` input; `nixosConfigurations` is the sub-flakes' own with Clan's merged over them, so `estate`, `dot` and `check-hosts.sh` see one set; `clan`, `clanInternals` and `packages.<system>.clan-cli` for the CLI |
| `flake.nix` (root) | takes `nix/` as its `machines` input and re-exports `clanInternals`, `clan`, `nixosConfigurations`, `darwinConfigurations`, `configurations`, `estate`, `exports` and `packages.<system>.clan-cli`, unchanged: the clan CLI reads the flake at the git root |
| `nix/clan/default.nix` | the clan: its machines, how Clan reaches them (`deploy.targetHost`), and the inventory (which machine runs which Clan service, with what settings) |
| `nix/clan/estate.nix` | the `estate` entries for what Clan services turn on (the services themselves know nothing of `estate`) |
| `nix/clan/services/<name>` | this repo's Clan services, laid out as clan-community's (`default.nix`, `README.md`): `builders`, `tailscale`, `buildbot-nix` and `llama-swap` (docs/llm-serving.md) |
| `nix/scripts/lock-root.sh` | writes the root `flake.lock`'s copy of `nix/flake.lock` (below) |
| `vars/`, `sops/` (root) | the machines' vars, written by `clan vars generate` (secrets encrypted, public values plain); commit them |

### Why a root flake, and two locks

The clan CLI doesn't evaluate `./nix` as a flake in a subfolder: it prefetches the flake it's given
(found from `.git` when there's no `--flake`) and evaluates `path:<store path>`, which drops `?dir=nix`.
So `clan machines list` read the root flake and found no `clanInternals`, from `nix/` too. The
root flake takes `nix/` as a relative path input (`machines.url = "path:./nix"`: read from the same
checkout, and able to reach `home/` above it as `nix/` does) and re-exports its outputs as they are.
`nix/` stays the source of truth, and every `./nix#…` path (thalam's `nix#estate`, `dot`, the
scripts) works as before.

That makes two locks: `nix/flake.lock`, the machines' pins, and `flake.lock`, which pins the root's
own `flake-utils` and carries a copy of every pin under `machines`. They must agree, or
`clan machines update` would build other inputs than `nixos-rebuild --flake ./nix#<host>`.

`nix/flake.lock` is the one source of those pins; the root's copy is generated from it, never
resolved by Nix at the root. Nix doesn't keep them equal on its own: locking or updating the root's
`machines` input resolves nix/'s inputs again, so the copy drifted from `nix/flake.lock` (the first
`nix flake lock` at the root did it). So:

- `nix/scripts/lock-root.sh` writes the `machines` subtree of `flake.lock` from `nix/flake.lock`
  (every node, its follows and its relative path inputs moved under `machines`), and keeps the
  root's own pins. Once written, Nix keeps it: an input whose flakeref didn't change keeps its lock,
  so `nix flake lock` at the root leaves it alone. Only `nix flake update` of `machines` (or of
  everything) at the root resolves it again; don't, run `dot update`.
- The root's `nixpkgs` follows `machines/nixpkgs`, so the repo pins one nixpkgs.
- `dot update` updates `nix/flake.lock`, then the root's `flake-utils`, then runs `lock-root.sh`.
- `nix/scripts/tests/locks.test.sh` (in `check.sh`) fails when a pin under `machines` differs from
  `nix/flake.lock`'s, and `lock-root.test.sh` checks the script on a drifted lock.

After changing `nix/flake.nix`'s inputs by hand (in a shell with jq: `nix develop` at the root):

```sh
nix flake lock ./nix              # nix/flake.lock: the new input's pin
nix flake lock                    # the root: adds what's new under machines (resolved again)
bash nix/scripts/lock-root.sh     # ... which this replaces with nix/flake.lock's pins
bash nix/scripts/tests/locks.test.sh
```

Since the CLI writes vars beside the flake it's given (the root), the clan's `directory` is the
repo root too (`nix/clan/default.nix`), so machines read their vars from the same `vars/` and `sops/`.
So `nix/` is evaluated only as part of the repo: `./nix#…` or `git+file://<repo>?dir=nix` (what
thalam reads), never `path:<repo>/nix`, which copies `nix/` alone, so anything reaching the clan
(`estate`, `nixosConfigurations`) fails with "path '/nix/store/' is not in the Nix store".

A clan machine is built from the same modules as before: its sub-flake's `mkClanMachine` gives Clan
the module list its `nixosSystem` uses, plus `./<host>`. Clan gives every machine one set of
`specialArgs`, so the host's own args (its row in `configurations`, its sub-flake's inputs,
`pkgs-unstable`) come in as module args, and home-manager gets them from `hostArgs`. The machine's
NixOS comes from the master flake's `nixpkgs` input (nixos-26.05); clan-core keeps its own nixpkgs
for the CLI, as Clan's guide asks.

Every other host stays on its sub-flake's `nixosSystem` or `darwinSystem` until it moves.

| Host | In the clan | Clan services |
| --- | --- | --- |
| `vgwsl2` | yes (update only) | `llama-swap` (`llm`: the coder, docs/llm-serving.md); its tailnet is `modules.tailscale` |
| `vgnixmini` | yes (offline; no hardware config yet, so it doesn't evaluate) | `tailscale`: joins with an auth key |
| `vgkraken` | not yet | will be the `builders` builder, and the `buildbot` master and worker |
| `vgsquid-*` | not yet | |
| `vgmacbook` | not yet (nix-darwin) | |

## Running the CLI

From the repo root (anywhere in the checkout works: with no `--flake`, Clan uses the git root):

```sh
cd ~/vg-dotfiles
nix run .#clan-cli -- machines list
alias clan='nix run ~/vg-dotfiles#clan-cli --'   # what `clan` below means
```

`--flake ~/vg-dotfiles` (or `--flake .` at the root) says it explicitly; never `--flake ./nix` or
`?dir=nix`, which the CLI reads as the root anyway. Clan reaches each machine as `root@<host>`, its
tailnet name: the tailnet's SSH policy must let you in as root there (Tailscale SSH).

Nix only sees files git tracks: `git add` a new file (a service, a var) before running the CLI.

The first time on a machine you run Clan from, make your admin key for the vars, as Clan's getting
started guide says (`clan vars keygen` in recent releases); it lives in `~/.config/sops/age/` and
never goes in the repo.

## Updating vgwsl2

```sh
cd ~/vg-dotfiles
clan machines update vgwsl2
```

It generates any vars vgwsl2 is missing, builds the system and switches it over SSH. WSL has no
`clan machines install`: the distro is set up with `dot bootstrap vgwsl2` as before, then updated by
Clan. `sudo nixos-rebuild switch --flake ~/vg-dotfiles/nix#vgwsl2` still works and builds the same
system.

## Adding a machine

1. It's in `configurations` (`nix/flake.nix`) and has its folders, as any host (README: Adding a
   machine).
2. Add it to `machines` in `nix/clan/default.nix` (`vgkraken = { };`). Clan takes it from its
   sub-flake (by `nixType`); the inventory entry, `root@<host>`, comes with it.
3. Put it in the instances it should run (`nix/clan/default.nix`, `inventory.instances`).
4. `bash nix/scripts/check.sh`, then `clan vars generate <host>` (answer its prompts) and commit
   `vars/` and `sops/`.
5. Bare metal: `clan machines install <host> --target-host root@<ip>` for a new install, or
   `clan machines update <host>` for one already running this config.

A nix-darwin host needs a `mkClanMachine` in the nix-darwin sub-flake first (Clan builds darwin
machines too).

## Vars you must provide

| Machine | Generator | Prompt | When |
| --- | --- | --- | --- |
| `vgnixmini` | `tailscale` | `authKey`: a Tailscale auth key (admin console, Settings > Keys; one-off and pre-approved is enough, it's used only for the first login) | before its first install or update |
| `vgkraken` and every client | `builders-builders` | none: an SSH key pair Clan makes | when vgkraken joins |
| `vgkraken` (buildbot master) | `buildbot-github` | `appId`, `appSecretKey`, `webhookSecret`, `oauthId`, `oauthSecret` (CI with buildbot-nix, below) | when vgkraken joins, before it's first evaluated |
| `vgkraken` (master and worker) | `buildbot-worker-buildbot`, `buildbot-workers-buildbot` | none: the workers' password and `workers.json`, made by Clan | when vgkraken joins |

The `builders-builders` key is one for the whole instance, and `nix-ssh` is a trusted user on the
builder: any client holding it can put unsigned paths into vgkraken's store, which then serve the
other clients. A known trade-off, kept because every client is your own machine
(`nix/clan/services/builders/README.md`, Notes). Clients give up on an unreachable builder after 5 s
(`connectTimeout`), so an offline vgkraken (booted into its other OS) delays a build by that much,
then it builds elsewhere or locally.

`clan vars generate <host>` asks for what's missing; `clan vars generate --generator tailscale
--regenerate <host>` replaces a key. Each machine also gets its own age key on its first
`clan vars generate`, which `clan machines update` uploads.

## A machine's hardware config

A NixOS host imports `nix/nixos/<host>/hardware-configuration.nix`, which only the machine itself
can make, so a host without one doesn't evaluate: vgnixmini is in the clan but has none yet, so
`clan machines list` shows it and everything else about it fails, `check-hosts.sh` included. On the
machine (booted from the NixOS installer, or installed), `dot bootstrap vgnixmini` writes it into
the repo, or by hand:

```sh
nixos-generate-config --show-hardware-config > nix/nixos/vgnixmini/hardware-configuration.nix
git add nix/nixos/vgnixmini/hardware-configuration.nix
```

Clan's own hardware command (`clan machines update-hardware-config`) writes into Clan's
`machines/<host>/` folder, which this repo doesn't use: the host's folder is where its config lives.

## CI with buildbot-nix

The `buildbot-nix` service (`nix/clan/services/buildbot-nix`, its README the manual) runs
[buildbot-nix](https://github.com/nix-community/buildbot-nix): the master watches the GitHub repos
its GitHub App is installed on, evaluates every flake check of each push and pull request, has the
workers build them, and reports each one back to GitHub. The `buildbot` instance puts the master and
a worker on vgkraken; it turns on when vgkraken joins the clan (`nix/clan/default.nix`), and needs
two facts the repo doesn't hold yet, each a `throw` that names itself until it's set there:
`tailnetDomain` (the tailnet's MagicDNS suffix, `<name>.ts.net`, on the admin console's DNS page)
and the worker's `cores` (`nproc` on vgkraken).

### Reaching the master

Upstream's nginx serves the web UI as plain HTTP on vgkraken's port 80. The tailscale instance's
`serve` role puts it on the tailnet over HTTPS (`roles.serve.machines.vgkraken`, route port 80), at
`https://vgkraken.<tailnetDomain>`: the master's `domain`, and the base of every URL below but the
webhook's, the one path that's public (below). Tailscale serve needs HTTPS certificates on in the
tailnet (admin console, DNS). The login is GitHub OAuth
through the app; `admins` (`vaibhav-gopal`) may reload projects and cancel or restart builds.

### The GitHub App (yours to set up)

Before vgkraken's vars are generated, on GitHub (Settings > Developer settings > GitHub Apps > New
GitHub App, under your account or an organisation that owns the repos):

1. **Name and homepage**: any name; homepage `https://vgkraken.<tailnetDomain>`.
2. **Callback URL** (the OAuth login): `https://vgkraken.<tailnetDomain>/auth/login`.
3. **Webhook**: **off** (untick Active). buildbot-nix doesn't use the App's webhook: it creates its
   own hook on each repo it builds, at `webhookBaseUrl` + `change_hook/github` (the Funnel URL,
   below), signed with the `webhookSecret` you give it. With the App's webhook on too, every
   event would arrive twice.
4. **Repository permissions**: Contents read-only, Commit statuses read and write, Metadata
   read-only, Webhooks read and write (to create those hooks: without it, creating them fails
   with a 403). **Organisation permissions**: Members read-only, if the app is on an
   organisation. No events to subscribe to (the App has no webhook).
5. Make the webhook secret now, for the prompt: `openssl rand -hex 32`. It's the `webhookSecret`
   var, set on every hook buildbot-nix creates; it's never entered on GitHub.
6. Create it, then on its General page: note the **App ID** (`appId`) and **Client ID**
   (`oauthId`), **Generate a new client secret** (`oauthSecret`), and **Generate a private key**,
   which downloads a `.pem` (`appSecretKey`).
7. **Install App** on the repos to build (only those), list each in `ciRepos` in
   `nix/clan/default.nix` (the master's `repoAllowlist`), and give each the topic
   `build-with-buildbot` (the repo's About > Topics). Read "Who can run code on vgkraken" below
   before listing a public repo.

These steps and permissions are upstream's (`docs/GITHUB.md` in buildbot-nix at the pinned
revision, 12bdcf4; `nix flake metadata ./nix` shows it): compare them again after a bump.

Then `clan vars generate vgkraken` asks for the five (`buildbot-github`): `appId` and `oauthId` are
public (written to `vars/` plain, read when vgkraken evaluates, so generate them before
`check.sh` evaluates vgkraken), the key and both secrets are encrypted. The workers' password and
`workers.json` are made with them, no prompt.

### The webhook: one public path, through Funnel

GitHub starts builds by calling the webhook, from the internet, so that one path is public and
nothing else on the master is (your decision of 2026-11-23). The tailscale instance's serve role on
vgkraken has, besides the tailnet route, a `funnel` route (`nix/clan/buildbot-reach.nix`):

| What | Where | Who reaches it |
| --- | --- | --- |
| the web UI, OAuth login, everything | `https://vgkraken.<tailnetDomain>/` (port 443, `tailscale serve`) | the tailnet only |
| GitHub's webhook | `https://vgkraken.<tailnetDomain>:8443/change_hook/github` (`tailscale funnel`) | the internet |

Funnel opens a whole HTTPS port, not a path: everything served on a funneled port is public. So the
hook has a port of its own, 8443 (Funnel offers 443, 8443 and 10000), where only
`/change_hook/github` is mounted, proxied to nginx at the same path; port 443, the web UI, is never
funneled. The tailscale service refuses a funnel route on a port a serve route uses, or on `/`, and
`nix/scripts/tests/funnel.test.sh` (in `check.sh`) checks the boot script vgkraken would get funnels
exactly that path on that port. The master's `webhookBaseUrl` is
`https://vgkraken.<tailnetDomain>:8443/`, so buildbot builds the same hook URL. Every call through is
checked against the webhook secret.

**The webhook URL** is `https://vgkraken.<tailnetDomain>:8443/change_hook/github`. You don't enter it
anywhere: buildbot-nix sets it on each repo's own hook from `webhookBaseUrl` (the App's webhook stays
off, step 3 above). A repo's Settings > Webhooks shows the hook it made, and its Recent Deliveries.

**Funnel must be allowed in the tailnet policy.** Without it, `tailscale funnel` doesn't fail: it
prints a link to enable Funnel and waits. The `tailscale-serve` unit bounds it: after 20 s the call
is killed and the unit fails, so the deploy (`clan machines update`, `nixos-rebuild switch`) ends
reporting a failed unit instead of hanging; the tailnet routes, applied before the funnel, stay
served, and the hook isn't public. The unit also fails if the node isn't up within 60 s. Once the
policy allows it, `systemctl restart tailscale-serve` on vgkraken. In the admin console, Access
controls, the policy file needs a
`funnel` node attribute that covers vgkraken, e.g. for the machines you own:

```json
"nodeAttrs": [
  { "target": ["autogroup:member"], "attr": ["funnel"] }
]
```

Narrower: give vgkraken a tag (`"tagOwners": { "tag:ci": ["autogroup:admin"] }`, then the tag on
the machine in the console's Machines page) and target `["tag:ci"]` instead. Funnel also needs
MagicDNS and HTTPS certificates on (DNS page), which `tailscale serve` already does.

**Checking it from outside the tailnet**, on a device not on it (a phone on mobile data with
Tailscale off, or any machine outside the tailnet), once vgkraken runs it:

```sh
host=vgkraken.<tailnetDomain>
# the hook answers (buildbot's change hook: an HTTP status, 4xx without a signed GitHub payload)
curl -sS -o /dev/null -w '%{http_code}\n' -X POST "https://$host:8443/change_hook/github"
# nothing else on the public port: 404 from Funnel, never buildbot's UI
curl -sS -o /dev/null -w '%{http_code}\n' "https://$host:8443/"
# the web UI's port isn't public: no connection (curl fails, timing out at 10s)
curl -sS -m 10 -o /dev/null -w '%{http_code}\n' "https://$host/"
```

On vgkraken, `tailscale funnel status` lists the one funneled path (on 8443) and the tailnet-only
route on 443. GitHub's side: each repo's Settings > Webhooks, the hook buildbot-nix made, Recent
Deliveries, shows each call and its response, and can redeliver one.

### Who can run code on vgkraken

Every pull request to a repo CI builds is evaluated and built on vgkraken, including one from a
fork, opened by anyone, when the repo is public. Its flake's code runs there: evaluation as the
buildbot user, builds as the Nix build users. So:

- **Only listed repos are built.** The master's `repoAllowlist` is `ciRepos` in
  `nix/clan/default.nix`, each repo named (`owner/name`); the topic alone (any repo the App is on
  that carries it) is no longer enough. `ciRepos` is a `throw` until you list them.
- **Builds reach the internet only.** A fixed-output derivation (the only kind of build with
  network) runs as a Nix build user; on a machine with a buildbot worker those users get
  `core.egress` (`nix/clan/build-egress.nix`, the rule guest isolation uses), which rejects the
  tailnet and the LAN. Remote builds other machines send there are covered too.
- **What isn't covered:** evaluation fetches (a flake input pointing at a LAN address) run as the
  buildbot user, not a build user, and aren't restricted: restricting them would cut the master
  off from remote workers on the tailnet.
- **Pull requests from people without write access** can't be held back here: buildbot-nix at the
  pin has no option for it that this repo knows of (the check is in the commands at the end of
  this section).

So list **private repos**, or public ones whose fork PRs you accept running on vgkraken with
internet-only builds. A public repo you don't want that for must not be in `ciRepos`.

Whether upstream offers a way to build PRs only from trusted authors, at the pin:

```sh
nix eval --impure --json --expr '
  let f = builtins.getFlake "git+file://'"$PWD"'?dir=nix";
      sys = f.inputs.nixpkgs.lib.nixosSystem { system = "x86_64-linux";
        modules = [ f.inputs.buildbot-nix.nixosModules.buildbot-master ]; };
      o = sys.options.services.buildbot-nix.master;
      sub = x: if (x._type or null) == "option" then x.type.getSubOptions [ ] else x;
  in { master = builtins.attrNames (sub o); github = builtins.attrNames (sub o.github); }'
```

### What pushes and PRs show

For each push to a branch and each pull request of a repo it builds, the master evaluates the
flake's `checks` for `buildSystems` (x86_64-linux) and builds each on the workers. As upstream
reports them, each check appears on the commit as a commit status (the PR's checks list, the commit's status icon), with a
link to its build log on `https://vgkraken.<tailnetDomain>`, plus one for the evaluation itself; a
failed evaluation or build is a failed status. A repo with no flake `checks` has nothing to build.

### Checking the master's options

The service sets upstream's options by name (`services.buildbot-nix.master.*`, `.worker.*`), and
nothing evaluates them until vgkraken joins, so `nix/scripts/tests/buildbot-options.test.sh` (in
`check.sh`) evaluates upstream's modules at the pin and checks each name is declared; run it after
bumping `buildbot-nix` too. Its output lists what's missing:

```sh
bash nix/scripts/tests/buildbot-options.test.sh
```

What each option takes (types, defaults), at the pin:

```sh
nix eval --impure --json --expr '
  let f = builtins.getFlake "git+file://'"$PWD"'?dir=nix";
      sys = f.inputs.nixpkgs.lib.nixosSystem { system = "x86_64-linux";
        modules = with f.inputs.buildbot-nix.nixosModules; [ buildbot-master buildbot-worker ]; };
  in builtins.mapAttrs (_: o: o.type.description or "options")
       sys.options.services.buildbot-nix.master'
```

Once vgkraken is in the clan and its vars are generated, its whole master evaluates with it:
`nix eval ./nix#nixosConfigurations.vgkraken.config.services.buildbot-nix.master --json`.

## What's left

- **vgkraken**: add it to the clan once it's back on the tailnet; that turns the `builders` and
  `buildbot` instances on (vgkraken builds, every other clan machine sends it builds, and it runs
  CI). Set its `maxJobs`, `speedFactor` and `publicHostKey` then
  (`nix/clan/services/builders/README.md`), `tailnetDomain`, the worker's `cores` and `ciRepos`,
  and set up the GitHub App first (CI with buildbot-nix).
- **Funnel in the tailnet policy**: the `funnel` node attribute for vgkraken (above), before it
  joins, or its `tailscale-serve` unit fails after 20 s and the hook stays private.
- **vgnixmini**: its hardware config (above), then `clan machines install`.
- **vgsquid-azul, -onyx, -jade**: move in; each also moves from `modules.tailscale` to the `tailscale`
  service once it's given an auth key (both set `services.tailscale`, so never both).
- **vgwsl2's tailnet**: the same move, when it's given a key.
- **vgmacbook**: a darwin `mkClanMachine`, then into the clan.
