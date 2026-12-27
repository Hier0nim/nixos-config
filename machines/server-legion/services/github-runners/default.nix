{
  config,
  lib,
  pkgs,
  self,
  ...
}:
let
  pools = import ./runners.nix;
  devenvCache = "https://devenv.cachix.org";
  privateNetworks = [
    "10.0.0.0/8"
    "100.64.0.0/10"
    "172.16.0.0/12"
    "192.168.0.0/16"
    "fc00::/7"
    "link-local"
  ];

  # The upstream count option shares a user and token. Each worker needs its own.
  poolWorkers =
    name: pool:
    assert lib.assertMsg (pool.count > 0) "${name}: expected at least one GitHub runner";
    lib.genList (
      index:
      let
        # Scaling the pool must not rename its first registration.
        suffix = lib.optionalString (index != 0) "-${toString (index + 1)}";
      in
      {
        id = "${name}${suffix}";
        user = "${name}-ci${suffix}";
        uid = pool.firstUid + index;
        label = "${name}-legion";
        inherit (pool) url;
        environment = if pool ? environment then pool.environment index else { };
      }
    ) pool.count;
  workers = lib.concatLists (lib.mapAttrsToList poolWorkers pools);

  checkDocker = pkgs.writeShellScript "check-runner-docker" ''
    set -eo pipefail
    for tool in gh ssh scp docker node npm; do command -v "$tool"; done
    for attempt in {1..60}; do
      if timeout 5 docker info --format '{{json .SecurityOptions}}' | jq -e 'index("name=rootless") != null'; then
        exit 0
      fi
      sleep 1
    done
    echo "Rootless Docker unavailable" >&2
    exit 1
  '';

  workerConfig =
    {
      id,
      user,
      uid,
      label,
      url,
      environment,
    }:
    let
      unit = "github-runner-${id}";
      manager = "user@${toString uid}";
      runtime = "/run/user/${toString uid}";
      tokenFile = config.clan.core.vars.generators.${unit}.files.token.path;
      workDir = "/var/cache/${unit}";
      # The listener clears its workspace on restart, so keep caches beside it.
      caches = {
        DEVENV_CLI_CACHE = "${workDir}-devenv";
        NUGET_PACKAGES = "${workDir}-nuget";
        npm_config_cache = "${workDir}-npm";
        XDG_CACHE_HOME = "${workDir}-xdg";
      };
    in
    {
      clan.core.vars.generators.${unit} = {
        files.token.mode = "0400";
        prompts.token = {
          description = "Fresh GitHub runner registration token for ${id} (${url})";
          type = "hidden";
        };
        script = ''
          tr -d '\r\n' < "$prompts/token" > "$out/token"
          test -s "$out/token"
        '';
      };

      users.groups.${user} = { };
      users.users.${user} = {
        isSystemUser = true;
        inherit uid;
        group = user;
        home = "/var/lib/${user}";
        createHome = true;
        homeMode = "0700";
        autoSubUidGidRange = true;
        linger = true;
      };
      services.openssh.settings.DenyUsers = [ user ];

      services.github-runners.${id} = {
        enable = true;
        inherit
          user
          url
          tokenFile
          workDir
          ;
        name = "server-legion-${id}";
        noDefaultLabels = true;
        extraLabels = [ label ];
        tokenType = "registration";
        extraPackages = with pkgs; [
          binutils
          chromium
          curl
          self.inputs.devenv.packages.${pkgs.stdenv.hostPlatform.system}.default
          diffutils
          findutils
          gawk
          gh
          gnugrep
          gnused
          jq
          nodejs_24
          openssh
          python3
          unzip
          util-linux
          xz
          zip
          zstd
          config.virtualisation.docker.package
        ];
        extraEnvironment =
          environment
          // caches
          // {
            DOCKER_HOST = "unix://${runtime}/docker.sock";
            DOTNET_PROCESSOR_COUNT = "4";
            NIX_CONFIG = ''
              max-jobs = 1
              cores = 4
              accept-flake-config = false
              extra-substituters = ${devenvCache}
            '';
          };
      };

      systemd = {
        # CacheDirectory can map an old nobody-owned workspace only inside the
        # listener. Rootless Docker needs the same owner on the host.
        tmpfiles.rules = [ "d ${workDir} 0700 ${user} ${user} - -" ];
        services.${unit} = {
          unitConfig.ConditionPathExists = tokenFile;
          requires = [ "${manager}.service" ];
          after = [ "${manager}.service" ];
          serviceConfig = {
            Slice = "githubci.slice";
            Nice = 10;
            IPAddressDeny = privateNetworks;
            CacheDirectory = map baseNameOf (lib.attrValues caches);
            CacheDirectoryMode = "0700";
            ReadWritePaths = [ workDir ];
            LogsDirectoryMode = "0700";
            RuntimeDirectoryMode = "0700";
            # Keep the workspace visible to the rootless daemon at the same path.
            BindPaths = lib.mkForce [ ];
            ExecPaths = [
              workDir
              caches.NUGET_PACKAGES
            ];
            ProtectHome = "tmpfs";
            BindReadOnlyPaths = [ runtime ];
            InaccessiblePaths = [ "-/run/docker.sock" ];
            ExecStartPre = lib.mkAfter [ checkDocker ];
            # Chromium drops capabilities at startup.
            SystemCallFilter = lib.mkAfter [ "capset" ];
          };
        };
        services.${manager} = {
          overrideStrategy = "asDropin";
          serviceConfig = {
            Slice = "githubci.slice";
            IPAddressDeny = privateNetworks;
            InaccessiblePaths = [
              "/home"
              "/root"
              "-/run/docker.sock"
            ];
          };
        };
      };
    };

  shared = {
    nix.settings = {
      trusted-substituters = [ devenvCache ];
      trusted-public-keys = [ "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw=" ];
    };
    virtualisation.docker.rootless = {
      enable = true;
      inherit (config.virtualisation.docker) package;
      daemon.settings = {
        # githubci.slice has no systemd OwnerUID. crun detects the user namespace directly.
        default-runtime = "crun";
        runtimes.crun.path = lib.getExe pkgs.crun;
        exec-opts = [ "native.cgroupdriver=systemd" ];
        # The runner network policy blocks the LAN resolver used by the host.
        dns = [
          "1.1.1.1"
          "9.9.9.9"
        ];
      };
    };
    # The | prefix allows any one worker account to start its user daemon.
    systemd.user.services.docker.unitConfig.ConditionUser = lib.mkForce (map (w: "|${w.user}") workers);
    systemd.slices.githubci = {
      description = "Shared budget for GitHub Actions runners";
      sliceConfig = {
        CPUQuota = "800%";
        CPUWeight = 20;
        IOWeight = 20;
        MemoryHigh = "12G";
        MemoryMax = "14G";
        MemorySwapMax = "512M";
        TasksMax = 2048;
      };
    };
  };
in
assert lib.assertMsg (lib.allUnique (map (w: w.uid) workers)) "GitHub runner UID ranges overlap";
assert lib.assertMsg (lib.allUnique (map (w: w.id) workers)) "GitHub runner names overlap";
lib.mkMerge (lib.optional (workers != [ ]) shared ++ map workerConfig workers)
