# imports every NixOS system module.
{ ... }:
{
  imports = [
    # CORE MODULES
    ./containers
    ./core

    # OVERLAYS
    ./overlays

    # MODULES
    ./steam
    ./slurm
    ./tailscale
    ./tenstorrent
    ./vivaldi
  ];
}
