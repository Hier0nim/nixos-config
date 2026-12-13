{
  config,
  lib,
  pkgs,
  ...
}:
let
  repositories = import ./runners.nix { inherit pkgs; };
  generatorName = name: "github-runner-${name}";
  devenvCache = "https://devenv.cachix.org";
  runner = name: repo: {
    enable = true;
    inherit (repo) url;
    name = "server-legion-${name}";
    noDefaultLabels = true;
    extraLabels = [ "${name}-legion" ];
    tokenType = "registration";
    tokenFile = config.clan.core.vars.generators.${generatorName name}.files.token.path;

    # Git must see the same path as actions/checkout, not a symlink.
    workDir = "/var/cache/private/github-runner-${name}";
    extraPackages =
      with pkgs;
      [
        curl
        devenv
        findutils
        gawk
        gnugrep
        gnused
        jq
        python3
        unzip
        util-linux
        xz
        zip
        zstd
      ]
      ++ (repo.extraPackages or [ ]);
    extraEnvironment = (repo.extraEnvironment or { }) // {
      # The runner clears its workspace on restart.
      DEVENV_CLI_CACHE = "/var/cache/private/github-runner-${name}-devenv";
      # The host Nix daemon builds outside the runner slice.
      NIX_CONFIG = ''
        max-jobs = 1
        cores = 4
        accept-flake-config = false
        extra-substituters = ${devenvCache}
      '';
    };
    serviceOverrides = {
      Slice = "githubci.slice";
      CacheDirectory = [
        "github-runner-${name}"
        "github-runner-${name}-devenv"
      ];
      CacheDirectoryMode = "0700";
      # The default bind mount hides systemd's UID mapping.
      BindPaths = lib.mkForce [ ];
      # CI must run tools from node_modules.
      ExecPaths = [ config.services.github-runners.${name}.workDir ];
      LogsDirectoryMode = "0700";
      Nice = 10;
      IPAddressDeny = [
        "10.0.0.0/8"
        "100.64.0.0/10"
        "172.16.0.0/12"
        "192.168.0.0/16"
        "fc00::/7"
        "link-local"
      ];
    };
  };
in
{
  clan.core.vars.generators = lib.mapAttrs' (
    name: repo:
    lib.nameValuePair (generatorName name) {
      files.token.mode = "0400";
      prompts.token = {
        description = "Fresh GitHub runner registration token for ${repo.url}";
        type = "hidden";
      };
      script = ''
        tr -d '\r\n' < "$prompts/token" > "$out/token"
        test -s "$out/token"
      '';
    }
  ) repositories;

  # Allow unprivileged clients to opt in without changing the host's default caches.
  nix.settings = {
    trusted-substituters = [ devenvCache ];
    trusted-public-keys = [ "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw=" ];
  };

  services.github-runners = lib.mapAttrs runner repositories;
  systemd.services = lib.mapAttrs' (
    name: _:
    lib.nameValuePair "github-runner-${name}" {
      unitConfig.ConditionPathExists = config.services.github-runners.${name}.tokenFile;
    }
  ) repositories;

  systemd.slices.githubci = {
    description = "Shared budget for GitHub Actions runners";
    sliceConfig = {
      CPUQuota = "400%";
      CPUWeight = 20;
      IOWeight = 20;
      MemoryHigh = "5G";
      MemoryMax = "6G";
      MemorySwapMax = "512M";
      TasksMax = 2048;
    };
  };
}
