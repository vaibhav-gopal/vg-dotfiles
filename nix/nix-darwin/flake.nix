# nix-darwin sub-flake: inputs and the system configuration for the macOS host.
# tend: vg-dotfiles/nix-darwin
{
  description = "Darwin configuration for Vaibhav Gopal";

  inputs = {
    # CORE INPUTS
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-26.05-darwin";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # EXTRA INPUTS
    claude-code.url = "github:sadjow/claude-code-nix";
  };

  outputs = inputs@{ self, nixpkgs, nixpkgs-unstable, home-manager, nix-darwin, claude-code, ...  }:
  {
    # make the nix-darwin configuration factory function
    mkNixos = { rootSelf, configurations, ... }: (
      let
        darwinConfigs = nixpkgs.lib.filterAttrs (_: conf: conf.nixType == "nix-darwin") configurations;
        genHost = name: conf: nix-darwin.lib.darwinSystem (
        let
          # Common nixpkgs configurations (overlays, unfree packages, etc...) (applies to all except `pkgs` / `nixpkgs` itself ; which you configure in the actual submodules using nixos options)
          commonPkgsConfig = {
            inherit (conf) system;
            config.allowUnfree = true;
          };

          # the base `pkgs` argument is special, it is automatically created / configured and passed in (DO NOT modify, outside of sub modules, many other non-user made modules use this configuration option!)
          # Need to set any other nixpkgs channel / input other than the main one (used to create system config) explicitly here (options DO NOT get passed into submodules)
          pkgs-unstable = import nixpkgs-unstable commonPkgsConfig;

          # pass in: flake inputs // current system configuration // extra nixpkgs channels
          args = inputs // conf // { inherit pkgs-unstable; };
          # hostArgs: the same set again, for what hands it on (home-manager's extraSpecialArgs, nix/modules/home.nix)
          specialArgs = args // { hostArgs = args; };
        in {
          inherit (conf) system; # inherit system > tells which specific `pkgs` / `nixpkgs` version to use 
          inherit specialArgs; # inherit specialArgs > pass in specialArgs into every sub module

          modules = [
            #################CORE#################
            # home-manager includes
            home-manager.darwinModules.home-manager

            # core modules
            rootSelf.nixosModules.usrlib
            rootSelf.nixosModules.home
            rootSelf.nixosModules.profiles
            rootSelf.nixosModules.nix
            rootSelf.nixosModules.estate
            ./modules

            #################USER#################
            ./${name} # automatically looks for a folder named after configuration name
          ];
        });
      in 
        nixpkgs.lib.mapAttrs genHost darwinConfigs 
    );

    # make the home-manager configuration factory function
    mkHome = { rootSelf, configurations, ... }: (
      let
        darwinConfigs = nixpkgs.lib.filterAttrs (_: conf: conf.nixType == "nix-darwin") configurations;
        genHome = name: conf: home-manager.lib.homeManagerConfiguration (
        let
          commonPkgsConfig = {
            inherit (conf) system;
            config.allowUnfree = true;
          };
          pkgs = import nixpkgs commonPkgsConfig;
          pkgs-unstable = import nixpkgs-unstable commonPkgsConfig;
          extraSpecialArgs = inputs // conf // { inherit pkgs-unstable; };
        in {
          inherit pkgs extraSpecialArgs;

          modules = [
            #################CORE#################
            rootSelf.homeModules.home
            rootSelf.nixosModules.usrlib
          ];
        });
      in
        nixpkgs.lib.mapAttrs genHome darwinConfigs
    );
  };
}
