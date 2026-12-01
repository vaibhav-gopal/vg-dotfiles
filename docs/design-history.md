# vg-dotfiles: design history

Exported from tend's design (`.tend/`) on 2026-12-01, when tend was taken out of this repo. The `.tend/` folder itself stays in git history before that commit. This document holds the design tree with each node's intent and claims, the journal (decisions, missteps, obstacles, pivots, notes), the todos and milestones, and the log of design batches.

## Design tree

### Project-wide claims

- **The plan lives in tend only: TODO.md retired; QMK and osConfig checking dropped**
  - Why: The user asked (2026-11-01) to clean up the TODOs, drop the osConfig dependency-checking and QMK items, and finish the language templates. TODO.md was a second copy of the plan that had drifted (Hyprland still listed as not started while its node is building); every open item in it is already a todo or a node in tend's plan (language templates, editor setup, the first Hyprland session, lanzaboote, ZFS), so the file is deleted and tend's plan is its one owner. Its DONE list is history, kept by git. The code has no TODO comments.

### vg-dotfiles (area, building)

Declarative config for every machine Vaibhav owns: NixOS (vgkraken desktop, vgsquid-azul/onyx headless servers, vgnixmini), NixOS-WSL (vgwsl2) and nix-darwin (vgmacbook), with a shared home-manager layer and live-edited *.d config files

- **Every module declares its options with usrlib's mk*Option helpers and does nothing unless enabled; a host's own folder (nix/<platform>/<host> for the system, home/<platform>/<host> for home) only flips and overrides them.**
- **Application config files live as raw files in a module's *.d folder, linked into place with mkOutOfStoreSymlink so an edit applies without a rebuild; nix generates a config file only when it must interpolate store paths.**
- **Keyboard layers (DESIGN.md): the compositor and system own meta/SUPER+*; apps, terminals and multiplexers keep ctrl, alt and the F-keys.**
- **Renamed dotfiles to vg-dotfiles; the checkout lives at ~/vg-dotfiles**
  - Why: Matches the sibling repo vg-dotfiles-windows and the C:\vg-workspace layout. The GitHub repo, the local folder and this design are renamed together. The checkout path on every Linux/macOS machine is one option, extPaths.dotfilesDir (default ~/vg-dotfiles), that every other extPaths entry and the dot/cdot/zdot/ndot aliases derive from; each machine moves its clone (mv ~/dotfiles ~/vg-dotfiles) before its next rebuild, or its out-of-store config links dangle.
- **Commits carry no co-author or session trailers**
  - Why: The user asked for commits without a Co-Authored-By line (2026-10-09). Commits keep the repo's own style (`scope: summary`, optional bullets) and a `Tend-Node:` trailer where a node applies; no Co-Authored-By and no Claude-Session trailer.
- **Checks declared per OS: check.sh is the commit test, run with bash on Linux and through WSL on Windows**
  - Why: With the dispatcher, tend's pre-commit runs this repo's tests on whatever machine commits. The tests were declared half with `wsl -d NixOS --` (check-hosts, templates), which can't run on Linux (no wsl: they'd fail every commit on vgwsl2 or a NixOS host), and half with plain `bash` (exports, bootstrap-tests), which fail on vghydra: its bash isn't WSL's and has no coreutils (impl_score run, 2026-11-16: `dirname: command not found`, `grep: command not found`). So each says where it runs (needs os:windows or os:linux), and check.sh, which runs every step, is `check` on Linux and `check-wsl` on Windows. Steps declared on their own nodes run once more beside it on the OS they're for (check-hosts and templates on Windows, exports and bootstrap-tests on Linux).

#### Shared (component, done)

What every platform's system config shares: usrlib (the mk*Option helpers every module declares its options with), the nix settings (flakes, caches, weekly gc) and home-manager wired in as a system module.

Code: `{"kind":"path","value":"nix/modules/*"}`, `{"kind":"path","value":"nix/modules/estate.nix"}`

- **Shared doesn't use Composition: Composition builds on it**

#### home modules (component, retired)

Code: `{"kind":"path","value":"home/modules/*"}`

#### Home (area, done)

The home-manager layer every machine shares: the user's shell, terminal, editors, git, languages and CLI tools, each a feature module with options a platform or host can override, and the per-platform home trees it pulls in by nixType and hostname.

Code: `{"kind":"path","value":"home/*"}`, `{"kind":"path","value":"home/modules/*"}`

- **A home module under home/modules works on every platform; anything platform-only lives in home/<platform>/modules.**
- **Home doesn't use Shared or Composition: they build on it**
- **26.05's changed defaults are set explicitly, the same on every host**
  - Why: Hosts installed before 26.05 kept legacy defaults (and warned), hosts installed on it got the new ones. neovim's ruby and python3 providers are off everywhere (no plugin uses them); zsh's dotDir stays the home directory everywhere, so ~/.zsh_history doesn't move on the older hosts. ssh moved from matchBlocks to settings with raw ssh_config keys; the generated ~/.ssh/config is byte-identical (checked).

##### bun (component, done)

The bun JavaScript runtime and package manager, with its bunfig settings.

Code: `{"kind":"path","value":"home/modules/bun/*"}`

##### claude-code (component, done)

Claude Code from claude-code-nix, with isolated account profiles: a claude-<name> command per profile, one bound to bare claude, and a shared CLAUDE.md.

Code: `{"kind":"path","value":"home/modules/claude-code/**"}`

- **Every machine has the personal and work profiles, named as on Windows**
  - Why: vg-dotfiles-windows' graft 01a165bb: the same names and dirs everywhere, so a session started on one machine is found on another with the same profile. Profiles default to [ personal work ] (a host lists one or none); `claude` is personal, `claude-work` pins work; CLAUDE_CONFIG_DIR = ~/.claude-<name> (was ~/.local/share/claude-profiles/<name>; activation moves an old dir when the new one doesn't exist, never overwriting); every wrapper clears CLAUDE_CODE_OAUTH_TOKEN. Bare `claude` keeps following a direnv-set CLAUDE_CONFIG_DIR, which Windows has no counterpart for. Applied on vgwsl2: dirs moved, wrappers tested with a stand-in binary (personal, work forced, token cleared, direnv dir honored).

##### editor (component, building)

The editors: vim, neovim (the default $EDITOR, with its live-edited lua config), Zed in vim mode, and the vimrc VS Code's vim extension reads.

Code: `{"kind":"path","value":"home/modules/editor/**"}`

##### freerdp (component, done)

The FreeRDP client with saved hosts, each an rdp-<name> command (and on macOS a dockable app reading its password from the Keychain).

Code: `{"kind":"path","value":"home/modules/freerdp/**"}`

##### git (component, done)

git with the user's identity, delta as its pager, tend's hook dispatcher for every repo (git's global core.hooksPath), and the GitHub CLI.

Code: `{"kind":"path","value":"home/modules/git/**"}`, `{"kind":"path","value":"nix/scripts/tests/profiles.test.sh"}`

- **Every Nix machine's git runs tend's hook dispatcher: global core.hooksPath is ~/.config/git/hooks (common.git.tendHooks, on by default, `dir` to move it), and the user writes the dispatcher there once per machine with `tend code hook --dispatcher ~/.config/git/hooks`; until then each switch warns that no hook runs**
  - Why: vg-paradigms asked for it (graft 01a19407-84f6): with CI off, hooks on every clone are the only automatic check. tend's answer (graft 01a19407-a869, tend / Core / Checks): `tend code hook --dispatcher <dir>` writes the hooks into a folder, each running the repo's own .git/hooks/<event> and then tend's where there's a .tend/, and the machine's dotfiles point git at it. tend has no Nix package and where it's installed on each Nix host isn't known here (home-manager's activation starts with an empty PATH), so nix doesn't write the hooks or copy them: it sets the path, and the activation step only says when the folder is still empty, since with core.hooksPath set git reads no repo's own .git/hooks. Installing hooks is the user's (the conduct), as tend's ADOPTING says: once per machine. Checked by profiles.test.sh on vgsquid-jade (both profiles get it in their generated git config; with the switch off for one user, that user's config has no hooksPath and no warning).

##### java (component, done)

A JDK (Temurin) for Java work.

Code: `{"kind":"path","value":"home/modules/java/**"}`

##### rustup (component, done)

rustup as the Rust toolchain manager, with CARGO_HOME and RUSTUP_HOME in the home directory.

Code: `{"kind":"path","value":"home/modules/rustup/**"}`

##### shell (component, done)

zsh and bash with completion, autosuggestions and syntax highlighting, the shell hotkeys, direnv with nix-direnv, and the fragments other modules add to the rc files.

Code: `{"kind":"path","value":"home/modules/shell/**"}`

##### ssh (component, done)

The ssh client config, with keep-alives.

Code: `{"kind":"path","value":"home/modules/ssh/**"}`

##### term (component, done)

The terminal: kitty (with its own colour scheme), zellij as the multiplexer that starts with every shell, yazi as the file manager, starship as the prompt, each with its live-edited config.

Code: `{"kind":"path","value":"home/modules/term/**"}`

- **kitty keeps its own colour scheme, not the desktop's Kanagawa**
  - Why: When the Hyprland desktop was themed Kanagawa Dragon, the user chose to leave kitty on its own scheme ("bright lights" in kitty.d/kitty.conf). kitty.conf is shared with vgmacbook, and DESIGN.md themes terminal apps at the terminal emulator; don't retheme it as part of desktop theming.

##### folders (feature, done)

The user-data folders every machine shares with vg-dotfiles-windows, in the home directory (~/vg-workspace with projects, school and work; ~/vg-studio; ~/vg-documents; ~/vg-library; ~/vg-tools), and the machine repos (vg-paradigms, vg-deployments, vg-wallpapers) cloned beside the vg-dotfiles checkout.

Code: `{"kind":"path","value":"home/modules/folders/default.nix"}`

- **The ~/vg-* tree mirrors vg-dotfiles-windows' C:\vg-* folders, in the home directory on every Nix archetype**
  - Why: The user wants one layout across Windows, NixOS, NixOS-WSL and macOS, kept in the home folder here rather than at the root. The list matches home.psd1's `folders` (vg-dotfiles-windows), relative to the home directory, created by a home-manager activation step (mkdir -p: idempotent, and the same on macOS, where tmpfiles doesn't exist). Applied on vgwsl2: all 13 folders created.
- **The machine repos are cloned beside the checkout, clone-only, and a clone that can't happen warns**
  - Why: vg-dotfiles-windows' graft 01a165b4 asks every host to clone vg-paradigms, vg-deployments and vg-wallpapers beside the dotfiles checkout, as Windows does; project repos are deliberately not cloned. All three are private: HTTPS through gh's git credential helper (GIT_TERMINAL_PROMPT=0), then SSH with the host's key (BatchMode, accept-new for GitHub's host key), so activation never prompts. An existing clone is never pulled or reset. Checked on vgwsl2 with neither gh login nor key: each repo warns and the rebuild completes. A successful clone isn't tested yet. The slideshow over vg-wallpapers (the rest of that graft) isn't done.

##### wallpapers (feature, done)

The desktop wallpaper as a shuffled slideshow over the vg-wallpapers clone, a new image every 30 minutes, filling the screen, on every Nix desktop (Hyprland, Plasma, GNOME, macOS), with the same settings as Windows.

Code: `{"kind":"path","value":"home/modules/wallpapers/default.nix"}`, `{"kind":"path","value":"home/nix-darwin/modules/wallpaper/default.nix"}`, `{"kind":"path","value":"home/nixos/modules/wallpaper/default.nix"}`, `{"kind":"path","value":"nix/scripts/tests/wallpaper.test.sh"}`

- **Each desktop runs the slideshow its own way, from one set of settings**
  - Why: common.wallpapers (folder, minutes) is the one owner. hyprpaper 0.8 cycles a folder itself (timeout, order = random-shuffle, fit_mode = cover), so Hyprland gets a generated wallpaper block and no script; Plasma's own slideshow is pointed at the folder at login through busctl evaluateScript (SlideshowMode 0 random, FillMode 2 crop), busctl rather than Qt's qdbus to keep Qt out of the closure; GNOME (gsettings, zoom) and macOS (System Events, a launchd agent) have no slideshow, so `vg-wallpaper` picks a random image other than the one showing. Off on headless hosts and NixOS-WSL. Verified: evaluation of every host, the generated hyprpaper block, autostart entries and launchd agent, and wallpaper.test.sh (pick logic in throwaway folders, 8 checks, in CI). Not yet run on a desktop: the Plasma script values and the GNOME/macOS setters are untested on hardware.

##### opencode (component, building)

opencode, the coding agent, on local models only: its config a raw opencode.d/opencode.json linked live into ~/.config/opencode; on where a machine turns common.opencode on (vgwsl2).

Code: `{"kind":"path","value":"home/modules/opencode/**"}`

#### home (component, retired)

Code: `{"kind":"path","value":"home/*"}`

#### Composition (component, done)

The master flake: the table of every machine (hostname, system, nixType, user, state version) and the entry points that turn it into nixosConfigurations, darwinConfigurations and homeConfigurations through each platform's sub-flake, plus `dot` and the scripts that build, switch, check and inspect them.

Code: `{"kind":"path","value":".envrc"}`, `{"kind":"path","value":".template-env"}`, `{"kind":"path","value":"docs/clan.md"}`, `{"kind":"path","value":"flake.lock"}`, `{"kind":"path","value":"flake.nix"}`, `{"kind":"path","value":"nix/flake.lock"}`, `{"kind":"path","value":"nix/flake.nix"}`, `{"kind":"path","value":"nix/scripts/**"}`, `{"kind":"path","value":"nix/scripts/tests/exports.test.sh"}`

- **Host checks are an eval-only script, not `nix flake check` (yet)**
  - Why: `nix flake check` evaluates every nixosConfigurations entry, so it cannot pass until vgnixmini, vgsquid-azul and vgsquid-onyx have hardware-configuration.nix (generated on each machine). nix/scripts/check-hosts.sh evaluates each system and home configuration's drvPath, reports those hosts as PENDING, and fails only on real errors, so it is usable as a regression check today. Moving to flake `checks` + CI (baseline rule nix.flake-check) waits on the three hardware configs.
