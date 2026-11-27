# The shell behind each model llama-swap runs (from manyhands' flake): fetch the role's GGUF once,
# then exec llama-server with the role's arguments. Plain functions over lib, so the service builds
# its scripts from them and nix/checks (llm-launchers, llm-fetch-model) lint and exercise the same
# text without building llama.cpp.
# tend: vg-dotfiles/Clan
{ lib }:
rec {
  # Shell that puts the file at `url` at $model once, checked against `sha256`: one download at a
  # time per file (flock), resuming a partial one, and starting over only when a finished download
  # doesn't verify. A download that fails keeps its .part for the next start. (curl treats a 416 on
  # resume, a .part already as long as the file or longer, as done; the hash check catches a bad
  # one.) Needs coreutils, curl and flock.
  fetchModel = { url, sha256 }: ''
    if [ ! -f "$model" ]; then
      mkdir -p "$(dirname "$model")"
      exec 9>"$model.lock"
      flock 9
      if [ ! -f "$model" ]; then
        part=$model.part
        verified() { echo "${sha256}  $part" | sha256sum --check --status 2>/dev/null; }
        curl -fL --retry 5 -C - -o "$part" "${url}"
        if ! verified; then
          rm -f "$part"
          curl -fL --retry 5 -o "$part" "${url}"
          verified || { echo "llama-swap: $part doesn't match its sha256" >&2; exit 1; }
        fi
        mv "$part" "$model"
      fi
      exec 9>&-
    fi
  '';

  modelUrl = role: "https://huggingface.co/${role.model.repo}/resolve/${role.model.rev}/${role.model.file}";

  # the role's model fetched into `modelsDir` (nothing else)
  fetchText = modelsDir: role: ''
    model=${modelsDir}/${role.model.file}
    ${fetchModel { url = modelUrl role; inherit (role.model) sha256; }}
  '';

  # Fetches the role's model if it's missing, then runs llama-server on 127.0.0.1:8080 with the
  # role's arguments; arguments passed in are appended (llama-swap passes `--port ${PORT}`), and
  # override simple flags. The role's expert layers in RAM are its own field: repeating
  # --n-cpu-moe adds up instead of replacing.
  launcherText = modelsDir: name: role: ''
    ${fetchText modelsDir role}
    exec llama-server --model "$model" --alias ${lib.escapeShellArg name} \
      --host 127.0.0.1 --port 8080 \
      -c ${toString role.context} ${lib.escapeShellArgs role.args} ${lib.optionalString (role.expertsInRam or null != null) "--n-cpu-moe ${toString role.expertsInRam}"} "$@"
  '';
}
