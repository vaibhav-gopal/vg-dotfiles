# home-manager as a system module: the shared home layer for every user in profiles.users, each
# with their own profile, the host's masks and their own overrides.
# tend: vg-dotfiles/Shared
{ config, lib, usrlib, hostArgs, username, homedirectory, ... }:
let
  cfg = config.core.home;
  home = name: if name == username then homedirectory else config.users.users.${name}.home;
in {
  options.core.home = {
    enable = usrlib.mkEnableOptionTrue "enable home-manager configuration";
  };

  config = lib.mkIf cfg.enable {
    home-manager.useGlobalPkgs = true;
    home-manager.useUserPackages = true;
    # the host's args (its flake inputs and its row in `configurations`), whether they came in as
    # specialArgs or, on a Clan machine, as module args; the user's name and home come per user (below)
    home-manager.extraSpecialArgs = removeAttrs hostArgs [ "username" "homedirectory" ] // { inherit usrlib; };
    home-manager.backupFileExtension = "backup-before-home-manager";
    # the layer is shared, so its options are the user type's own (what `dot` lists for any user)
    home-manager.sharedModules = [
      ../../home/default.nix
      { profile.masks = config.profiles.masks; }
    ];
    home-manager.users = lib.mapAttrs (name: user: {
      imports = [ user.home ];
      _module.args = { username = name; homedirectory = home name; };
      profile.name = user.profile;
    }) config.profiles.users;
  };
}