- **Host checks are an eval-only script, not `nix flake check` (yet)**
  - Why: `nix flake check` evaluates every nixosConfigurations entry, so it cannot pass until vgnixmini, vgsquid-azul and vgsquid-onyx have hardware-configuration.nix (generated on each machine). nix/scripts/check-hosts.sh evaluates each system and home configuration's drvPath, reports those hosts as PENDING, and fails only on real errors, so it is usable as a regression check today. Moving to flake `checks` + CI (baseline rule nix.flake-check) waits on the three hardware configs.
- **NixOS hosts move to nixos-26.05; the macbook stays on 25.11-darwin**
  - Why: Every NixOS and NixOS-WSL host (vgkraken, vgnixmini, vgsquid-azul, vgsquid-onyx, vgwsl2) follows nixos-26.05 with home-manager and NixOS-WSL release-26.05, as the nix.nixpkgs-release rule asks. The macbook is left on nixpkgs-25.11-darwin, at the user's request. stateVersion (the `version` in configurations) is not an upgrade knob: it stays at each host's install release (25.11), except vgkraken, a fresh minimal install made just before its first build, which starts at 26.05 and so takes 26.05's home-manager defaults (neovim without ruby/python3 providers, zsh dotDir under XDG; nothing here uses either). Checked with nix/scripts/check-hosts.sh: every host evaluates; vgnixmini and the two vgsquid servers stay PENDING (no hardware-configuration.nix in git), so their system closures were not evaluated.
