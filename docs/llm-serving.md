# Local LLM serving

Local coding models on the home GPUs, behind opencode, with no cloud model anywhere. This was the
manyhands project until it turned out to be rig, not product (2026-11-23): its serving and tuning
live here now, its history in the archived manyhands repo on GitHub. Its product side (a fleet
control plane, leases, a gateway for colleagues, a dashboard, Jacquard manifests) isn't carried
over.

## What runs where

| Role | Model | Quant | Machine | Placement | State |
| --- | --- | --- | --- | --- | --- |
| coder (build agent) | Qwen3.6-35B-A3B (MoE) | UD-Q6_K, 29.3 GB | vgwsl2 (NixOS-WSL on vghydra), RTX 5070 Ti 16 GB | attention and KV on the GPU, 28 expert layers in RAM (~20 GB) | phase 1: served |
| planner | Qwen3.6-27B (dense) | UD-Q3_K_XL, 14.5 GB | vgkraken, RX 7800 XT 16 GB | fully on the GPU, 32k context | phase 2 |
| reviewer | Qwen3-Coder-Next 80B-A3B | UD-Q4_K_XL, 49.6 GB | a second 7800 XT box ("box2") | experts in RAM (36 layers) | phase 2 |

- **Serving:** Clan's `llm` instance (`nix/clan/default.nix`) runs the llama-swap service
  (`nix/clan/services/llama-swap`) on vgwsl2: llama-swap on `127.0.0.1:8080`, one llama-server
  per model, started by the first request for it and stopped after 10 minutes idle. Nothing loads
  at boot: the GPU is shared with games, and a game started while a model is loaded competes with
  it for VRAM until the model idles out (`sudo systemctl restart llama-swap` frees it at once).
- **Roles:** `nix/clan/llm-roles.nix`, plain data: the model pinned by revision and sha256, the
  backend, the context and the tuned arguments. Only the coder is there; the others join with
  their machines.
- **Harness:** opencode (`home/modules/opencode`, on vgwsl2), config in
  `home/modules/opencode/opencode.d/opencode.json`: provider `vghydra` is this llama-swap; `plan`
  and `build` both use `vghydra/coder` until phase 2.
- **llama.cpp:** the machines' own nixpkgs 26.05 (b9190). manyhands pinned its own because 25.11
  shipped b6981, which predates Qwen3.5/3.6; the machines are on 26.05 now, so one nixpkgs does.
  The CUDA build (`cudaSupport`) is unfree (allowed on every machine here) and built for nixpkgs'
  default CUDA capabilities, so the CUDA cache can have it.

## Using it (phase 1)

On vgwsl2, after a deploy (`clan machines update vgwsl2`):

```sh
sudo systemctl start llama-swap-fetch   # optional: download the coder's 29 GB now
curl -s localhost:8080/v1/models        # lists coder (not loaded yet)
curl -s localhost:8080/running          # what's loaded
opencode                                # in a project
```

The first request for a model starts it: on its very first start it downloads the GGUF (resuming
a partial one, checked against its sha256) into `/var/lib/llama-swap/models`, then loads it, which
takes a minute or more; llama-swap waits up to an hour for that (`firstStartTimeout`).
`journalctl -u llama-swap -f` shows llama-server's output. From Windows (mirrored networking), the
same `localhost:8080` works.

**Done when** a real task completes end to end and the prompt cache holds between turns:

```sh
curl -s localhost:8080/upstream/coder/metrics | grep prompt_tokens_total
```

From the second turn on it should grow by roughly the new message, not the whole context. If it
grows by the whole context, something early in opencode's prompt changes every turn, and every
turn pays a full re-prefill (30-50 s at 40k tokens).

## What fits in 16 GB

- **The coder, Qwen3.6-35B-A3B at UD-Q6_K (29.3 GB),** can't fit: it runs hybrid, attention and
  the KV cache on the GPU, most expert layers in RAM (`--n-cpu-moe`). It activates ~3B parameters
  a token, so it decodes faster than a dense 14B, which is why the MoE executes and a dense model
  plans. Measured on vghydra (2026-10-08, b9190, 131k context, 28 expert layers in RAM): 9.8 GB of
  weights on the GPU, 19.2 GB in RAM; prompts at 340-420 tok/s, decoding ~19 tok/s while RAM
  isn't under pressure.
- **The planner, Qwen3.6-27B dense,** fits fully only at UD-Q3_K_XL (13.5 GiB) with 32k of q8 KV.
  IQ4_XS (14.4 GiB) leaves too little of a 16 GB card for the KV cache and compute buffers: the
  quant is chosen by VRAM, not quality. It uses full attention in 16 of its 64 layers, so its q8
  KV cache costs ~34 KiB a token: ~1.1 GiB at 32k, ~2.1 GiB at 64k. 32k is short for an agent
  that re-reads 20-60k tokens a turn; more context, a heavier quant with a few layers offloaded,
  or a q4 KV cache is for the benchmarks to decide.
