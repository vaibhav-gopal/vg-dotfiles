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
| `nix/clan/services/<name>` | this repo's Clan services, laid out as clan-community's (`default.nix`, `README.md`): `builders` and `tailscale` |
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

A clan machine is built from the same modules as before: its sub-flake's `mkClanMachine` gives Clan
the module list its `nixosSystem` uses, plus `./<host>`. Clan gives every machine one set of
`specialArgs`, so the host's own args (its row in `configurations`, its sub-flake's inputs,
`pkgs-unstable`) come in as module args, and home-manager gets them from `hostArgs`. The machine's
NixOS comes from the master flake's `nixpkgs` input (nixos-26.05); clan-core keeps its own nixpkgs
for the CLI, as Clan's guide asks.

Every other host stays on its sub-flake's `nixosSystem` or `darwinSystem` until it moves.

| Host | In the clan | Clan services |
| --- | --- | --- |
| `vgwsl2` | yes (update only) | none yet: its tailnet is `modules.tailscale` |
| `vgnixmini` | yes (offline) | `tailscale`: joins with an auth key |
| `vgkraken` | not yet | will be the `builders` builder |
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

`clan vars generate <host>` asks for what's missing; `clan vars generate --generator tailscale
--regenerate <host>` replaces a key. Each machine also gets its own age key on its first
`clan vars generate`, which `clan machines update` uploads.

## What's left

- **vgkraken**: add it to the clan once it's back on the tailnet; that turns the `builders` instance on
  (vgkraken builds, every other clan machine sends it builds). Set its `maxJobs`, `speedFactor` and
  `publicHostKey` then (`nix/clan/services/builders/README.md`).
- **vgsquid-azul, -onyx, -jade**: move in; each also moves from `modules.tailscale` to the `tailscale`
  service once it's given an auth key (both set `services.tailscale`, so never both).
- **vgwsl2's tailnet**: the same move, when it's given a key.
- **vgmacbook**: a darwin `mkClanMachine`, then into the clan.
- **buildbot-nix**: CI on the builders, set up through Clan, next round.