- **Every host moves to 26.05, the macbook included**
  - Why: Every host follows the 26.05 release: NixOS and NixOS-WSL hosts on nixos-26.05 (home-manager and NixOS-WSL release-26.05), the macbook on nixpkgs-26.05-darwin with nix-darwin-26.05 and home-manager release-26.05 (the user extended the upgrade to it, so the home modules need no 25.11 compatibility). stateVersion (the `version` in configurations) is not an upgrade knob: it stays at each host's install release (25.11), except vgkraken, a fresh minimal install made just before its first build, which starts at 26.05. .template-env's NIXCONFIG_VERSION (the release just and nix-darwin's first-time init use) is 26.05. Verified: check-hosts.sh evaluates every host (vgnixmini and the vgsquid servers PENDING on their hardware configs); every Linux host's home-files builds; vgwsl2 switched for real (exit 4 only from dbus -> dbus-broker, which needs a restart of the distro).
- **CI evaluates every host, builds the shared home layer, and checks the scripts; still not `nix flake check`**
  - Why: `nix flake check` evaluates every nixosConfigurations entry, so it can't pass until vgnixmini and the vgsquid hosts have hardware-configuration.nix; check-hosts.sh reports those as PENDING. The GitHub workflow (.github/workflows/check.yml) runs check-hosts.sh, builds vgwsl2's home-files (1.1 GiB closure; vgkraken's is 10.7 GiB, too big for a runner) because an eval-only check once let a build failure ship, and runs shellcheck plus the bootstrap tests. Not yet run on GitHub.
- **The root dev shell follows nixos-26.05 and carries shellcheck**
  - Why: The root flake (nix develop for working on the repo) was still on nixos-25.11 after every host moved; it now follows 26.05 like the rest, and has shellcheck next to just because the bootstrap scripts are checked with it in CI.
- **The flake exposes `estate`: per host, the system services it runs and where it's hosted, read without building**
  - Why: Tend's estate (Machine sources) reads machines and their services from the repos that declare them; the user chose a small output over Tend walking each host's option tree. Each module that turns on a system service lists it in estate.services where it turns it on (openssh with tailnet_only and guests, tailscale, lact, tenstorrent, sddm with its sessions, networkmanager / wpa_supplicant, bluetooth, cups, yabai), so what counts as a service stays with the modules; vgwsl2 sets estate.hostedOn = vghydra. `nix eval --json nix#estate` answers all 7 hosts in ~10 s (checked).
- **`configurations` and `estate` are a versioned export: nix#exports.version (1), checked by a test**
  - Why: Tend and vg-paradigms' layers above read them (vg-paradigms' repo model, rule 4: consumers read strictly, producers change through a check). The version sits in its own output, not inside the two, because both are keyed by host name and a `version` key would read as a machine. Renaming or removing a field, or changing its meaning, bumps it; adding one doesn't. exports.test.sh (CI) checks the v1 shape; controls that rename a configurations field or add an estate service field fail it (checked).
- **No CI: nix/scripts/check.sh (`just check`) runs every check before each commit; still not `nix flake check`**
  - Why: The user turned CI off for projects with one contributor (2026-10-31; vg-paradigms rule ci.contributors-only) and disabled GitHub Actions on vg-dotfiles, so .github/workflows/check.yml is gone (vg-paradigms' graft 01a19343). Its steps moved unchanged into nix/scripts/check.sh: check-hosts.sh evaluates every host (hosts without hardware-configuration.nix PENDING), exports.test.sh, a build of vgwsl2's home-files (an eval-only check once let a build failure ship), shellcheck through the root dev shell, and the bootstrap and wallpaper tests. It runs on any Linux machine with Nix (vghydra: wsl -d NixOS -- bash nix/scripts/check.sh) and runs every step, exiting 1 if any failed. Verified 2026-10-31 on vgwsl2: all six steps pass; a control with a failing step exits 1 and names it. `nix flake check` still waits on the bare-metal hosts' hardware configs; once tend's git hook dispatcher exists, the pre-commit hook runs these.
- **CI off: the workflow's checks run locally before every commit**
  - Why: vg-paradigms asked (graft 01a19343, superseded the same day): GitHub Actions is disabled on vg-dotfiles and only the user commits here, so .github/workflows/check.yml is deleted rather than reduced to workflow_dispatch. Nothing it checked is dropped: nix/scripts/check.sh runs the same steps and `just check` calls it. README's Day to day says so.
- **The flake exposes `estate`: per host, the system services it runs, its capabilities and where it's hosted, read without building**
  - Why: Tend's estate and thalam (L2 Machine) read machines only from this export (repo-model; thalam's graft 01a19b0c). Capabilities are set like services: by the module that provides one where it turns it on (estate.nix adds `nix` to every host, Tenstorrent `tenstorrent`, an AMD or NVIDIA GPU driver `vulkan`, ROCm OpenCL `opencl`), using only ids in vg-paradigms' estate/capabilities.toml; no `rocm` or `cuda` since neither toolkit is installed, and no `kvm` until the vocabulary has it (graft 01a1c1db-427e to vg-paradigms). Exported sorted and distinct; an added field keeps exports.version at 1.
- **No CI: nix/scripts/check.sh runs every check before each commit (the hosts, the home layer, the profiles and exports tests, shellcheck and the script tests, the flake templates, and the guest isolation VM test where the machine has KVM, said to be skipped where it hasn't); still not `nix flake check`**
  - Why: The repo is closed to contributions, so its checks are the record (ci.closed). The merge of 2026-11-09 brought the steps the workflow had gained on vgmacbook (profiles, dot tests, the isolation VM test) into check.sh, and took out `just`, which dot replaced.
- **Machines come under Clan (clan.lol), incrementally; builds, tests and CI move to Nix remote builders and buildbot-nix set up through Clan**
  - Why: The user decided on 2026-11-23 to use Clan (clan-core) for the machines rather than build their own deploy and secrets tooling, and to write the first Clan services here so they can later be offered to clan-community. Machines move one at a time; until a host moves it stays on its sub-flake's nixosSystem/darwinSystem.
- **The root flake.lock's machines pins are generated from nix/flake.lock (lock-root.sh), never resolved by Nix at the root**
  - Why: Nix resolves the inputs of the root's `machines` (path:./nix) input again when it locks or updates it, so the root lock's copy drifted from nix/flake.lock and locks.test.sh failed (seen by the hub in NixOS-WSL on dbcf564). Options weighed: follows can't reach machines' transitive pins; dropping the input for a lock-reading import (flake-compat style, or getFlake) needs an unlocked path in pure eval or a vendored lock reader, and can't be tried without Nix here. Chosen: nix/scripts/lock-root.sh writes the subtree from nix/flake.lock (nodes renamed under machines, follows prefixed, relative path parents moved below machines) and keeps the root's own pins; Nix keeps an input's lock while its flakeref is unchanged, so later `nix flake lock` leaves it; only `nix flake update machines` resolves it again, and `dot update` no longer runs that. The root's nixpkgs now follows machines/nixpkgs (one nixpkgs pin). locks.test.sh checks it; lock-root.test.sh checks the script on a drifted lock with locks.test.sh failing first as the control.
- **The root flake re-exports nix/'s outputs for the clan CLI; Clan's vars live at the repo root; two locks kept equal by a test**
  - Why: The root flake takes nix/ as a relative path input (`machines.url = "path:./nix"`, which reads the same checkout and may reach home/ as nix/ does) and re-exports clanInternals, clan, nixosConfigurations, darwinConfigurations, configurations, estate, exports and packages.<system>.clan-cli unchanged; nix/ stays the source of truth and every ./nix#… path keeps working. Rejected: moving the clan to the root (two homes for the machines, and nix/ would lose its clan); importing nix/flake.nix's outputs function from the root (its inputs declared twice). Because the CLI writes vars beside the flake it's given, the clan's `directory` is the repo root (`../..` in nix/clan/default.nix), so vars/ and sops/ are at the root rather than nix/. The root flake.lock carries a copy of nix/flake.lock's pins under `machines`: `dot update` relocks both (`nix flake update nixpkgs flake-utils machines` at the root after nix/), and nix/scripts/tests/locks.test.sh, in check.sh, fails when any pin under `machines` differs, so `clan machines update` and `nixos-rebuild --flake ./nix#<host>` build the same inputs.

##### Bootstrap (feature, done)

Bring a machine up to its configuration with one idempotent command: `dot bootstrap <host>` (from a fresh machine, `nix run github:vaibhav-gopal/vg-dotfiles#dot -- bootstrap <host>`, which clones the repo first) picks the archetype (NixOS, NixOS-WSL, nix-darwin) and runs its ordered steps in nix/scripts/bootstrap/, each checking before it changes anything, with opt-ins for Homebrew and the tailnet login.

Code: `{"kind":"path","value":"nix/scripts/bootstrap/lib.sh"}`, `{"kind":"path","value":"nix/scripts/bootstrap/nix-darwin.sh"}`, `{"kind":"path","value":"nix/scripts/bootstrap/nixos-wsl.sh"}`, `{"kind":"path","value":"nix/scripts/bootstrap/nixos.sh"}`, `{"kind":"path","value":"nix/scripts/tests/bootstrap.test.sh"}`

- **First-time setup is plain shell scripts, one per archetype, not just recipes**
  - Why: The user asked to decouple it from just: just needs .env, which the bootstrap writes, and a fresh install has neither just nor flakes. The scripts turn flakes on through NIX_CONFIG for their own process, read the host's nixType and username from the flake's exported configurations table (no system evaluation, so no hardware config needed yet), and run fixed steps: host, checkout, env, hardware (nixos), homebrew (darwin, --with-homebrew), system, tailscale (nixos, --with-tailscale). `just init` was removed so first-time setup has one owner.
- **Every bootstrap step is idempotent and --dry-run changes nothing**
  - Why: Each step checks before acting: .env is rewritten only when it differs (old kept as .env.bak); a hardware config already in the repo that differs from the machine's is kept unless --regen-hardware; the system is applied only when /run/current-system isn't the built one, with boot instead of switch when the kernel changes (NixOS) or the default user changes (NixOS-WSL fresh distro). Verified: nix/scripts/tests/bootstrap.test.sh (25 checks, stand-in nix and sudo in a throwaway repo) and --dry-run against the real flake for vgwsl2, vgkraken, vgsquid-jade (no hardware config yet) and vgmacbook.
- **First-time setup is plain shell scripts, one per archetype, started by `dot bootstrap`, which needs nothing but Nix**
  - Why: just needed .env, which the bootstrap writes, and a fresh install has neither; `dot` runs from the flake with nothing installed (nix run …#dot -- bootstrap), and it runs the same per-archetype scripts.
- **The repo needs Nix 2.26 or later (relative path inputs); the bootstrap checks it first and says how to get a newer one, and `dot update` is the only documented way to bump pins**
  - Why: Older Nix fails on path:./nix with a confusing error; a plain `nix flake update` at the root drifts the root lock from nix/flake.lock. bootstrap.test.sh checks 2.18 fails and 2.26 passes.

##### dot (feature, done)

One command per profile for a machine, from the vg-dotfiles checkout: the admin's dot applies, diffs, updates, checks, tests and inspects the machine and bootstraps a new one (nix/scripts/bootstrap/<archetype>.sh), a standard user's dot finds and tries packages, composes dev shells from layers, and shows the help topics (dot.help) and news (dot.news) of the features on the machine. It replaced just, the justfiles and bootstrap.sh.

#### NixOS (area, building)

Bare-metal NixOS machines: the sub-flake that builds them, the system modules they choose from, the NixOS-only home modules, and one node per host.

Code: `{"kind":"path","value":"home/nixos/default.nix"}`, `{"kind":"path","value":"home/nixos/modules/default.nix"}`, `{"kind":"path","value":"nix/nixos/flake.nix"}`, `{"kind":"path","value":"nix/nixos/modules/default.nix"}`, `{"kind":"path","value":"nix/nixos/modules/overlays/**"}`

- **A host imports hardware-configuration.nix only once it exists**
  - Why: Hosts not installed yet (vgnixmini, vgsquid-azul/onyx/jade) must still evaluate for the estate output; with the import filtered by builtins.pathExists they do, and a system build of one still fails clearly (the fileSystems assertion) instead of on a missing file. check-hosts.sh still reports them PENDING from git. vgkraken keeps the plain import: it has its file, so a lost one fails loudly.

##### Core (component, done)

What every NixOS machine is built from, each piece a switch a host can flip: boot, audio, connectivity, login and desktop sessions (Plasma, Hyprland), graphics (AMD and NVIDIA), input devices, the base environment, and the headless server profile.

Code: `{"kind":"path","value":"nix/nixos/modules/core/*"}`

- **Headless is two switches, core.headless (system) and nixtype.headless (home)**
  - Why: The repo also builds standalone homeConfigurations for option inspection, and those load only home/. Setting home options from the NixOS module (home-manager.users.<user>) would make that inspection show GUI apps that aren't installed. Same split as vgmacbook's tailscale (cask in nix/, alias in home/). Open alternative: a `headless` fact in the flake's configurations table passed through specialArgs, so both trees default from one value.
- **AMD GPUs get LACT with overdrive and ROCm OpenCL as opt-in switches**
  - Why: core.graphics.amd: early KMS and 32-bit graphics always; lact.enable adds lactd plus hardware.amdgpu.overdrive (RDNA3 fan control needs the ppfeaturemask), opencl.enable adds ROCm, clinfo and the render/video groups. All three 7800 XT hosts turn both on. ROCm, the kernel and LACT come from the binary cache (dry-run build), so nothing large compiles. NVIDIA options stay, now off by default.
- **Headless is two switches, core.headless (system) and nixtype.headless (home)**
  - Why: The repo also builds standalone homeConfigurations for option inspection, and those load only home/. Setting home options from the NixOS module (home-manager.users.<user>) would make that inspection show GUI apps that aren't installed. Same split as vgmacbook's tailscale (cask in nix/, alias in home/). Open alternative: a `headless` fact in the flake's configurations table passed through specialArgs, so both trees default from one value.
- **AMD GPUs get LACT with overdrive and ROCm OpenCL as opt-in switches**
  - Why: core.graphics.amd: early KMS and 32-bit graphics always; lact.enable adds lactd plus hardware.amdgpu.overdrive (RDNA3 fan control needs the ppfeaturemask), opencl.enable adds ROCm, clinfo and the render/video groups. All three 7800 XT hosts turn both on. ROCm, the kernel and LACT come from the binary cache (dry-run build), so nothing large compiles. NVIDIA options stay, now off by default.
- **The board's wifi/bluetooth chip is a host switch, core.wireless.chip (none, mt7922, mt7927)**
  - Why: MT7927 (MediaTek Filogic 380, on the X870 boards) is driven by mt7925e only from kernel 7.2 (checked in nixpkgs: 6.18.57's mt7925e has no 14c3:6639/7927 alias, 7.2.11 and 7.3 do), with its wifi firmware in linux-firmware 20261019 and ASPM turned off by the driver itself. So mt7927 asserts kernel >= 7.2 and redistributable firmware. Its bluetooth firmware (mediatek/mt7927/BT_RAM_CODE_MT6639_2_1_hdr.bin, asked for by btmtk in 6.18 and 7.3) is not in linux-firmware yet (MR !946 waits on MediaTek's redistribution sign-off), so the module adds it from the MR author's pinned commit (sha256 669c5c99..., matches the published hash) when bluetooth is on. mt7922 (mt7921e, 14c3:0616/7922) needs nothing beyond linux-firmware on any kernel; the option records it and asserts the firmware.
- **GNOME is a third desktop session beside Plasma and Hyprland, under SDDM**
  - Why: The user asked for it as an option. With Plasma also installed, plasma6 and seahorse both set programs.ssh.askPassword, so ksshaskpass is forced; gcr-ssh-agent is off as under Hyprland because gpg-agent is the SSH agent. Evaluated on vgkraken with gnome alone, with plasma, and with all three; no host turns it on yet.
- **Internet-only egress is one module, core.egress (groups and users' subordinate uids: internet and MagicDNS, never the tailnet or LAN), turned on by guest isolation and by CI's build users**
  - Why: The rule lived inside isolation.nix; CI needed the same for nixbld. One owner (AGENTS.md: coherence); same chain and commands, so a running host swaps the same rules. The isolation VM test and profiles.test.sh still cover it.

##### Hyprland (feature, building)

A Hyprland desktop assembled piece by piece (no desktop environment): waybar, fuzzel, mako, hyprlock, hypridle, hyprpaper, the keyring, Thunar, udiskie, and Kanagawa Dragon theming for Qt and GTK, all live-edited. Built and validated, not yet run on hardware.

Code: `{"kind":"path","value":"home/nixos/modules/hyprland/**"}`

- **Hyprland config is raw live-edited files, not home-manager's hyprland module**
  - Why: home-manager's wayland.windowManager.hyprland generates ~/.config/hypr/hyprland.conf, which would collide with hypr.d linked out of store. The compositor comes from the NixOS module (programs.hyprland, withUWSM); everything else is raw config in hypr.d, waybar.d, fuzzel.d, mako.d, qt6ct.d and uwsm.d, started from autostart.conf rather than systemd user units so none of it leaks into the Plasma session. Validated with Hyprland 0.52.2 --verify-config and fuzzel --check-config; not yet run on hardware.
- **Hyprland config is raw live-edited files, not home-manager's hyprland module**
  - Why: home-manager's wayland.windowManager.hyprland generates ~/.config/hypr/hyprland.conf, which would collide with hypr.d linked out of store. The compositor comes from the NixOS module (programs.hyprland, withUWSM); everything else is raw config in hypr.d, waybar.d, fuzzel.d, mako.d, qt6ct.d and uwsm.d, started from autostart.conf rather than systemd user units so none of it leaks into the Plasma session. Validated with Hyprland 0.52.2 --verify-config and fuzzel --check-config; not yet run on hardware.

##### Headless (feature, building)

The home side of a headless server: no GUI apps. Pairs with core.headless on the system side.

Code: `{"kind":"path","value":"home/nixos/modules/headless/**"}`

##### Tailscale (component, building)

tailscaled on a NixOS host: its own tailnet node, Tailscale SSH advertised, tailscale0 trusted.

Code: `{"kind":"path","value":"nix/nixos/modules/tailscale/**"}`

- **The ssh switch sets Tailscale SSH both ways (--ssh=true|false)**
  - Why: extraSetFlags was `--ssh` only when on, so turning the option off left a host that had once run `tailscale up --ssh` (or `tailscale set --ssh`) still advertising it. tailscaled-set now runs `tailscale set --ssh=<bool>` at every boot, so the option is the state either way. Checked: jade evaluates to --ssh=false, and with the switch forced on to --ssh=true; `tailscale set --help` lists --ssh=false.

##### Apps (component, done)

The desktop apps NixOS machines install by default (a headless host turns them off): Steam, Vivaldi, VS Code, Discord, Spotify, Prism Launcher and Proton Pass.

Code: `{"kind":"path","value":"home/nixos/modules/discord/**"}`, `{"kind":"path","value":"home/nixos/modules/minecraft/**"}`, `{"kind":"path","value":"home/nixos/modules/proton-pass/**"}`, `{"kind":"path","value":"home/nixos/modules/spotify/**"}`, `{"kind":"path","value":"home/nixos/modules/vscode/**"}`, `{"kind":"path","value":"nix/nixos/modules/steam/**"}`, `{"kind":"path","value":"nix/nixos/modules/vivaldi/**"}`

- **Proton Pass is the password manager**
  - Why: The user uses Proton Pass personally (also the secret backend AGENTS.md names). It's installed on every NixOS desktop (nixtype.proton-pass) and as a cask plus Safari extension on vgmacbook; the system keyring (gnome-keyring on vgkraken) only holds apps' own session tokens and is not a password manager.

##### vgkraken (component, building)

The main desktop: Radeon RX 7800 XT with LACT and ROCm, Hyprland as the daily session with Plasma kept as a fallback, and the keyring forced for Chromium-based apps.

Code: `{"kind":"path","value":"home/nixos/vgkraken/**"}`, `{"kind":"path","value":"nix/nixos/vgkraken/*"}`

- **Plasma stays as a fallback session beside Hyprland until Hyprland has run on the 7800 XT**
  - Why: core.desktop.sessions became a list so SDDM offers both. A broken Hyprland config or session environment then never locks the user out. Plasma adds 59 KDE packages (visible in fuzzel) but none of its theming, wallet or portals reach the Hyprland session. Drop it with core.desktop.sessions = [ "hyprland" ] once Hyprland is proven on the machine.
- **gnome-keyring as the Secret Service, Chromium apps forced onto it**
  - Why: Proton Pass is the password manager, but Electron and Chromium apps (Proton Pass itself, VS Code, Vivaldi) keep their own tokens in the system keyring, and they don't recognise Hyprland as a desktop, so they fall back to obfuscated plaintext. gnome-keyring runs standalone (unlocked by SDDM's PAM) and the three apps get --password-store=gnome-libsecret on vgkraken (verified in the built wrappers). Its gcr-ssh-agent is turned off: gpg-agent is already the SSH agent (core/env.nix), and two agents would race for SSH_AUTH_SOCK.
- **Plasma stays as a fallback session beside Hyprland until Hyprland has run on the 7800 XT**
  - Why: core.desktop.sessions became a list so SDDM offers both. A broken Hyprland config or session environment then never locks the user out. Plasma adds 59 KDE packages (visible in fuzzel) but none of its theming, wallet or portals reach the Hyprland session. Drop it with core.desktop.sessions = [ "hyprland" ] once Hyprland is proven on the machine.
- **gnome-keyring as the Secret Service, Chromium apps forced onto it**
  - Why: Proton Pass is the password manager, but Electron and Chromium apps (Proton Pass itself, VS Code, Vivaldi) keep their own tokens in the system keyring, and they don't recognise Hyprland as a desktop, so they fall back to obfuscated plaintext. gnome-keyring runs standalone (unlocked by SDDM's PAM) and the three apps get --password-store=gnome-libsecret on vgkraken (verified in the built wrappers). Its gcr-ssh-agent is turned off: gpg-agent is already the SSH agent (core/env.nix), and two agents would race for SSH_AUTH_SOCK.

##### vgnixmini (component, building)

A Plasma desktop on the defaults. Waits on its hardware-configuration.nix, which is generated on the machine.

Code: `{"kind":"path","value":"home/nixos/vgnixmini/**"}`, `{"kind":"path","value":"nix/nixos/vgnixmini/**"}`

##### vgsquid-azul (component, building)

A headless server with a Radeon RX 7800 XT for GPU compute (ROCm, LACT), reached over Tailscale and OpenSSH. Waits on its hardware-configuration.nix.

Code: `{"kind":"path","value":"home/nixos/vgsquid-azul/**"}`, `{"kind":"path","value":"nix/nixos/vgsquid-azul/**"}`

##### vgsquid-onyx (component, building)

vgsquid-azul's twin: a headless server with a Radeon RX 7800 XT for GPU compute, reached over Tailscale and OpenSSH. Waits on its hardware-configuration.nix.

Code: `{"kind":"path","value":"home/nixos/vgsquid-onyx/**"}`, `{"kind":"path","value":"nix/nixos/vgsquid-onyx/**"}`

##### Tenstorrent (component, building)

Tenstorrent accelerators on NixOS: the tt-kmd driver (newer than nixpkgs' where it must be) and tools, the 1G hugepages the host runtime maps, and fixes for what nixpkgs ships broken.

Code: `{"kind":"path","value":"nix/nixos/modules/tenstorrent/default.nix"}`

- **Tenstorrent hosts run the LTS kernel; hugepages reserved at boot**
  - Why: tt-kmd 2.7.0 (nixpkgs 26.05) fails to build on linuxPackages_latest (Linux 7.3 no longer provides zap_vma_ptes), and builds (cached) on the LTS kernel 6.18, so vgsquid-jade sets core.boot.kernel = "default". 4 x 1G hugepages per Blackhole card (upstream tt-system-tools' hugepages-setup.sh) are reserved on the kernel command line, more reliable than upstream's runtime allocation for 1G pages, and mounted at /dev/hugepages-1G (pagesize=1G, mode 0777) as upstream's mount unit does.
- **Tenstorrent hosts run the latest kernel with tt-kmd 2.11.0; hugepages reserved at boot**
  - Why: nixpkgs 26.05's tt-kmd 2.7.0 fails on 7.2 and 7.3 (implicit zap_vma_ptes, checked), and vgsquid-jade's X870 MT7927 wifi needs 7.2+. tt-kmd 2.11.0 builds on 7.3 (checked), so the module installs it in place of nixpkgs' (hardware.tenstorrent's four lines, since that module always takes the kernel's tt-kmd) and falls back to nixpkgs' once it reaches 2.11.0. jade's full system builds with tenstorrent.ko and mt7925e for 7.3; not yet loaded on the card.

##### vgsquid-jade (component, building)

Server with a Tenstorrent Blackhole p150a (no discrete GPU) on an X870 board (MediaTek MT7927 wifi), with a GNOME console session, that colleagues log into over the tailnet with their own accounts.

Code: `{"kind":"path","value":"home/nixos/vgsquid-jade/default.nix"}`, `{"kind":"path","value":"nix/nixos/vgsquid-jade/default.nix"}`, `{"kind":"path","value":"nix/nixos/vgsquid-jade/hardware-configuration.nix"}`

- **Colleagues get their own key-only accounts on vgsquid-jade, reached over a shared tailnet node**
  - Why: The user chose per-colleague Linux accounts with SSH keys and no sudo (core.headless.guests: name = [ keys ]), over Tailscale SSH (would need each colleague as a member of the user's tailnet, with access in the tailnet ACL outside this repo) and over one shared account. Colleagues reach the box by having the node shared to them from the Tailscale admin console; Tailscale SSH does not work across a node share, so login is OpenSSH. sshd listens only on the tailnet (core.headless.sshd.tailnetOnly: no firewall port; tailscale0 is trusted). Guests never get a password, so their keys are the only way in; the card's device nodes are 0666 (tt-kmd's udev rule), so no group is needed.
- **No Tailscale SSH on vgsquid-jade: colleagues come in by node share, so login is OpenSSH**
  - Why: The user chose node sharing for colleagues (only vgsquid-jade is shared, from the admin console; they accept it with their own Tailscale accounts, see nothing else of the tailnet and take no seats) over inviting them into the tailnet (they'd reach every other device unless ACLs restrict them, and count as users on the plan). With Tailscale SSH on, tailscaled answers port 22 on the tailnet address and judges each connection by the tailnet's SSH policy, which can never match a shared-in user, so they would be refused before reaching OpenSSH. jade sets modules.tailscale.ssh = false; everyone, the owner included, logs in through OpenSSH with a key (core.headless.guests, core.headless.sshd.authorizedKeys). To verify with the first colleague.
- **vgsquid-jade keeps the server profile and adds a GNOME session at its console on the CPU's iGPU**
  - Why: The user asked for GNOME only on jade. core.headless stays on (sshd over the tailnet, guest accounts); login, desktop (sessions = gnome) and core.graphics.amd come back on for the Ryzen iGPU, since there is no discrete GPU. The full system builds with GNOME, kernel 7.3 and tt-kmd 2.11.0.
- **Slurm gates the p150a and the CPUs on vgsquid-jade**
  - Why: The user chose Slurm-gated access over an honor system: the card's device nodes stop being open to every user; a Slurm prolog grants the job's user access to the card it was allocated and the epilog takes it back and clears that user's files in /dev/hugepages-1G. Login sessions get a capped CPU/memory share (a systemd user-slice limit), so real work goes through sbatch/srun. Rejected: leaving /dev/tenstorrent/* 0666 with Slurm only scheduling (anyone can skip the queue), and pam_slurm_adopt (no shell without a running job, which on a one-node cluster is also where people submit from).
- **Fairshare priority with slurmdbd accounting on vgsquid-jade**
  - Why: The user chose fairshare with accounting over FIFO + backfill: slurmdbd on a local MariaDB (unix-socket auth, so no database password exists), multifactor priority weighted by fairshare, so heavy users drop in priority and sacct keeps per-user history. Each colleague needs a Slurm association (sacctmgr add user) alongside their guest account.
- **Guest keys go into the public repo without their comments; usernames from the email name minus digits**
  - Why: The repo is public, so colleagues' keys are committed without their trailing email comments (a key needs none); the public keys themselves are fine to publish. The first three guests (yaxpatel, sameerjuin, siddhpatel) take their usernames from their email's local part without digits, chosen by the agent, easy to rename before their first login. Each also gets a Slurm association through modules.slurm.

##### Slurm (component, building)

Slurm as a one-node cluster on a shared box: schedules cores, memory and Tenstorrent cards (the `tt` GRES) between the owner and core.headless.guests, with fairshare priority from slurmdbd accounting on a local MariaDB. Access is gated: cards are root-only outside a job, login sessions get a capped slice.

Code: `{"kind":"path","value":"nix/nixos/modules/slurm/default.nix"}`

- **A card is usable only by the user of the job holding it**
  - Why: The user chose Slurm-gated access. A udev rule after tt-kmd's makes /dev/tenstorrent/* 0600 root; the prolog (PrologFlags=Alloc) reads the job's GRES indices from `scontrol show job -d` and adds the job user's ACL; the epilog removes it, kills whatever still holds the card (an fd outlives the ACL) and clears that user's /dev/hugepages-1G files unless another of their jobs runs. ConstrainDevices=yes keeps a job off cards it wasn't given.
- **Login sessions share a capped user.slice; jobs run outside it**
  - Why: So heavy work goes through Slurm: user.slice gets CPUQuota (modules.slurm.login.cpus) and MemoryMax (login.memory), as a drop-in; slurmd's jobs live under system.slice. MemSpecLimit keeps the login share, the cards' hugepages and 2 GiB for daemons out of what jobs can allocate. The owner's own sessions (GNOME included) are inside the cap too.
- **Every login account has a Slurm association, from the same list that makes the accounts**
  - Why: AccountingStorageEnforce=associations refuses jobs from users without one. The slurm-accounts oneshot adds the owner and every core.headless.guests name to the `colleagues` account, so adding a guest is one edit. It only adds: a removed guest keeps a stale association.
- **The munge key and slurmdbd's database password are made on the host at first boot, never in the store or the repo**
  - Why: Secrets never live in repos. munge-key creates /etc/munge/munge.key once (mungekey); slurmdbd-storage-pass writes a random /var/lib/slurmdbd/storage-pass once and sets it on MariaDB's slurm user (as root over the socket) before slurmdbd starts, via storagePassFile.
- **The node's hardware line comes from `slurmd -C` on the machine**
  - Why: A host's hardware is read where it lives: jade's is CPUs=24 Boards=1 SocketsPerBoard=1 CoresPerSocket=12 ThreadsPerCore=2 RealMemory=63432, from slurmd -C on jade. The module asserts modules.slurm.node is set.

##### Containers (feature, done)

Rootless Podman and distrobox for every user, each lingering so their containers and services outlive a login.

#### NixOS-WSL (area, done)

NixOS running under WSL2 on the Windows host: its sub-flake, its modules (base environment, tailscale) and its host.

Code: `{"kind":"path","value":"home/nixos-wsl/default.nix"}`, `{"kind":"path","value":"home/nixos-wsl/modules/**"}`, `{"kind":"path","value":"nix/nixos-wsl/flake.nix"}`, `{"kind":"path","value":"nix/nixos-wsl/modules/default.nix"}`, `{"kind":"path","value":"nix/nixos-wsl/modules/overlays/**"}`, `{"kind":"path","value":"nix/nixos-wsl/modules/tailscale/**"}`

##### Core (component, done)

The WSL base: the distro's user and hostname, zsh, nix-ld for the VS Code server, and fonts for WSLg apps.

Code: `{"kind":"path","value":"nix/nixos-wsl/modules/core/*"}`

##### vgwsl2 (component, done)

The WSL distro on vghydra: its own tailnet node, and the same Claude Code profiles as vgmacbook.

Code: `{"kind":"path","value":"home/nixos-wsl/vgwsl2/**"}`, `{"kind":"path","value":"nix/nixos-wsl/vgwsl2/**"}`

- **vgwsl2 runs NixOS VM tests on KVM once Windows exposes AMD-V**
  - Why: Other projects' `nix flake check` (Jacquard's VM tests) should run locally. The user is in the kvm group; Nix's system-features already include kvm and nixos-test (the NixOS default). WSL ships kvm-amd as a module (CONFIG_KVM_AMD=m, in /lib/modules), but after a WSL restart with nestedVirtualization=true the guest still had no svm flag and `Hyper-V: Nested features: 0x0` (VBS running), so the Windows side is asked by graft 01a165ae-63a0-71f3-9676-bf2acd806114 (vg-dotfiles-windows).

#### nix-darwin (area, done)

macOS through nix-darwin: its sub-flake, its system modules (Homebrew as the source of GUI and App Store apps, hotkeys, an optional window manager and status bar) and macOS-only home modules (keyboard layout, Homebrew aliases, the Tailscale CLI), and its host.

Code: `{"kind":"path","value":"home/nix-darwin/default.nix"}`, `{"kind":"path","value":"home/nix-darwin/modules/default.nix"}`, `{"kind":"path","value":"home/nix-darwin/modules/homebrew/**"}`, `{"kind":"path","value":"home/nix-darwin/modules/keyboard/**"}`, `{"kind":"path","value":"home/nix-darwin/modules/tailscale/**"}`, `{"kind":"path","value":"nix/nix-darwin/flake.lock"}`, `{"kind":"path","value":"nix/nix-darwin/flake.nix"}`, `{"kind":"path","value":"nix/nix-darwin/modules/default.nix"}`, `{"kind":"path","value":"nix/nix-darwin/modules/homebrew/**"}`, `{"kind":"path","value":"nix/nix-darwin/modules/hotkeys/**"}`, `{"kind":"path","value":"nix/nix-darwin/modules/overlays/**"}`, `{"kind":"path","value":"nix/nix-darwin/modules/statusbar/**"}`, `{"kind":"path","value":"nix/nix-darwin/modules/yabai/**"}`

##### Core (component, done)

The macOS base: the primary user, Touch ID for sudo, Dock, Finder, trackpad and keyboard defaults, fonts, and the hidutil key remap that is re-applied at every login.

Code: `{"kind":"path","value":"nix/nix-darwin/modules/core/*"}`

##### Apps (component, done)

Dockable .app bundles built from shell commands, among them an RDP <host>.app for each FreeRDP host that asks for one.

Code: `{"kind":"path","value":"home/nix-darwin/modules/apps/**"}`

##### vgmacbook (component, done)

The MacBook: its Homebrew casks and Mac App Store apps, FreeRDP to vghydra, Tailscale, and the personal and work Claude Code profiles.

Code: `{"kind":"path","value":"home/nix-darwin/vgmacbook/**"}`, `{"kind":"path","value":"nix/nix-darwin/vgmacbook/**"}`

#### Dev utils (area, done)

Flake templates new projects start from (the root flake's `templates`: `nix flake init -t ~/vg-dotfiles#<name>`), each a dev shell, a .envrc for direnv and a starter program whose test is the flake's check; and Nix examples to learn from (dev-utils/nix-examples). Not part of any machine.

Code: `{"kind":"path","value":"dev-utils/nix-examples/README.md"}`, `{"kind":"path","value":"nix/scripts/tests/templates.test.sh"}`

- **Every template starts a project whose own `nix flake check` passes, checked by starting one**
  - Why: A template that only evaluates can still hand out a project that doesn't build (a missing Cargo.lock, a uv workspace with no uv.lock: the Python template was exactly that, a flake.nix alone). templates.test.sh inits each into a fresh git repo and runs its check, its program and its dev shell, and breaks each language template's test to show the check catches it. Verified 2026-11-01 on vgwsl2: all five pass, all four controls fail on their test's assertion.
- **Templates follow nixos-26.05 and the toolbox: crane for Rust, bun for TypeScript, uv with uv2nix for Python, CMake and Ninja for C/C++**
  - Why: The user asked to finish the language templates (2026-11-01) without naming languages; these are the ones the user's projects build with (toolbox: crane approved, bun instead of npm/yarn/pnpm, uv; C++ with CMake in oriens-cam), and nixpkgs follows the release branch (baseline rule nix.nixpkgs-release; crane needs 26.05). Each starts with no third-party dependencies (Python's only is pytest, from uv.lock) so its check runs in the sandbox; the Bun template says how to add a locked node_modules once it has dependencies.
- **Template manifests name no license: the project made from one takes its own**
  - Why: dev-utils/nix-templates/* are copied verbatim into new projects by `nix flake init`, so a license in a template's manifest (Cargo.toml, pyproject.toml, package.json) would hand vg-dotfiles' license choice to every project started from it. Each new project gets its license from its own baseline (`tend baseline render`, its [license] in .tend/extends.toml), and license.manifest is checked there. Here it is waived for the templates only.
- **The templates' own tests run natively from the repo root by their manifests (cargo --manifest-path, uv run --locked), beside the Nix check templates.test.sh**
  - Why: On vghydra (Windows) the found tests never started: `cargo test -p hello` ran from the root, which has no Cargo.toml (cargo: could not find Cargo.toml), and `cd dev-utils/nix-templates/python && pytest ...` found no pytest (pwsh: not recognized); both under 0.5 s, reproduced with impl_score run 2026-12-01. They fail on Linux outside the template's dev shell too. Declared with the found tests' names, so they take their place: Rust by the template's Cargo.toml (cargo is on every machine, rustup on Windows, the rustup home module on Linux; verified here: 1 passed, and a broken greeting fails with left "Hi, nix!"), Python through uv from the template's uv.lock (the machine policy runs Python with uv run), needing uv, so a machine without it skips it instead of failing. Chosen over a platform-only declaration (needs os:linux) because these are fast native checks of the templates' code that need no Nix, while the Nix side (each template's own `nix flake check`) stays templates.test.sh's. The templates themselves are unchanged, so `nix flake init -t` hands out the same project. Not chosen: a root Cargo workspace naming the template (it would take over the template's Cargo.lock and put a Cargo project at the dotfiles' root).

##### base (component, done)

The default template: an empty dev shell (and a debug one on top) with places for packages and checks, loaded by direnv. Moved from the examples so it's a template like the others.

Code: `{"kind":"path","value":"dev-utils/nix-templates/base/**"}`

##### fhs (component, done)

A flake with an FHS environment, for software that expects a conventional Linux filesystem layout.

Code: `{"kind":"path","value":"dev-utils/nix-examples/fhs/*"}`

##### stdenv (component, done)

An example of building with stdenv, kept as a reference and deliberately not built (flake.nobuild.nix).

Code: `{"kind":"path","value":"dev-utils/nix-examples/stdenv/*"}`

##### python (component, done)

The Python template: a uv project (pyproject.toml, uv.lock, src layout) built with uv2nix, its virtualenv as the package, pytest against the installed package as the flake check, and a dev shell with the project installed editable.

Code: `{"kind":"path","value":"dev-utils/nix-templates/python/**"}`

##### rust (component, done)

The Rust template: built with crane (dependencies once, then the package, clippy with warnings denied, rustfmt and cargo test as flake checks over the same artifacts), and a dev shell with the same toolchain plus rust-analyzer.

Code: `{"kind":"path","value":"dev-utils/nix-templates/rust/**"}`

##### cpp (component, done)

The C/C++ template: CMake and Ninja, a library the program and its CTest tests share, the build with its tests as the flake check, compile_commands.json for clangd, and a dev shell with clang-tools and a debugger.

Code: `{"kind":"path","value":"dev-utils/nix-templates/cpp/**"}`

##### bun (component, done)

The TypeScript template on Bun: bun test as the flake check, the program packaged as bun running its sources, and a dev shell with bun and the TypeScript language server.

Code: `{"kind":"path","value":"dev-utils/nix-templates/bun/**"}`

#### Clan (area, building)

The clan (clan.lol): which machines Clan builds and deploys (`clan machines update`), their vars (keys and prompts, made by `clan vars generate`), and the Clan services this repo writes, laid out as clan-community's so they can be offered there.

Code: `{"kind":"path","value":"docs/clan.md"}`, `{"kind":"path","value":"nix/clan/default.nix"}`, `{"kind":"path","value":"nix/clan/estate.nix"}`

- **A clan machine is built from its sub-flake's own modules (mkClanMachine) plus Clan's; the master flake merges `clan.config.nixosConfigurations` over the sub-flakes' own, so `estate`, `dot` and check-hosts see one set**
  - Why: Clan's migration guide wraps an existing flake this way, and it lets machines move one at a time. The sub-flake stays the one owner of a host's module list (hostModules/baseModules), used by both its nixosSystem and its Clan machine.
- **A clan machine's per-host args (its row in `configurations`, its sub-flake's inputs, pkgs-unstable) come in as `_module.args`, without `self` and `system`; home-manager gets them from `hostArgs`, which both paths provide**
  - Why: Clan gives every machine one set of specialArgs, so per-host values can't ride there. No NixOS module here reads them inside `imports` (checked by grep, 2026-11-23), so module args work; nix/modules/home.nix handed `specialArgs` on to home-manager (whose home layer does use hostname and nixType in imports), so it now hands on `hostArgs`, the same set, set by every sub-flake's specialArgs and by mkClanMachine. `self` and `system` are left out of the module args since no module reads them and Clan or nixpkgs may define their own.
- **Clan reaches a machine as root at its tailnet name (deploy.targetHost = root@<host>)**
  - Why: Tailscale already carries every machine's SSH (Tailscale SSH, core.headless.sshd.tailnetOnly), so the tailnet name is the one stable address; the tailnet's SSH policy must allow root there.
- **Moving a machine under Clan changes nothing on it but what this repo asks for: Clan's recommended defaults are off, and vgwsl2 under Clan equals its sub-flake build (the settings those defaults touch always; the toplevel, or each named difference listed as intended)**
  - Why: The defaults changed vgwsl2's networking under WSL (misstep). clan-inert.test.sh, in check.sh, with forcing the defaults back on as its control.
- **Clan's networking.hostId (so /etc/hostid) is taken back, forced to null, on every clan machine without ZFS; it and the recommended defaults off live in nix/clan/inert.nix**
  - Why: clan-inert.test.sh found vgwsl2 gained /etc/hostid under Clan; no module here sets hostId and only ZFS reads it, and no machine runs ZFS. Forced so it holds whatever priority Clan uses; a ZFS machine keeps Clan's.
- **manyhands folds into vg-dotfiles: local LLM serving is rig, not product (the user's decision, 2026-11-23)**
  - Why: The user's vg- repos are their own rig; manyhands (llama-swap roles, opencode config, tuning notes) turned out to be rig. Ported: nix/roles.nix to nix/clan/llm-roles.nix (phase 1: the coder), its launcher and fetch to the llama-swap Clan service, nix/checks.nix to nix/clan/checks.nix (launchers, fetch-model), opencode/opencode.json to home/modules/opencode, the design and runbook's still-true parts to docs/llm-serving.md. Dropped: the Jacquard manifests and placement, the product design (control plane, leases, colleague gateway, dashboard, Go components), and docs/ideas/claude-code-harness.md (a separate project idea, not rig; it stays in manyhands' history). The user archives manyhands; its history stays on GitHub.

##### Builders (component, building)

A Clan service for Nix remote builds (@vg/builders): builders accept builds over SSH as nix-ssh, clients send theirs to every builder with its systems, jobs, speed and features; written to be offered to clan-community.

Code: `{"kind":"path","value":"nix/clan/services/builders"}`

- **One ed25519 key pair per instance, a shared Clan vars generator (builders-<instance>): clients deploy the private key, builders trust the public one through nix.sshServe (ssh-ng, write) with nix-ssh a trusted user**
  - Why: A shared generator needs no machine to read another's vars (the pattern of clan-core's sshd CA); nix.sshServe is NixOS's own builder user, its forced command the daemon alone. Trusted, because clients hand a builder derivations it must build as given.
- **The instance in this clan waits on vgkraken: it is declared but only on once vgkraken is a clan machine; every other clan machine is a client**
  - Why: The user named vgkraken the builder (2026-11-23); an inventory instance can't name a machine outside the clan, so it is guarded by `machines ? vgkraken` rather than commented out, and turns on when vgkraken moves in.
- **Clients give up on an unreachable builder after its connectTimeout (5 s by default, ssh_config per builder host); the instance's one client key makes every client a trusted user of the builders' stores, a known trade-off kept because every client is the owner's own machine**
  - Why: An offline dual-boot vgkraken stalled every client's builds on SSH's TCP timeout. Scoping the trust needs per-client signing keys, not done. builders.test.sh checks the ssh_config block with a control value.

##### Tailscale (component, building)

A Clan service that joins machines to the tailnet unattended with an auth key (a vars prompt), with Tailscale SSH as a setting, and serves a machine's local ports on the tailnet from its routes (`tailscale serve`); after schallerclan's, written to be offered to clan-community.

Code: `{"kind":"path","value":"nix/clan/services/tailscale"}`

- **Only machines with no tailscale yet join through the Clan service (vgnixmini now); vgwsl2 and the vgsquid servers keep modules.tailscale until each is given a key, then move over and drop it**
  - Why: Both set services.tailscale, so a machine in both would get two owners of one daemon; modules.tailscale's machines joined interactively and have no key in vars. vgnixmini runs none, and Clan reaches it by its tailnet name, so it joins with a key on its first boot.
- **Flags go through `tailscale set` (extraSetFlags), re-applied every boot; the serve role's routes are the whole serve config, reset and re-applied by one oneshot unit that resets it when stopped**
  - Why: As modules.tailscale found, nixpkgs passes extraUpFlags only on a fresh login, so `--ssh` set there wouldn't follow a change. Resetting before serving makes the routes declarative: a route taken out of the settings is gone after the next switch.
- **The serve role's funnel routes make single paths public (tailscale funnel), each on an HTTPS port no serve route uses, never `/`: Funnel opens a whole port, so sharing one would publish the tailnet-only routes**
  - Why: Funnel's allow-list is per host and port, not per path. The role's assertions refuse a shared port or `/`; funnel.test.sh exercises both refusals.
- **The serve unit can't hang a deploy: each tailscale call runs under timeout 20, the unit has a TimeoutStartSec over the whole script, and the wait for the node fails it after 60 s**
  - Why: `tailscale funnel` waits forever when the policy doesn't allow Funnel, and the oneshot had no start timeout, so vgkraken's first deploy could hang. funnel.test.sh checks all three.

##### buildbot-nix (component, building)

CI for this user's GitHub repos with buildbot-nix as a Clan service: a master (GitHub App backend, web UI on the tailnet through tailscale serve) that evaluates each push's and PR's flake checks and reports them to GitHub as commit statuses, and workers that build them; upstream's NixOS modules from a pinned input, wired to Clan vars (the app's ids and secrets prompted, the workers' password shared).

Code: `{"kind":"path","value":"nix/clan/build-egress.nix"}`, `{"kind":"path","value":"nix/clan/buildbot-reach.nix"}`, `{"kind":"path","value":"nix/clan/services/buildbot-nix/**"}`

- **buildbot-nix is upstream's NixOS modules (nixosModules.buildbot-master and .buildbot-worker) from a pinned buildbot-nix input following the machines' nixpkgs; the Clan service only wires them to vars and roles**
  - Why: One owner for CI's behaviour (upstream), one nixpkgs for the machines. The option names it sets are upstream's at the pin and no host evaluates them until vgkraken joins, so buildbot-options.test.sh checks each name is declared at the pin, on every check.sh run and every bump.
- **The GitHub App's credentials are prompted vars on the master (app id and client id public, read at evaluation; private key, webhook secret and client secret secret); the workers' password is one generated var shared by master and workers, and workers.json is generated from it and each worker's cores**
  - Why: Secrets a machine needs at run time are age-encrypted in the repo that declares the service (AGENTS.md: secrets). The password has nothing for the user to type, so it's generated, not prompted; workers.json regenerates when the workers or their cores change (validation).
- **The buildbot instance (master and worker on vgkraken) and its tailscale serve route turn on only when vgkraken joins the clan; the tailnet's MagicDNS suffix and vgkraken's core count are throws until set**
  - Why: An instance can't name a machine outside the clan (as builders). Both values are facts outside the code (the admin console, nproc on vgkraken), so they're asked of the user rather than guessed; a throw names what to set when vgkraken is added.
- **The master's web UI is reached on the tailnet over HTTPS through the tailscale service's serve role (nginx on port 80 behind it); GitHub's webhook can't reach it there, so pushes and PRs start builds only once /change_hook/github is made public, the user's choice**
  - Why: tailscale serve is tailnet-only. The narrowest public reach is Tailscale Funnel on the webhook path alone (calls checked against the webhook secret); it's exposure, so the user decides, and it belongs in the tailscale service as a setting once chosen (docs/clan.md).
- **The user chose Tailscale Funnel for buildbot's webhook, with only /change_hook/github public; everything else on the master stays tailnet-only**
  - Why: Stated by the user through the hub on 2026-11-23. Implemented: the tailscale service's serve role has `funnel` routes (one path each, `tailscale funnel --bg`, proxied at the same path); since Funnel opens a whole HTTPS port, the hook gets its own (8443) and the role refuses a funnel route on a serve port or on `/`. vgkraken's settings live in nix/clan/buildbot-reach.nix (web UI on 443 tailnet-only, hook on 8443), the master's webhookBaseUrl points at https://vgkraken.<tailnet>:8443/, and funnel.test.sh checks the boot script funnels exactly that path, with two broader configs as controls.
- **Only GitHub's webhook path is public: the master's web UI and login are tailnet-only on 443 (tailscale serve), and /change_hook/github alone is funneled, on HTTPS port 8443 where nothing else is served; webhookBaseUrl points there**
  - Why: The user's decision (2026-11-23). Funnel makes a whole port public, so the hook can't share 443 with the UI; nix/clan/buildbot-reach.nix holds the routes, and funnel.test.sh checks the resulting boot script funnels exactly that path on that port, with a funnel on `/` and one on 443 refused as controls.
- **CI builds only the repos listed in ciRepos (the master's repoAllowlist), and a worker's builds reach the internet only (core.egress for nixbld via nix/clan/build-egress.nix); fork PRs on a listed public repo still run there, which the docs say plainly**
  - Why: Anyone's PR on a topic-tagged public repo was evaluated and built on vgkraken, with fixed-output derivations reaching the LAN and tailnet. No PR-author restriction is known at the pin; evaluation fetches (as the buildbot user) stay unrestricted, since restricting them would cut the master off from remote workers. build-egress.test.sh checks the rule with a worker and its absence without.

##### llama-swap (component, building)

Local LLMs on a machine's GPU as a Clan service: NixOS's services.llama-swap on 127.0.0.1, each model (a role in nix/clan/llm-roles.nix, pinned by revision and sha256) a llama-server started on its first request and stopped when idle, its GGUF fetched on first start; opencode on the user's machines talks to it. Phase 1: the coder on vgwsl2 (CUDA under WSL).

Code: `{"kind":"path","value":"docs/llm-serving.md"}`, `{"kind":"path","value":"nix/clan/checks.nix"}`, `{"kind":"path","value":"nix/clan/llm-roles.nix"}`, `{"kind":"path","value":"nix/clan/services/llama-swap/**"}`

- **No model loads at boot: llama-swap starts each one on its first request and stops it after idleUnload (600 s) idle, and the model download unit is never wanted at boot**
  - Why: vghydra's GPU is shared with the user's games. llama-swap.test.sh checks no preload hook, the ttl and the fetch unit's wantedBy.
- **Phase 1 serves from NixOS-WSL only: wsl.useWindowsDriver (libcuda at /run/opengl-driver/lib), /dev/dxg allowed to the unit, the hardening CUDA trips over off, a static llama-swap user; the role asserts NixOS-WSL**
  - Why: Only vgwsl2 serves in phase 1 (the orchestrator's scope: only what vgwsl2 needs). Bare metal (phase 2, Vulkan on the 7800 XTs) needs /dev/dri and the render group in the service first.
- **llama.cpp comes from the machines' own nixpkgs 26.05, CUDA build at nixpkgs' default capabilities**
  - Why: manyhands pinned its own nixpkgs because 25.11's b6981 predates Qwen3.5/3.6; the machines are on 26.05 (b9190) now. Default capabilities keep the CUDA cache usable.

## Journal

### 2026-10-09 misstep: NVIDIA session variables were written for a GPU vgkraken no longer has

env-hyprland first exported LIBVA_DRIVER_NAME=nvidia and __GLX_VENDOR_LIBRARY_NAME=nvidia for the old PRIME setup; on the 7800 XT they would break VA-API and GLX. Removed when the hardware was confirmed. Lesson: confirm a host's target hardware before writing GPU-specific session environment.

_(agent:claude-code)_

### 2026-10-16 misstep: Tailscale SSH was set through extraUpFlags, which nixpkgs ignores without an auth key

Both the NixOS and the NixOS-WSL tailscale modules put --ssh in services.tailscale.extraUpFlags. nixpkgs passes those only from tailscaled-autoconnect, which exists only when authKeyFile is set, so the ssh option did nothing on vgwsl2, vgsquid-azul and vgsquid-onyx. Found by code review (two reviewers independently); confirmed in nixpkgs' tailscale.nix ("Only applied if services.tailscale.authKeyFile is specified"). Now extraSetFlags, which the tailscaled-set service applies at every boot. Lesson: check where nixpkgs actually consumes an option before relying on it, not just that it evaluates.

_(agent:claude-code)_

### 2026-10-16 misstep: GTK3 dark theme named Adwaita-dark with nothing installing it

autostart.conf set gtk-theme to Adwaita-dark, but gtk3 ships only Default and Emacs theme directories; Adwaita-dark comes from gnome-themes-extra, which vgkraken didn't have, so GTK3 apps (Thunar, pavucontrol) stayed light. Found by code review; confirmed by listing both packages' share/themes. gnome-themes-extra is now in the Hyprland module. Lesson: a theme or icon name in config needs the package that provides it beside it.

_(agent:claude-code)_

### 2026-10-21 misstep: home-manager 26.05's delta integration sets pager.diff/log/show itself

programs.delta.enableGitIntegration now writes pager.{diff,log,show,blame} through lib.hm.git.diffPagerConfig, so the module's own pager block ("delta") conflicted with it (`programs.git.iniContent.pager.diff' has conflicting definition values) and every Linux host failed to evaluate. Lesson: let the delta integration own git's pager settings; don't set them by hand alongside it.

_(agent:claude-code)_

### 2026-10-21 misstep: Evaluating every host passed, but the build of vgwsl2 failed: the upgrade was pushed broken

After the 26.05 bump check-hosts.sh passed for every host and commit 75540ba was pushed, but `nixos-rebuild switch` on vgwsl2 failed building home-manager-files ('Error installing file .config/nvim/init.lua outside $HOME'). File clashes and paths outside $HOME are caught only when home-files is built, never by evaluating drvPaths. Lesson: before pushing an input bump, also build each Linux host's `homeConfigurations.<host>.config.home-files` (small, no desktop closure) or switch one host for real.

_(agent:claude-code)_

### 2026-10-21 misstep: home-manager 26.05 writes nvim/init.lua, which can't land inside the out-of-store nvim.d link

programs.neovim now generates init.lua (provider settings) as xdg.configFile."nvim/init.lua"; with xdg.configFile."nvim" an mkOutOfStoreSymlink to nvim.d, home-manager refuses to install it ('outside $HOME') and the generation fails to build. Fixed with programs.neovim.sideloadInitLua = true: the generated lua loads through the wrapper (--cmd dofile) and nvim.d/init.lua stays the user's. Lesson: a live-edited config directory linked out of store must keep home-manager from writing files inside it.

_(agent:claude-code)_

### 2026-10-21 note: nix-darwin 26.05: homebrew.brewPrefix became homebrew.prefix

The old option pointed at the bin directory (/opt/homebrew/bin); homebrew.prefix is Homebrew's root (/opt/homebrew, as brew --prefix prints). The homebrew module builds brew's path and the launchd agents' PATH from `${homebrew.prefix}/bin`.

_(agent:claude-code)_

### 2026-10-21 obstacle: nixpkgs 26.05's tt-smi and tt-flash don't build

tt-smi 3.0.30 pins tt-tools-common==1.4.28 while nixpkgs has 1.6.0; pythonRelaxDeps doesn't reach it (the relax hook never runs before pythonRuntimeDepsCheckHook in this package), so the module overlays it with dontCheckRuntimeDeps, and `tt-smi --help` / `-v` run cleanly against 1.6.0 (only a pkg_resources deprecation warning). tt-flash 3.6.0 needs pyluwen~=0.8 but nixpkgs has 0.7.11, an API gap rather than a pin, so it is left out; firmware updates go through `uvx tt-flash`. Revisit both when nixpkgs bumps them.

_(agent:claude-code)_

### 2026-10-21 misstep: Took jade to share azul's and onyx's board, and guessed the X670E box

jade was described as the same base hardware as azul and onyx; it is the X870 (MT7927), and one of azul/onyx is the ASUS TUF X670E-PLUS WIFI. Lesson: a host's board is the user's fact; when it matters (wifi chip, kernel), ask or read lspci on the machine rather than carry it over from a sibling host.

_(agent:claude-code)_

### 2026-10-22 misstep: hyprpaper.conf was still in the pre-0.8 syntax after the 26.05 upgrade

26.05 ships hyprpaper 0.8.4, which only reads `wallpaper { monitor path fit_mode timeout order }` blocks; the old `preload =` / `wallpaper = ,path` lines would have left vgkraken without a wallpaper (never caught: evaluation doesn't parse runtime configs, and Hyprland hasn't run there yet). Moved to 0.8 syntax with the block sourced from a generated file. Lesson: after a release upgrade, check the live-edited configs of apps whose major version moved, not only the nix evaluation.

_(agent:claude-code)_

### 2026-10-23 obstacle: No KVM in vgwsl2 until Microsoft fixes nested virtualization on AMD (KB5127648)

vg-dotfiles-windows answered graft 01a165ae (planned): .wslconfig is right and now declared there; the cause is the October rollup KB5127648, whose AMD hypervisor (hvax64.exe 10.0.26100.9711) regressed nested virtualization (microsoft/WSL#41917, acknowledged 2026-10-19, fix pending, no date). The only workaround, removing the rollup, drops its security fixes: the user's call. Until then NixOS VM tests run on GitHub's runners; the todo here still waits on that graft, which vg-dotfiles-windows re-checks once the fix is installed.

_(agent:claude-code)_

### 2026-10-23 note: The checkout moved to C:\vg-dotfiles; vgwsl2's ~/vg-dotfiles link re-pointed

With the Windows repos at the top of C:\ (vg-dotfiles-windows 251054d), this repo moved from C:\vg-workspace\vg-dotfiles to C:\vg-dotfiles. vgwsl2's ~/vg-dotfiles is a hand-made link (not in the config), so it was re-pointed: ln -sfn /mnt/c/vg-dotfiles ~/vg-dotfiles. Nothing in the repo named the old path.

_(agent:claude-code)_

### 2026-10-25 note: Checked by building, not yet on the machine

Verified from vghydra under WSL: jade's etcSlurm builds (slurm.conf, cgroup.conf, gres.conf as intended), the prolog and epilog pass shellcheck, jade's whole system.build.etc builds, check-hosts.sh and exports.test.sh pass. Not verified: anything at run time (munge, MariaDB socket auth then password, slurmdbd, slurmd under cgroup v2, the ACL handoff, user.slice limits). No VM test: vgwsl2 has no /dev/kvm (graft 01a165ae) and flake checks don't exist yet.

_(agent:claude-code)_

### 2026-10-25 misstep: Prolog named slurm.conf, which names the prolog: infinite recursion

The first prolog/epilog exported SLURM_CONF=${etcSlurm}/slurm.conf, but slurm.conf carries Prolog=/Epilog= store paths, so evaluation recursed. Lesson: scripts slurm.conf points at find the Slurm tools at run time (/run/current-system/sw/bin, the wrapped binaries that carry the config), never through etcSlurm or the wrappers' store paths.

_(agent:claude-code)_

### 2026-11-10 note: Merged vgmacbook's dot work with the CI-off side (2026-11-09)

origin/main carried 24 commits made on vgmacbook on 2026-10-25/26 and pushed later: dot replacing just and bootstrap.sh, profiles, containers, shared folders, user news, a guest-isolation VM test run in CI. This checkout had 9 since: CI off (check.sh), the flake templates, estate capabilities, tend state. Conflicts were resolved keeping both: the justfile and .github/workflows/check.yml stay deleted, check.sh gained the workflow's new steps (profiles.test.sh, dot.test.sh, shellcheck without bootstrap.sh, the isolation VM test where /dev/kvm exists), the tenstorrent module keeps estate.capabilities beside dot.help, and README documents dot and check.sh. Upstream's code had been tagged to nodes it never added (Composition/dot, NixOS/Containers): added here.

_(agent:claude-code)_

### 2026-11-16 misstep: check-hosts and the templates test passed without evaluating anything when the flake didn't load

From a hub worker's worktree on Windows, WSL's nix can't open the repo (its .git names a Windows gitdir), so listing the hosts and the templates failed; both scripts threw that error away (2>/dev/null, an empty `read`), looped over nothing and exited 0. Shown by a control on 2026-11-16: with home/modules/git deliberately broken, check-hosts still passed in 11 s and templates in 0.3 s. Fixed: check-hosts.sh fails each output that lists no configurations, with nix's error, and templates.test.sh fails when no template is listed; rerun, both now fail there with `failed to resolve path 'C:/vg-dotfiles/.git/worktrees/...'`. Lesson: a check that loops over what it discovers fails when it discovers nothing; try it with a broken input before trusting its pass.

_(agent:hub-worker)_

### 2026-11-16 obstacle: No Nix check runs in a hub worker's worktree on Windows

WSL's git and nix can't resolve the worktree's Windows gitdir, so check-hosts, templates and check-wsl can't evaluate anything there; the plain-bash tests (exports, bootstrap-tests) fail on Windows anyway. The tendHooks change (home/modules/git, profiles.test.sh's new checks, the check-hosts and templates guards) is therefore unverified until check.sh runs from C:\vg-dotfiles or on a Linux machine. Asked tend for relative worktree paths (graft 01a1e321-3c8e).

_(agent:hub-worker)_

### 2026-11-24 obstacle: The Clan work was written without evaluating it or reading Clan's source

In the hub worker's worktree on vghydra (2026-11-23) there is no Nix, reading the scratchpad clones of clan-core, clan-community and schallerclan was denied, and so was WebFetch. The code follows the shapes the hub session read from clan-core at 88ebb82e (lib.clan's args, inventory instances with module.input = self, a clan.service with manifest.exports.out, schallerclan's tailscale generator) and otherwise memory of clan-core's API. Unverified until run in NixOS-WSL from a checkout of the branch: clan-core's 26.05 archive URL, that machines build with this flake's nixpkgs, that roles.<role>.machines.<name>.settings carries the interface's defaults, `machine.name` in perInstance, the "System" category, vars living in nix/vars, and that no _module.args name clashes with Clan's. impl_score run: every declared check said not run here.

_(agent:hub-worker)_

### 2026-11-24 obstacle: New files tagged under Composition until the Clan node is accepted

The commit hook refuses a `tend:` tag naming a node that only a pending proposal adds, so nix/clan/** carry `tend: vg-dotfiles/Composition` and the commits `Tend-Node: vg-dotfiles/Composition`. Once vg-dotfiles / Clan (and its Builders and Tailscale) are accepted, retag them.

_(agent:hub-worker)_

### 2026-11-24 obstacle: Upstream buildbot-nix couldn't be read from the hub worker: its option names are from memory until evaluated

The worker's shell has no Nix and fetching nix-community/buildbot-nix (raw.githubusercontent.com, gh api) was denied, so the service's option names (github.appId, appSecretKeyFile, webhookSecretFile, oauthId, oauthSecretFile, topic, repoAllowlist; worker workers, workerPasswordFile, masterUrl) and the GitHub App permissions in docs/clan.md come from the previous worker's patch and memory. buildbot-options.test.sh settles the names at the pin; the permissions are to be compared with upstream's README at the pinned revision before the app is made.

_(agent:hub-worker)_

### 2026-11-24 misstep: exports.test.sh loaded nix/ as path:, which can't reach the clan's vars at the repo root: estate's checks failed after round 1

Round 1 set the clan's `directory = ../..` (vars at the repo root). exports.test.sh loaded the flake as `builtins.getFlake "path:<nix/>"`, which copies nix/ alone to the store, so evaluating `estate` (which reaches the clan) failed with "path '/nix/store/' is not in the Nix store"; configurations' checks still passed. Found by the hub running check.sh in NixOS-WSL. Fixed: the test loads `git+file://<repo root>?dir=nix`, as thalam reads estate; buildbot-options.test.sh and docs/clan.md too; check-hosts.sh and dot pass a directory, which Nix reads from git, so they weren't affected. Lesson: a check loads a flake the way its real reader does, and once nix/ reaches above itself, nix/ is never evaluated as path:.

_(agent:hub-worker)_

### 2026-11-24 obstacle: The clan CLI can't read a clan in nix/: it evaluates the flake at the git root

Hub run in NixOS-WSL on round 1's branch: `nix run .#clan-cli -- machines list`, from nix/ and with `--flake git+file://<snapshot>?dir=nix`, failed with `attribute 'clanInternals' missing` although nix/flake.nix exports it. The CLI prefetches the flake and evaluates `path:<store path>`, which drops `?dir=`, and with no --flake it starts from the git root; so it always read the root flake. nix/ alone can't be a `path:` flake either: it reaches above itself (home/default.nix), so as path: it fails with `access to absolute path '/nix/store/home/default.nix'`. Not checked against clan-cli's source here (no network in the worker); the failure matches it.

_(agent:hub-worker)_

### 2026-11-24 misstep: A relative path input isn't locked from its own flake.lock: the root's `machines` pins came out fresh

dbcf564 assumed `nix flake lock` at the root would copy nix/flake.lock's pins into the root lock for `machines = path:./nix`, and that `nix flake update machines` would re-seed them. The hub's run in NixOS-WSL: the root lock re-resolved every input under machines fresh (nixpkgs 94c3211b of 2026-11-21 instead of nix/flake.lock's f68407657ad2, a new nixpkgs-unstable, and so on), and locks.test.sh failed on the first differing pin (darwin-src/home-manager). Lesson: the root lock's machines subtree has to be written from nix/flake.lock, not left to Nix; the test that compares them is what caught it, before any machine was built from the root.

_(agent:hub-worker)_

### 2026-11-25 misstep: Moving vgwsl2 under Clan turned on systemd-networkd and resolved: Clan's recommended defaults are on by default

clan.core.enableRecommendedDefaults defaults to true at the clan-core 26.05 pin; on the branch vgwsl2 had networking.useNetworkd and services.resolved.enable true and nix.settings.connect-timeout 5 (false/false/unset on main), its toplevel changed, and under WSL that fights the generated resolv.conf and can drop routes, tailscale and SSH with them. Found by the hub's fresh review, not by evaluating every host (which only checks it evaluates). Fixed: off for every clan machine; clan-inert.test.sh compares vgwsl2 under Clan with its sub-flake build. Lesson: wrapping a machine in a framework is checked by comparing the result with the unwrapped build, not by its evaluating.

_(agent:hub-worker)_

### 2026-11-25 misstep: The GitHub App steps were written from memory and were wrong: App webhook on, Webhooks write optional

Upstream's docs/GITHUB.md at the pin (12bdcf4) says the App's webhook stays off (buildbot-nix creates per-repo hooks at webhookBaseUrl + change_hook/github; with both, every event arrives twice) and Webhooks RW is required (hook creation fails 403 without it). Found by the hub's review reading upstream. Fixed in docs/clan.md. Lesson: setup steps for an upstream service are copied from its docs at the pin, or marked unverified and not given as steps.

_(agent:hub-worker)_

## Milestones


## Todos

### Open

- [ ] Generate and commit hardware-configuration.nix for vgsquid-azul (open, 2026-10-09)
- [ ] Generate and commit hardware-configuration.nix for vgsquid-onyx (open, 2026-10-09)
- [ ] Generate and commit hardware-configuration.nix for vgnixmini (open, 2026-10-09)
- [ ] First Hyprland session on vgkraken's 7800 XT (open, 2026-10-09)
- [ ] nvim, Zed and vscodevimrc setup (open, 2026-10-09)
- [ ] Secure boot with lanzaboote (open, 2026-10-09)
- [ ] ZFS with LZ4 compression (open, 2026-10-09)
- [ ] Flake `checks` running `nix flake check`, from check.sh (open, 2026-10-16)
- [ ] Set core.wireless.chip on azul and onyx (and vgkraken) from lspci -nn once installed (open, 2026-10-21)
- [ ] Drop the MT7927 bluetooth firmware fetch once linux-firmware ships it (open, 2026-10-21)
- [ ] vgwsl2: check /dev/kvm once Windows exposes AMD-V; load kvm-amd only if it's still missing (open, 2026-10-22)
- [ ] Verify Slurm on vgsquid-jade after its first build (open, 2026-10-25)
- [ ] NixOS VM test for the Slurm module (open, 2026-10-25)
- [ ] Bring vgsquid-jade up: bootstrap, commit its hardware-configuration.nix, join the tailnet (open, 2026-10-25)
- [ ] Onboard colleagues to vgsquid-jade (open, 2026-10-25)
- [ ] Git's global core.hooksPath runs tend's hook dispatcher on every Nix machine (doing, 2026-11-01)
- [ ] Nix remote builders: a KVM Linux host for NixOS VM tests, vgmacbook for aarch64-darwin (open, 2026-11-01)
- [ ] Add `kvm` to the hosts' estate capabilities once the vocabulary has it (open, 2026-11-09)
- [ ] Set kvm in the nix#estate capabilities where the modules turn KVM on, once vg-paradigms adds it to the vocabulary (todo 01a1c20b-18a4) (open, 2026-11-09)
- [ ] Verify the tend hook dispatcher change, then finish its todo and answer vg-paradigms' graft 01a19407-84f6 (open, 2026-11-16)
- [ ] Bring vgkraken into the clan as the builder (open, 2026-11-24)
- [ ] Retag nix/clan files to the Clan nodes once accepted (open, 2026-11-24)
- [ ] Lock clan-core and verify the clan in NixOS-WSL (open, 2026-11-24)
- [ ] Move the vgsquid servers and vgmacbook into the clan, and vgwsl2's tailnet to the tailscale service; buildbot-nix next (open, 2026-11-24)
- [ ] Create the buildbot-nix GitHub App and install it on the repos to build, with the build-with-buildbot topic (open, 2026-11-24)
- [ ] Set tailnetDomain and the buildbot worker's cores in nix/clan/default.nix when vgkraken joins the clan (open, 2026-11-24)
- [ ] Allow Funnel for vgkraken in the tailnet policy (the `funnel` node attribute) before it joins the clan (open, 2026-11-25)
- [ ] List the GitHub repos CI builds in ciRepos (nix/clan/default.nix) before vgkraken joins (open, 2026-11-25)
- [ ] Retag the llama-swap and opencode files to their nodes once accepted (open, 2026-11-27)

### Closed

- [x] Flake checks that evaluate every host (done, 2026-10-09)
- [x] Language flake templates (done, 2026-10-09)
- [x] QMK setup (dropped, 2026-10-09)
- [x] Use NixOS <-> home-manager dependency checking (osConfig) (dropped, 2026-10-09)
- [x] `tend:` header comments on the nix modules (done, 2026-10-16)
- [x] Decide how GitHub reaches the buildbot webhook (Tailscale Funnel on /change_hook/github, a public proxy, or none) (done, 2026-11-24)

## Design batches

```text
01a12285-3830..1a27  2026-10-09 21:15  user             1 op(s)  start the design of dotfiles
01a12286-80a8..9ab7  2026-10-09 21:16  user             1 op(s)  Extends ../vg-paradigms (nix)
01a12288-ab12..fa73  2026-10-09 21:19  user             1 op(s)  Licensed GPL-3.0-only WITH AdditionRef-Open-Project-Exception-1.0 OR LicenseRef-Royalty-Free-1.0 OR LicenseRef-Commercial-1.0
01a12289-9a3a..9f73  2026-10-09 21:20  scan:adopt       25 op(s)  The first draft of dotfiles's design, from its code: a part for each folder of code no node owns, linked to it; each still needs its intent (proposal 01a12288-d78a-77ae-b836-2a5f903889e1, proposed by scan:adopt, accepted by user)
01a122bd-3dee..f4cb  2026-10-09 22:16  agent:claude-code 139 op(s)  Restructure the accidental first draft into the repo's real layout (DESIGN.md: platforms, per-host overrides, home-manager layer with feature modules, dev-utils), keeping the drafted nodes by renaming/moving/merging so their history carries over.; Adopt the layering the code already keeps, and record the decisions made while building Hyprland, the vgsquid servers and the AMD setup, so they're flagged if what they rest on changes. (proposal 01a122bb-24bf-7339-812e-77eda7c86b67, proposed by agent:claude-code, accepted by user)
01a122be-b8f0..9925  2026-10-09 22:18  agent:claude-code 12 op(s)  Close adoption: file the test gap as one todo (a flake check evaluating every host reaches every part), the missing hardware configs as the user's todos, and TODO.md's open items as todos tied to the parts they touch. (proposal 01a122be-b211-700b-b65e-c09a9e4787d2, proposed by agent:claude-code, accepted by user)
01a146d0-8b0d..36a2  2026-10-16 22:23  agent:claude-code 6 op(s)  Every host now has a test: nix/scripts/check-hosts.sh evaluates each system and home configuration without building, registered on the root so it reaches every part. Closes the flake-checks todo; `nix flake check` + CI wait on the hardware configs. (proposal 01a122ca-4c02-71bd-9622-ecf0d85dc150, proposed by agent:claude-code, accepted by user)
01a1470a-122b..2308  2026-10-16 23:26  agent:claude-code 5 op(s)  Rename the project to vg-dotfiles (sibling of vg-dotfiles-windows, matching the folder layout), and record the review fixes: Tailscale SSH via extraSetFlags, the missing Adwaita-dark theme. (proposal 01a146e0-139c-70cf-9a6c-adf35831b253, proposed by agent:claude-code, accepted by user)
01a1471e-759e..3f45  2026-10-16 23:49  agent:claude-code 7 op(s)  The root rename (dotfiles → vg-dotfiles) left every decision pinned to node paths that no longer exist. Restate each unchanged, resting on the renamed nodes, superseding the old entry. (proposal 01a14718-841d-72ba-950d-aadd9d95c5aa, proposed by agent:claude-code, accepted by user)
01a1471e-76a9..0fd4  2026-10-16 23:49  agent:claude-code 2 op(s)  The tend: header todo is done (commit b9d587c): every nix module documents what it is for and names its part; docs parity is 1.0 on every part and the score went from 0.60 to 0.79. (proposal 01a1471d-ab9e-72f9-904a-8fc45b2f7eaa, proposed by agent:claude-code, accepted by user)
01a1471f-7582..2b42  2026-10-16 23:50  agent:claude-code 4 op(s)  Record the preferences the user stated this session as decisions (new baseline conduct: a stated preference goes into the journal when stated), so later sessions follow them without being told again. (proposal 01a1471e-a785-707e-91c4-8118d6f3bff2, proposed by agent:claude-code, accepted by user)
01a15b1b-1dc9..66c8  2026-10-20 20:57  agent:claude-code 2 op(s)  A stale decision re-read against its ground: the project's Home and Composition, renamed with the project; the rename still holds. (proposal 01a15afe-ba4c-733c-ab3e-99c3715b950f, proposed by agent:claude-code, accepted by user)
01a15d7a-638e..a03a  2026-10-21 08:01  agent:claude-code 3 op(s)  Record the 26.05 upgrade decision and the delta pager conflict it surfaced. (proposal 01a15d78-d91e-75f7-8a69-4599e841e400, proposed by agent:claude-code, accepted by user)
01a15d7a-638e..d4eb  2026-10-21 08:01  user             1 op(s)  read 2 item(s), as accepted (proposal 01a15d78-d91e..e400)
01a15d91-b1db..36d6  2026-10-21 08:26  agent:claude-code 5 op(s)  The 26.05 upgrade now covers the macbook too; record the build failure the eval-only check missed, its fix, and the nix-darwin option rename. (proposal 01a15d90-0405-76b6-8365-961b5be1117c, proposed by agent:claude-code, accepted by user)
01a15d91-b1db..d801  2026-10-21 08:26  user             1 op(s)  read 4 item(s), as accepted (proposal 01a15d90-0405..117c)
01a15db8-8f57..60d3  2026-10-21 09:08  agent:claude-code 11 op(s)  Add vgsquid-jade (Tenstorrent Blackhole p150a, colleagues over the tailnet) and the Tenstorrent module, with the access model the user chose and what nixpkgs 26.05 forced (LTS kernel, tt-smi overlay, no tt-flash). (proposal 01a15db6-6380-7067-a585-c367d85cb8f2, proposed by agent:claude-code, accepted by user)
01a15db8-8f57..70a7  2026-10-21 09:08  user             1 op(s)  read 5 item(s), as accepted (proposal 01a15db6-6380..b8f2)
01a15dc5-19af..29ac  2026-10-21 09:22  agent:claude-code 3 op(s)  Turn off Tailscale SSH on vgsquid-jade (node sharing for colleagues) and make the tailscale module's ssh switch declarative both ways. (proposal 01a15dbc-8318-76b9-ad69-a2a6e3a584bc, proposed by agent:claude-code, accepted by user)
01a15dc5-19af..ecf8  2026-10-21 09:22  user             1 op(s)  read 2 item(s), as accepted (proposal 01a15dbc-8318..84bc)
01a15dca-754d..cca6  2026-10-21 09:28  agent:claude-code 2 op(s)  News reviewed: 4 item(s) (proposal 01a15dca-754c-72c5-8537-9091f57cbd7e, proposed by agent:claude-code, accepted by user)
01a15dca-754d..3afa  2026-10-21 09:28  user             0 op(s)  read 1 item(s), as accepted (proposal 01a15dca-754c..bd7e)
01a15f8f-41f8..4166  2026-10-21 17:43  agent:claude-code 9 op(s)  MT7927 (X870) wifi/bluetooth support as core.wireless.chip; vgsquid-jade is the X870 box, so it moves to the latest kernel with tt-kmd 2.11.0; one of azul/onyx is the TUF X670E-PLUS WIFI; GNOME as a desktop session (user's request) (proposal 01a15f3a-d983-769d-859f-c1e84b748cce, proposed by agent:claude-code, accepted by user)
01a15f8f-41f8..f9cd  2026-10-21 17:43  user             1 op(s)  read 8 item(s), as accepted (proposal 01a15f3a-d983..8cce)
01a15f8f-42bd..a183  2026-10-21 17:43  agent:claude-code 3 op(s)  The user wants GNOME on vgsquid-jade's console (proposal 01a15f8e-9a98-7010-bf7c-250effe426f2, proposed by agent:claude-code, accepted by user)
01a15f8f-42bd..ff89  2026-10-21 17:43  user             1 op(s)  read 2 item(s), as accepted (proposal 01a15f8e-9a98..26f2)
01a15fba-d409..fc81  2026-10-21 18:30  agent:claude-code 14 op(s)  Bootstrap scripts per archetype, CI, root flake to 26.05, 26.05 deprecation warnings cleared, README rewritten (user's request: fix the problems found and add idempotent bootstrap scripts decoupled from just) (proposal 01a15faf-489c-72f5-8954-6975344631e7, proposed by agent:claude-code, accepted by user)
01a15fba-d409..b6c2  2026-10-21 18:30  user             1 op(s)  read 6 item(s), as accepted (proposal 01a15faf-489c..31e7)
01a165ad-0438..2f19  2026-10-22 22:13  agent:claude-code 1 op(s)  News reviewed: 1 item(s)
01a165be-0d77..7a06  2026-10-22 22:31  agent:claude-code 7 op(s)  The user asked for the Windows folder layout (vg-workspace/studio/documents/library/tools, school/work/projects, vg-wallpapers) on every Nix archetype, in the home folder; the machine repos follow vg-dotfiles-windows' graft 01a165b4; vgwsl2 KVM for NixOS VM tests (user in kvm, Windows side asked by graft) (proposal 01a165bb-a909-7360-a432-f2464324d9fd, proposed by agent:claude-code, accepted by user)
01a165be-0d77..a077  2026-10-22 22:31  user             1 op(s)  read 5 item(s), as accepted (proposal 01a165bb-a909..d9fd)
01a165cf-7ee1..a5b1  2026-10-22 22:50  agent:claude-code 1 op(s)  Keep the answer to Claude Code's personal and work profiles on every archetype, configurable per host where it was asked
01a165ec-4f72..f783  2026-10-22 23:22  agent:claude-code 1 op(s)  Keep the answer to A per-host flake output saying which system services each host runs, for the estate where it was asked
01a165f0-fd94..118e  2026-10-22 23:27  agent:claude-code 9 op(s)  vg-dotfiles-windows' grafts 01a165b4 (wallpaper slideshow) and 01a165bb (Claude Code profiles on every archetype), which the user asked to do; hyprpaper.conf moved to 0.8 syntax on the way (proposal 01a165cf-7cfb-7614-9994-80be73517566, proposed by agent:claude-code, accepted by user)
01a165f0-fd94..35fb  2026-10-22 23:27  user             1 op(s)  read 4 item(s), as accepted (proposal 01a165cf-7cfb..7566)
01a165f0-febb..e697  2026-10-22 23:27  agent:claude-code 4 op(s)  Tend's graft 01a16034: a per-host flake output of the system services each host runs, for the estate's Machine sources (proposal 01a165ec-4e25-722f-97cd-cf5f5ddc6a85, proposed by agent:claude-code, accepted by user)
01a165f0-febb..1113  2026-10-22 23:27  user             1 op(s)  read 2 item(s), as accepted (proposal 01a165ec-4e25..6a85)
01a165f1-2890..5df2  2026-10-22 23:27  agent:claude-code 1 op(s)  Keep the answer to Clone vg-paradigms, vg-deployments and vg-wallpapers; slideshow over vg-wallpapers where it was asked
01a16a2d-a2f3..2b2e  2026-10-23 19:12  agent:claude-code 1 op(s)  Keep the answer to A version on the `estate` and `configurations` outputs where it was asked
01a16a2d-cd6d..677c  2026-10-23 19:12  agent:claude-code 1 op(s)  News reviewed: 1 item(s)
01a16a36-842a..f1e3  2026-10-23 19:22  agent:claude-code 6 op(s)  vg-paradigms' graft 01a16a18 (a version on the exports); vg-dotfiles-windows' answer to the KVM graft; the repo moved to C:\vg-dotfiles (proposal 01a16a2d-a129-737a-8bd9-c726ce76a86f, proposed by agent:claude-code, accepted by user)
01a16a36-842a..3f50  2026-10-23 19:22  user             1 op(s)  read 3 item(s), as accepted (proposal 01a16a2d-a129..a86f)
01a171de-abd1..0489  2026-10-25 07:03  agent:claude-code 19 op(s)  The user chose how Slurm shares vgsquid-jade between colleagues; Slurm on vgsquid-jade: a one-node cluster that gates the p150a and the CPUs between colleagues with fairshare, plus what's left to do on the machine (proposal 01a171dd-c051-7070-9749-e670df371f14, proposed by agent:claude-code, accepted by user)
01a171de-abd1..fa08  2026-10-25 07:03  user             1 op(s)  read 14 item(s), as accepted (proposal 01a171dd-c051..1f14)
01a17505-d91d..d9e2  2026-10-25 21:44  agent:claude-code 3 op(s)  First colleagues on vgsquid-jade (proposal 01a171f2-39ae-7073-af4f-2f6b37ae46b8, proposed by agent:claude-code, accepted by user)
01a17505-d91d..be3b  2026-10-25 21:44  user             1 op(s)  read 1 item(s), as accepted (proposal 01a171f2-39ae..46b8)
01a19411-4c4c..bc4c  2026-10-31 22:25  agent:claude-code 1 op(s)  Keep the answer to CI by hand, not on every push (rule ci.on-demand) where it was asked
01a19411-7c39..a685  2026-10-31 22:25  agent:claude-code 1 op(s)  Keep the answer to Git's global hooks run tend's dispatcher on every repo where it was asked
01a19411-84a1..a4aa  2026-10-31 22:25  agent:claude-code 1 op(s)  News reviewed: 9 item(s)
01a1991f-9105..b2c3  2026-11-01 21:59  agent:claude-code 9 op(s)  vg-paradigms' two grafts of 2026-10-31 (CI off; git's global hooks): the workflow is replaced by a local check script, and the hook and remote-builder work is planned against what it waits on.; vg-paradigms' update to graft 01a19407: remote builders are part of the ask. (proposal 01a19412-0154-73e7-9d12-1e711d73bfc4, proposed by agent:claude-code, accepted by user)
01a1991f-9105..0f9a  2026-11-01 21:59  user             1 op(s)  read 6 item(s), as accepted (proposal 01a19412-0154..bfc4)
01a19994-bb2b..44ed  2026-11-02 00:07  agent:claude-code 7 op(s)  Refresh: the four stale claims' code changed only by additions (b2410a5 adds estate.services / estate.hostedOn lines; f4728f2 adds the exports output and comments), so each still holds as written. Composition's flake composes Shared and Home, as its claims already say (Shared and Home don't use Composition: it builds on them); the relations were undeclared. (proposal 01a19994-97b6-729f-b3d2-a4c12eeebe91, proposed by agent:claude-code, accepted by user)
01a199a2-d6c5..3dce  2026-11-02 00:22  agent:claude-code 4 op(s)  The user's request: clean up all TODOs, drop the osConfig and QMK items. (proposal 01a199a2-d6c3-7678-9d2b-6c178c6afa5c, proposed by agent:claude-code, accepted by user)
01a199a2-d6c5..69eb  2026-11-02 00:22  user             1 op(s)  read 1 item(s), as accepted (proposal 01a199a2-d6c3..fa5c)
01a199bc-2622..8d8f  2026-11-02 00:50  agent:claude-code 19 op(s)  The user asked to finish the language flake templates. (proposal 01a199b1-7064-7316-a231-4c9d9ddf8f11, proposed by agent:claude-code, accepted by user)
01a199bc-2622..8093  2026-11-02 00:50  user             1 op(s)  read 8 item(s), as accepted (proposal 01a199b1-7064..8f11)
01a199bc-26ea..800f  2026-11-02 00:50  agent:claude-code 2 op(s)  The stop guard flagged license.manifest on the Rust template's Cargo.toml; a template's manifest is the future project's, not this repo's. (proposal 01a199b2-2a43-73c0-bbc3-ccb58f0e31c3, proposed by agent:claude-code, accepted by user)
01a199bc-26ea..cc1a  2026-11-02 00:50  user             1 op(s)  read 1 item(s), as accepted (proposal 01a199b2-2a43..31c3)
01a1c1db-6ef1..9fed  2026-11-09 19:49  agent:claude-code 1 op(s)  News reviewed: 2 item(s)
01a1c1e4-5c4d..d666  2026-11-09 19:58  agent:claude-code 1 op(s)  Keep the answer to Each host's capabilities in the flake's `estate` output (L2's export) where it was asked
01a1c20c-17de..73a4  2026-11-09 20:42  agent:claude-code 1 op(s)  News reviewed: 1 item(s) (from a hub session)
01a1c211-5387..9a1c  2026-11-09 20:47  agent:claude-code 1 op(s)  News reviewed: 1 item(s) (from a hub session)
01a1c278-eb3b..0fd8  2026-11-09 22:41  agent:claude-code 5 op(s)  thalam's graft 01a19b0c: each host's capabilities in the flake's `estate` output; and the session's housecleaning (a stale claim reaffirmed: check.sh changed only by adding the templates step). (proposal 01a1c1db-a356-7352-ae2f-bde2327ae854, proposed by agent:claude-code, accepted by user)
01a1c278-eb3b..3a30  2026-11-09 22:41  user             1 op(s)  read 2 item(s), as accepted (proposal 01a1c1db-a356..e854)
01a1c278-ec27..90fc  2026-11-09 22:41  agent:claude-code 2 op(s)  News reviewed: 1 item(s) (proposal 01a1c20c-17dc-734d-aa8d-4485ac0e12c7, proposed by agent:claude-code from a hub session, accepted by user)
01a1c278-ec27..4cd2  2026-11-09 22:41  user             1 op(s)  read 1 item(s), as accepted (proposal 01a1c20c-17dc..12c7)
01a1c2d4-7d35..7615  2026-11-10 00:21  agent:claude-code 12 op(s)  The user asked (2026-11-09) for the merge of origin/main (24 commits from 2026-10-25/26, made on vgmacbook) with this checkout's 9 to be resolved. Upstream replaced just, the justfiles and bootstrap.sh with `dot`, and tagged code to nodes it never added (Composition/dot, NixOS/Containers); this side turned CI off. The merge keeps both: the workflow stays deleted and nix/scripts/check.sh carries its new steps. This brings the design level with the merged code. (proposal 01a1c2d1-e822-7696-b4c9-263fe0e0005e, proposed by agent:claude-code, accepted by user)
01a1c2d4-7d35..b64e  2026-11-10 00:21  user             1 op(s)  read 7 item(s), as accepted (proposal 01a1c2d1-e822..005e)
01a1e51f-f342..c051  2026-11-16 16:10  agent:hub-worker 16 op(s)  Todo 01a19411-2106 (vg-paradigms' graft 01a19407-84f6): tend's hook dispatcher is built (tend / Core / Checks, done: `tend code hook --dispatcher <dir>` writes the hooks; the machine's dotfiles point git's core.hooksPath at the folder). Every Nix machine's git now points there, and this repo's commit test is nix/scripts/check.sh, declared once for Linux and once for Windows (through WSL).; What the checks showed in this worktree: two Nix checks passed without evaluating anything, now made to fail; the Nix side of this todo is unverified until it's run from the main checkout. (proposal 01a1e321-efcc-7242-8fa0-0f1d544fd76a, proposed by agent:hub-worker from a hub worker, accepted by user)
01a1e51f-f342..859d  2026-11-16 16:10  user             1 op(s)  read 6 item(s), as accepted (proposal 01a1e321-efcc..d76a)
01a1f6aa-7d9a..2234  2026-11-20 01:55  agent:claude-code 1 op(s)  News reviewed: 1 item(s) (from a hub session)
01a20b38-4fad..3989  2026-11-24 01:42  agent:hub-worker 24 op(s)  Wrap the machine flake with clan-core (task from the hub, the user's decision of 2026-11-23): vgwsl2 and vgnixmini move into Clan first.; The builders Clan service (item 2 of the hub's Clan task).; The tailscale Clan service (item 3 of the hub's Clan task).; Docs, obstacles met, and what's left of the Clan task. (proposal 01a2079b-30f1-7524-bff7-46acfd939782, proposed by agent:hub-worker from a hub worker, accepted by user)
01a20b38-4fad..2c86  2026-11-24 01:42  user             1 op(s)  read 17 item(s), as accepted (proposal 01a2079b-30f1..9782)
01a20b38-512c..7b8c  2026-11-24 01:42  agent:hub-worker 18 op(s)  Record the lock-drift fix (item 1 of the hub's Clan round 2) as it's made.; Item 2 of the hub's second Clan round: the buildbot-nix service, under round 1's Clan node.; The master's web UI reaches the tailnet through the tailscale service's serve role.; Items 1-3 of the hub's second Clan round: the lock tests, the buildbot-nix service node (claims, code, its options test), the obstacle met, and what the user must do. (proposal 01a20af5-377d-733d-9848-51070b28d55e, proposed by agent:hub-worker from a hub worker, accepted by user)
01a20b38-512c..fbe7  2026-11-24 01:42  user             1 op(s)  read 10 item(s), as accepted (proposal 01a20af5-377d..d55e)
01a20b38-521f..9374  2026-11-24 01:42  agent:hub-worker 3 op(s)  Record the exports test misstep found by the hub's check run. (proposal 01a20b01-98b0-7518-b22e-25088d3d7d95, proposed by agent:hub-worker from a hub worker, accepted by user)
01a20b38-521f..8a28  2026-11-24 01:42  user             1 op(s)  read 1 item(s), as accepted (proposal 01a20b01-98b0..7d95)
01a20b38-530f..ae42  2026-11-24 01:42  agent:hub-worker 4 op(s)  Item 1 of the hub's second Clan round: make the clan CLI work against this repo; the obstacle met and the decision taken, as they happened.; Recorded as it happened: the hub's verification of item 1 failed the locks test. (proposal 01a20b38-530e-73b4-9be0-a73d5e51e9e0, proposed by agent:hub-worker from a hub worker, accepted by user)
01a20b38-530f..d7fa  2026-11-24 01:42  user             1 op(s)  read 3 item(s), as accepted (proposal 01a20b38-530e..e9e0)
01a2115f-80ea..b616  2026-11-25 06:23  agent:hub-worker 8 op(s)  The user's decision on the buildbot webhook (Funnel, the hook path only), as implemented in 5edbf8e. (proposal 01a20b3b-f5db-779c-bf7e-33256bd8fece, proposed by agent:hub-worker from a hub worker, accepted by user)
01a2115f-80ea..4bd8  2026-11-25 06:23  user             1 op(s)  read 4 item(s), as accepted (proposal 01a20b3b-f5db..fece)
01a2115f-81eb..3aeb  2026-11-25 06:23  agent:hub-worker 14 op(s)  The hub's fresh review of the Clan round: six fixes (Clan's recommended defaults, the GitHub App steps, the serve unit's timeouts, fork PRs, the builders' timeout and trust, Nix 2.26 and dot update), each committed with its test. (proposal 01a20b57-4faa-7585-8a24-15eb6b2999ff, proposed by agent:hub-worker from a hub worker, accepted by user)
01a2115f-81eb..0218  2026-11-25 06:23  user             1 op(s)  read 9 item(s), as accepted (proposal 01a20b57-4faa..99ff)
01a21e09-8324..622b  2026-11-27 17:24  agent:claude-code 1 op(s)  News reviewed: 5 item(s) (from a hub session)
01a21e61-6ac6..6d59  2026-11-27 19:00  agent:hub-worker 17 op(s)  Run 5 from the hub: the hostid fix, and manyhands folded into this repo (the user's decision): the llama-swap Clan service, its checks, the opencode config and the tuning doc. (proposal 01a21e0f-d853-7494-af78-2cb8656c82c7, proposed by agent:hub-worker from a hub worker, accepted by user)
01a21e61-6ac6..7c47  2026-11-27 19:00  user             1 op(s)  read 8 item(s), as accepted (proposal 01a21e0f-d853..82c7)
01a2301f-e7a1..6b04  2026-12-01 05:42  agent:hub-worker 4 op(s)  The discovered commands for the two templates' own tests never start outside the template's Nix dev shell: `cargo test -p hello` runs from the repo root, which has no Cargo.toml (cargo: could not find Cargo.toml), and bare `pytest` isn't on any PATH outside that shell (pwsh: 'pytest' is not recognized). Each now names its template's manifest so it runs from the root: cargo through the template's Cargo.toml (cargo is on every machine, by rustup), pytest through uv from the template's uv.lock (the machine policy's way to run Python on Windows), needing uv where it's run. The Nix side (each template's own flake check) stays templates.test.sh's.; Records why the template tests are declared this way, with the reproduction and the control. (proposal 01a23005-138f-7311-ac14-9d185120dd9e, proposed by agent:hub-worker from a hub worker, accepted by user)
01a2301f-e7a1..dc46  2026-12-01 05:42  user             1 op(s)  read 1 item(s), as accepted (proposal 01a23005-138f..dd9e)
```
