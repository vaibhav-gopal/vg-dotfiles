# imports every nix-darwin home module.
{ ... }:

{
  imports = [
    # Features
    ./apps
    ./homebrew
    ./keyboard
    ./tailscale
    ./wallpaper
  ];
}