- **The reviewer, Qwen3-Coder-Next (~46 GiB),** keeps about three quarters of its expert layers
  in RAM (36).
- Every role: `-ngl 99 -fa on --jinja -ctk q8_0 -ctv q8_0 -np 1 --metrics`. Always set `-np`:
  recent builds default to several slots, and without `--kv-unified` each slot gets `-c / -np` of
  the context.

## The `--n-cpu-moe` trap

Extra arguments are appended and llama-server takes the last value of a repeated simple flag
(`-c`, `--port`), but not of `--n-cpu-moe`: each one *adds* its layers to keep in RAM, so the
largest wins and an appended one can never lower the role's. So it's a field of the role
(`expertsInRam`), never in `args`.

Tuning it on vgwsl2: lower `expertsInRam` one step at a time (each expert layer is ~0.63 GiB of
VRAM), redeploy, load the model, and watch. **Under WSL, don't go by `nvidia-smi` approaching
16 GB:** Windows caps the dedicated VRAM WSL gets well below the card's 16 GB and moves the rest to
shared memory, which slows decoding instead of failing. Watch Windows' `GPU Process Memory`
counters for `vmwp` (dedicated vs shared) and the decode rate, and stop when shared memory grows
or decoding slows. 28 is where phase 1 stopped. For a quick experiment without a redeploy, stop
llama-swap and run the role's llama-server by hand with another value.

## WSL memory

The coder's ~20 GB of experts stay resident as pages of the memory-mapped 29 GB file. WSL's default
memory cap, half the host's RAM (31 GB on vghydra's 64 GB), is too little for that plus loading,
`--cache-ram` later and Nix builds: in phase 1 the model's pages were evicted and decoding fell from
~19 to 5-10 tok/s, with the host low on memory. About 40 GB is comfortable. The distro must also
keep running when no Windows process is attached (WSL stops an idle VM). Both are `.wslconfig` on
the Windows side (`memory=`, `vmIdleTimeout=`), which vg-dotfiles-windows owns, not this repo.

## Prefill, the real bottleneck

Agents re-read 20-60k tokens of context each turn, so prompt processing matters more than decode
speed, and that's why models never swap on a box: a swap kills the KV cache and forces a full
re-prefill. Estimates from bandwidth math (5070 Ti ~900 GB/s, 7800 XT ~620 GB/s, dual-channel
DDR5 ~75 GB/s, ~60% efficiency), not measurements, except where marked:

| Setup | Prefill (tok/s) | 40k-token prompt, cold |
| --- | --- | --- |
| 5070 Ti, 35B-A3B hybrid | ~800-1500 (340-420 measured under WSL) | ~30-50 s |
| 7800 XT, 27B dense | ~400-700 | ~60-100 s |
| 7800 XT, 122B-A10B hybrid | ~100-250 | 3-6 min |

On the hybrid setups prefill is bound by PCIe: for each prompt micro-batch llama.cpp copies the
RAM-resident expert weights to the GPU, so larger batches (`-b 4096 -ub 2048`) amortise the copy,
likely more than `--n-cpu-moe` does, at the cost of larger compute buffers. Benchmarks
(`llama-bench`) should cover batch sizes alongside expert layers, quants and context, and replace
these estimates.

## Why llama-swap

It runs each model as its own llama-server with explicit residency (start on demand, stop on idle,
groups that keep models co-resident), where llama.cpp's router mode had slot save/restore failing
(re-check that before relying on it: upstream has reworked router mode since).

## opencode

- Neutral model names (`coder`, `planner`): opencode injects sampling parameters (e.g. `top_p`)
  when a model ID contains certain substrings.
- Permissions: `edit: ask`; `bash: ask`, with allow-rules for read-only commands only in exact
  forms (`git diff`, `git log --oneline`), since `--output` writes files and `--no-index` reads
  outside the repo; `webfetch: deny`.
- No MCP servers: every tool schema is re-sent (and re-prefilled on a cache miss) every turn, and
  opencode's own tools cover files and git.
- Privacy: `share: disabled`, `enabled_providers` lists only the local ones, and `small_model` is
  local, so nothing falls back to a cloud provider.

## Phase 2: the planner and reviewer

- Both on 7800 XTs: Vulkan (`hardware.graphics.enable`, Mesa's RADV); the llama-swap service needs
  a `vulkan` backend and, on bare metal, `/dev/dri` and the `render` group for its unit first (it
  asserts NixOS-WSL today).
- vgkraken joins the clan first (as for builders and CI); "box2" is a placeholder until that
  machine has a name and a host here.
- Reach them over the tailnet (tailscale serve of llama-swap's port), then point opencode's
  `vgkraken` and `box2` providers there and set `agent.plan.model` to `vgkraken/planner`.
  `tailscale ping vgkraken` from vgwsl2 should show a direct path, not `via DERP`: latency matters,
  bandwidth doesn't (KB-sized API calls).
- Open: whether Qwen3.5-122B-A10B (~45-50 GB, experts in RAM) plans better than the 27B, which
  needs benchmarks on real architecture prompts.
