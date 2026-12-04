# imports every nix-darwin system module.
{ ...  }:
{
  imports = [
    # CORE MODULES
    ./core

    # OVERLAYS
    ./overlays

    # MODULES
    ./homebrew
    ./hotkeys
    ./statusbar
    ./yabai
  ];
}
