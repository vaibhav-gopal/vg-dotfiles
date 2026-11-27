# opencode, the coding agent, on the local models only (from manyhands): its config is the raw
# opencode.d/opencode.json, linked live into ~/.config/opencode (opencode's global config). The
# `vghydra` provider is the llm instance's llama-swap on localhost:8080 (nix/clan/llm-roles.nix:
# a model's `context` is its limit.context here, change both together); `vgkraken` and `box2`
# are phase 2's planner and reviewer, not served yet. Sharing is off and only these providers are
# enabled, so nothing falls back to a cloud model. docs/llm-serving.md: the harness.
# tend: vg-dotfiles/Home
{ config, lib, pkgs, usrlib, ... }:
let
  cfg = config.common.opencode;
in {
  options.common.opencode = {
    enable = usrlib.mkEnableOptionFalse "opencode, with the local models' config";
    package = usrlib.mkPackageOption "The opencode package" pkgs.opencode;
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];
    xdg.configFile."opencode/opencode.json".source = config.lib.dot.source "home/modules/opencode/opencode.d/opencode.json";
  };
}
