# imports every NixOS-WSL system module.
{ ... }:
{
  imports = [
    # CORE MODULES
    ./core

    # OVERLAYS
    ./overlays

    # MODULES
    ./tailscale
  ];
}
