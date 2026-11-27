# Checks for the llama-swap service's shell (services/llama-swap/launcher.nix), from manyhands'
# nix/checks.nix: the launchers linted and the model download run against a local server. Neither
# builds llama.cpp. nix/flake.nix puts them in checks.x86_64-linux; check.sh builds them.
# (manyhands' third check, its Jacquard manifests, went with the manifests.)
# tend: vg-dotfiles/Clan
{ pkgs, lib }:
let
  launch = import ./services/llama-swap/launcher.nix { inherit lib; };
  roles = import ./llm-roles.nix;

  # A tiny stand-in model, served over HTTP in the sandbox (file:// has no 416, so it can't show
  # what a resume past the end does), and a download script built from the launchers' own fetch
  # step. Its path is the first argument.
  model = "hello";
  served = pkgs.writeTextDir "model.gguf" model;
  port = "8379";
  fetchScript = { sha256 ? builtins.hashString "sha256" model, url ? "http://127.0.0.1:${port}/model.gguf" }:
    pkgs.writeShellScript "fetch-model" ''
      set -euo pipefail
      model=$1
      ${launch.fetchModel { inherit url sha256; }}
    '';
  fetch = fetchScript { };
  fetchWrongHash = fetchScript { sha256 = builtins.hashString "sha256" "something else"; };
  # nothing listens there, so the download fails
  fetchUnreachable = fetchScript { url = "http://127.0.0.1:1/model.gguf"; };
in
{
  # each role's launcher, as writeShellApplication runs it, without building its llama.cpp
  llm-launchers = pkgs.runCommand "llm-launchers" { nativeBuildInputs = [ pkgs.shellcheck ]; } (
    lib.concatStrings (lib.mapAttrsToList (name: role: ''
      shellcheck -s bash ${pkgs.writeText "llama-swap-${name}" ''
        set -o errexit -o nounset -o pipefail
        ${launch.launcherText "/var/lib/llama-swap/models" name role}
      ''}
    '') roles) + "touch $out\n"
  );

  # The download step: fresh, resumed, corrupt, already complete, longer than the model, two at
  # once, a file that doesn't match its hash, and a failed download (which keeps its .part).
  llm-fetch-model = pkgs.runCommand "llm-fetch-model" {
    nativeBuildInputs = [ pkgs.coreutils pkgs.curl pkgs.util-linux pkgs.darkhttpd ];
  } ''
    darkhttpd ${served} --addr 127.0.0.1 --port ${port} >/dev/null 2>&1 & server=$!
    trap 'kill $server' EXIT
    for _ in $(seq 50); do curl -sf -o /dev/null http://127.0.0.1:${port}/model.gguf && break; sleep 0.1; done

    expect() {
      [ "$(cat m/x.gguf)" = ${lib.escapeShellArg model} ] || { echo "$1: wrong model" >&2; exit 1; }
      [ ! -e m/x.gguf.part ] || { echo "$1: .part left behind" >&2; exit 1; }
    }
    fresh() { rm -rf m; mkdir m; }

    fresh; ${fetch} m/x.gguf; expect fresh
    fresh; printf hellX > m/x.gguf.part; ${fetch} m/x.gguf; expect "full but corrupt .part"
    fresh; printf hel > m/x.gguf.part; ${fetch} m/x.gguf; expect "partial .part"
    fresh; printf hello > m/x.gguf.part; ${fetch} m/x.gguf; expect "complete .part"
    fresh; printf 'hello, longer' > m/x.gguf.part; ${fetch} m/x.gguf; expect ".part longer than the model"
    fresh; ${fetch} m/x.gguf & a=$!; ${fetch} m/x.gguf & b=$!; wait $a; wait $b; expect "two at once"

    fresh
    if ${fetchWrongHash} m/x.gguf 2>/dev/null; then echo "wrong hash: accepted" >&2; exit 1; fi
    [ ! -e m/x.gguf ] || { echo "wrong hash: model kept" >&2; exit 1; }

    fresh; printf hel > m/x.gguf.part
    if ${fetchUnreachable} m/x.gguf 2>/dev/null; then echo "unreachable: succeeded" >&2; exit 1; fi
    [ "$(cat m/x.gguf.part)" = hel ] || { echo "unreachable: the partial download was lost" >&2; exit 1; }

    touch $out
  '';
}
