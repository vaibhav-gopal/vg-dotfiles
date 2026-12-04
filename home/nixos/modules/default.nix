# imports every NixOS home module.
{ ... }:

{
  imports = [
    ./discord
    ./headless
    ./hyprland
    ./minecraft
    ./proton-pass
    ./spotify
    ./vscode
    ./wallpaper
  ];
}
