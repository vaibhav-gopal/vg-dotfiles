# The local LLM roles, as plain data: each a model pinned to a repo revision and its file's sha256,
# the llama.cpp backend it runs on, and llama-server's arguments tuned for the machine it's placed
# on. nix/clan/default.nix gives a machine's llama-swap instance the roles it serves; the llama-swap
# service (nix/clan/services/llama-swap) turns each into a model llama-swap starts on demand.
# Phase 1 is the coder on vgwsl2 (vghydra's RTX 5070 Ti, 16 GB). The planner and reviewer (7800 XT
# boxes) and how every number here was found: docs/llm-serving.md. Moved here from manyhands.
# tend: vg-dotfiles/Clan
#
# `context` is also the model's `limit.context` in opencode's config
# (home/modules/opencode/opencode.d/opencode.json): change both together. Extra arguments are
# appended and llama-server takes the last value of a repeated simple flag (-c, --port), but not of
# --n-cpu-moe: each one adds its layers to keep in RAM, so the largest wins. That's why it's a
# field (`expertsInRam`), never an argument.
let
  common = [
    "-ngl" "99"
    "-fa" "on"
    "--jinja"
    "-ctk" "q8_0"
    "-ctv" "q8_0"
    # one slot gets the full context; recent builds default to several (each then gets -c / -np)
    "-np" "1"
    "--metrics"
  ];
in
{
  # RTX 5070 Ti, 16 GB: attention and KV on the GPU, most experts in RAM (~20 GB).
  coder = {
    description = "Build agent: Qwen3.6-35B-A3B";
    backend = "cuda";
    model = {
      repo = "unsloth/Qwen3.6-35B-A3B-GGUF";
      rev = "a483e9e6cbd595906af30beda3187c2663a1118c";
      file = "Qwen3.6-35B-A3B-UD-Q6_K.gguf";
      sha256 = "4fe53b148b46f9b88830e2a3055c5b15c3a4d1e3ddc9a1384a108d8b9d59f043";
    };
    context = 131072;
    # Of 40 layers' experts, ~0.63 GiB each. Under WSL, Windows caps the dedicated VRAM WSL gets
    # below the card's 16 GB; past it, buffers spill to shared memory and decoding slows.
    # 28 measured (2026-10-08): 9.8 GB of weights on the GPU, 19 tok/s.
    expertsInRam = 28;
    args = common;
  };
}
