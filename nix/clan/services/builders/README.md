# builders

Nix remote builders. Machines in the `builder` role accept builds over SSH; machines in the `client`
role send their builds to every builder in the instance, so a laptop or a WSL distro can build (and
run NixOS VM tests) on a bigger machine with KVM.

## Roles

- **builder**: runs `nix.sshServe` (a `nix-ssh` user whose only command is `nix-daemon --stdio`,
  over `ssh-ng`, allowed to write), makes `nix-ssh` a trusted user, and sets its
  `nix.settings.system-features` to the features it offers.
- **client**: sets `nix.distributedBuilds` and one `nix.buildMachines` entry per builder (itself
  excepted, when a machine is both), with that builder's settings, and
  `builders-use-substitutes`, so a builder fetches from the caches instead of from the client.

## Settings (per builder)

| setting | default | what |
| --- | --- | --- |
| `hostName` | the machine's name | how clients reach it (its tailnet name under MagicDNS) |
| `systems` | `[ "x86_64-linux" ]` | the systems it builds for |
| `maxJobs` | `1` | builds a client sends it at once (set it from the machine's cores) |
| `speedFactor` | `1` | relative speed; clients prefer the fastest free builder |
| `supportedFeatures` | `[ "kvm" "nixos-test" "big-parallel" ]` | its system-features; add `"benchmark"` on a quiet machine |
| `publicHostKey` | `null` | its SSH host key, base64; without it root's `known_hosts` on each client must have it |
| `connectTimeout` | `5` | seconds a client's SSH waits to reach it (`ConnectTimeout` in each client's `ssh_config`, for that host): an offline builder costs each build that long, then the client builds elsewhere or itself |

## Vars

One generator per instance, shared by its machines: `builders-<instance>`, an ed25519 key pair
(`id_ed25519`, secret, deployed to every machine; `id_ed25519.pub`, public). No prompt:
`clan vars generate` makes it.

## Example

```nix
inventory.instances.builders = {
  module = { name = "@vg/builders"; input = "self"; };
  roles.builder.machines.big-box.settings = {
    maxJobs = 16;
    speedFactor = 2;
    publicHostKey = "c3NoLWVkMjU1MTkgQUFBQS4uLg==";
  };
  roles.client.tags = [ "all" ];
};
```

## Notes

- **Trust, a known trade-off:** the key is one per instance and `nix-ssh` is a trusted user on each
  builder, so every client holding the key can do on a builder's store what a trusted user can:
  hand it unsigned paths and derivations, which then serve other clients and the builder itself.
  A client that's compromised compromises the builders' stores. It's kept because every client
  here is the owner's own machine; scoping it (untrusted `nix-ssh`, clients signing what they send
  with their own keys, per-client keys) costs a signing key per client and isn't done.

- With Tailscale SSH on the builder, tailscaled answers SSH on the tailnet address and its policy
  decides, not `authorized_keys`: allow `root` on each client to log in as `nix-ssh` on the builder,
  or give `hostName` an address sshd answers.
- Check from a client, as root: `nix store info --store 'ssh-ng://nix-ssh@<builder>?ssh-key=<key>'`
  (`<key>`: the client's `clan.core.vars.generators.builders-<instance>.files.id_ed25519.path`), then
  `nix build --max-jobs 0 <something>` to force a remote build.
