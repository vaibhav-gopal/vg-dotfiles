# vgwsl2: flips and overrides the home module options for this machine.
# tend: vg-dotfiles/NixOS-WSL/vgwsl2
{ ... }:
{
  # opencode on the coder this machine serves (Clan's llm instance, llama-swap on localhost:8080)
  common.opencode.enable = true;
}
