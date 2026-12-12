{
  description = "Hieronim's Clan configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    clan-core = {
      url = "https://git.clan.lol/clan/clan-core/archive/main.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-parts.follows = "clan-core/flake-parts";
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    terranix = {
      url = "github:terranix/terranix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
    determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/*";
    nix2container = {
      url = "github:nlewo/nix2container";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    arkenfox-userjs = {
      url = "github:arkenfox/user.js";
      flake = false;
    };
    nvim = {
      url = "github:Hier0nim/nvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    creamlinux-installer = {
      url = "github:Novattz/creamlinux-installer";
      flake = false;
    };
    pi-config = {
      url = "git+ssh://git@github.com/Hier0nim/dot_pi.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    opencode-flake = {
      url = "github:noblepayne/opencode-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    copyparty = {
      url = "github:9001/copyparty";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixflix = {
      url = "github:kiriwalawren/nixflix/v6.0.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    luciole = {
      url = "github:noctalia-dev/luciole";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    umbriel = {
      url = "github:noctalia-dev/umbriel";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    noctalia = {
      url = "github:noctalia-dev/noctalia";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    noctalia-greeter = {
      url = "github:noctalia-dev/noctalia-greeter";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    asus-px-keyboard-tool = {
      url = "github:a-chaudhari/asus-px-keyboard-tool";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" ];

      imports = [
        inputs.clan-core.flakeModules.default
        inputs.git-hooks.flakeModule
        ./machines/server-legion/flake-module.nix
      ];

      flake.clan.imports = [ ./clan.nix ];

      perSystem =
        {
          config,
          pkgs,
          system,
          ...
        }:
        let
          # Use the host nix on PATH instead of the wrapper's pinned upstream nix.
          clan = inputs.clan-core.packages.${system}.clan-cli.override {
            includedRuntimeDeps = [
              "age"
              "git"
            ];
          };
          clan-diff = pkgs.writeShellApplication {
            name = "clan-diff";
            runtimeInputs = [
              clan
              pkgs.coreutils
              pkgs.dix
              pkgs.openssh
              pkgs.jq
            ];
            text = builtins.readFile ./scripts/clan-diff.sh;
          };
        in
        {
          formatter = pkgs.nixfmt;
          pre-commit.settings.hooks = {
            nixfmt.enable = true;
            deadnix.enable = true;
            statix.enable = true;
          };

          packages = {
            inherit clan-diff;
          };

          apps.clan-diff = {
            type = "app";
            program = "${clan-diff}/bin/clan-diff";
          };

          devShells.default = pkgs.mkShell {
            shellHook = config.pre-commit.shellHook;
            packages = config.pre-commit.settings.enabledPackages ++ [
              clan
              clan-diff
              pkgs.dix
            ];
          };
        };
    };
}
