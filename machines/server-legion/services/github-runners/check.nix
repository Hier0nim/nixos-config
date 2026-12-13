{ pkgs, config }:
let
  inherit (pkgs) lib;
  budget = config.systemd.slices.githubci.sliceConfig;
  registrationIsIsolated =
    name: runner:
    let
      unit = config.systemd.services."github-runner-${name}";
      service = unit.serviceConfig;
    in
    runner.enable
    && runner.count == 1
    && runner.noDefaultLabels
    && runner.extraLabels == [ "${name}-legion" ]
    && runner.workDir == "/var/cache/private/github-runner-${name}"
    && runner.extraEnvironment.DEVENV_CLI_CACHE == "${runner.workDir}-devenv"
    &&
      service.CacheDirectory == [
        "github-runner-${name}"
        "github-runner-${name}-devenv"
      ]
    && service.BindPaths == [ ]
    && service.ExecPaths == [ runner.workDir ]
    && service.Slice == "githubci.slice"
    && service.DynamicUser
    && service.NoNewPrivileges
    && service.ProtectSystem == "strict"
    && unit.unitConfig.ConditionPathExists == runner.tokenFile
    && lib.elem pkgs.devenv runner.extraPackages;
in
assert budget.CPUQuota == "400%";
assert budget.MemoryMax == "6G";
assert budget.MemorySwapMax == "512M";
assert config.services.github-runners.plansafe.url == "https://github.com/Hackyeah2026/PlanSafe";
assert lib.all lib.id (lib.mapAttrsToList registrationIsIsolated config.services.github-runners);
pkgs.runCommand "legion-github-runners" { } ''touch "$out"''
