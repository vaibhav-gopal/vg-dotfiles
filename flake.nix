# root flake: `dot` (nix/dot), the dev shell for working on this repo (dot, and shellcheck for the
# scripts), the flake templates new projects start from, and the machine flake's (nix/) outputs the
# clan CLI reads. A fresh machine starts here:
# `nix run github:vaibhav-gopal/vg-dotfiles#dot -- bootstrap <host>`.
# Needs Nix 2.26 or later (the relative path input `path:./nix`). Update the pins with `dot update`,
# never a plain `nix flake update` here: that re-resolves nix/'s inputs and drifts from
# nix/flake.lock (nix/scripts/lock-root.sh, docs/clan.md).
# tend: vg-dotfiles/Composition
{
  description = "Starter environment for vg-dotfiles (Nix 2.26+; update pins with `dot update`, not `nix flake update`)";
  inputs = {
    flake-utils.url = "github:numtide/flake-utils";
    # the machine flake, nix/: the source of truth for every machine. A relative path input, so it's
    # read from this same checkout (or the same fetched tree) and may reach above nix/ (home/) as it
    # does on its own. nix/flake.lock is the one source of its pins: this lock's `machines` subtree is
    # written from it by nix/scripts/lock-root.sh (`dot update` runs it), never resolved by Nix here,
    # and nix/scripts/tests/locks.test.sh checks the two agree (docs/clan.md: the two locks).
    machines.url = "path:./nix";
    # the dev shell's nixpkgs is the machines' (nixos-26.05), so the repo pins one nixpkgs
    nixpkgs.follows = "machines/nixpkgs";
  };

  outputs = { self, nixpkgs, flake-utils, machines, ... }: (flake-utils.lib.eachDefaultSystem (system:
    let
        pkgs = import nixpkgs { inherit system; };
        dot = profile: pkgs.callPackage ./nix/dot/package.nix { inherit profile; };
    in {
        packages = {
            dot = dot "admin"; # the checkout is found from where it runs (or ~/vg-dotfiles)
            dot-standard = dot "standard";
            default = self.packages.${system}.dot;
        }
        # the machine flake's packages (clan-cli: `nix run .#clan-cli -- machines list`)
        // (machines.packages.${system} or { });

        devShells.default = pkgs.mkShellNoCC {
            packages = [
                self.packages.${system}.dot
                pkgs.shellcheck
                pkgs.jq # nix/scripts/lock-root.sh
            ];
        };
    }
  )) // {
    # The machine flake's outputs, as they are, so the clan CLI works from the repo root. It
    # evaluates the flake at the git root (it prefetches the flake and reads `path:<store path>`,
    # losing `?dir=nix`), so `clan machines list` run anywhere in the checkout reads these; nix/
    # stays where they're made, and `./nix#…` keeps working for everything else (thalam reads
    # nix#estate). Clan's vars and sops folders are at the repo root for the same reason
    # (nix/clan/default.nix: `directory`). docs/clan.md says how to run it.
    inherit (machines)
      clanInternals clan nixosConfigurations darwinConfigurations
      configurations estate exports;

    # starters for new projects: `nix flake init -t ~/vg-dotfiles#<name>` in an empty git repo
    # (dev-utils/nix-templates; nix/scripts/tests/templates.test.sh checks each one starts a project that passes)
    # tend: vg-dotfiles/Dev utils
    templates = let
      template = name: description: {
        path = ./dev-utils/nix-templates + "/${name}";
        inherit description;
        welcomeText = ''
          # ${description}
          `git add -A`, then `nix flake check` and `nix run`; `direnv allow` (or `nix develop`) for the dev shell.
          Rename `hello` to the project's name where the files say so.
        '';
      };
    in {
      base = template "base" "A dev shell to fill in";
      rust = template "rust" "A Rust project built with crane: clippy, fmt and tests as flake checks";
      cpp = template "cpp" "A C/C++ project with CMake and Ninja, its CTest tests as the flake check";
      bun = template "bun" "A TypeScript project on Bun, bun test as the flake check";
      python = template "python" "A Python project from uv.lock with uv2nix, pytest as the flake check";
      default = self.templates.base;
    };
  };
}
