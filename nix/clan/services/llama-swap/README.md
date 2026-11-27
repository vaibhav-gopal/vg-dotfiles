# llama-swap

Local LLMs on a machine's GPU: [llama-swap](https://github.com/mostlygeek/llama-swap) (NixOS's
`services.llama-swap`) on `127.0.0.1:<port>`, an OpenAI-compatible endpoint, in front of one
llama.cpp `llama-server` per model. A model starts on the first request that names it and stops
after `idleUnload` seconds idle; nothing loads at boot, so the GPU is free for other uses (games)
until a model is asked for.

## Roles

- **server**: llama-swap with the instance's `models`, each a llama-server that fetches its GGUF
  on its first start (pinned to a revision and checked against its sha256; one download at a time,
  resuming a partial one) into `/var/lib/llama-swap/models`, then serves it. A static
  `llama-swap` user owns the models. `llama-swap-fetch` (a oneshot, never started at boot)
  downloads every model ahead of time.

Phase 1 runs on NixOS-WSL only: the role turns on `wsl.useWindowsDriver` (the Windows driver's
libcuda at `/run/opengl-driver/lib`) and lets the unit open `/dev/dxg`. It asserts the machine is
NixOS-WSL; a bare-metal machine needs `/dev/dri` and the `render` group in this service first.

## Settings

| setting | default | what |
| --- | --- | --- |
| `models` | none | name → `{ description, backend ("cuda"), model { repo, rev, file, sha256 }, context, expertsInRam ? null, args ? [ ] }` (this repo's: `nix/clan/llm-roles.nix`) |
| `port` | `8080` | llama-swap's port on 127.0.0.1 |
| `idleUnload` | `600` | seconds idle before a model is stopped (llama-swap's `ttl`) |
| `firstStartTimeout` | `3600` | seconds llama-swap waits for a model to be up (`healthCheckTimeout`): the first start downloads it |

## Example

```nix
inventory.instances.llm = {
  module = { name = "@vg/llama-swap"; input = "self"; };
  roles.server.machines.wsl-box.settings.models = { inherit (import ./llm-roles.nix) coder; };
};
```

## Notes

- `curl localhost:8080/v1/models` lists the models; `curl localhost:8080/running` what's loaded;
  `journalctl -u llama-swap` shows each llama-server's output.
- `systemctl start llama-swap-fetch` downloads every model now (tens of GB) rather than on the
  first request, which then waits for it (`firstStartTimeout`).
- The option names it sets (`services.llama-swap.*`, `wsl.useWindowsDriver`) are checked by
  `nix/scripts/tests/llama-swap.test.sh`.
