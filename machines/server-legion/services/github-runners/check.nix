{
  pkgs,
  config,
  devenv,
}:
let
  inherit (pkgs) lib;
  pools = import ./runners.nix;
  runners = config.services.github-runners;
  workers = lib.attrValues runners;
  listener = name: config.systemd.services."github-runner-${name}";
  docker = config.virtualisation.docker.rootless;

  checkPool =
    name: pool:
    let
      members = lib.filter (r: r.extraLabels == [ "${name}-legion" ]) workers;
    in
    assert lib.length members == pool.count;
    lib.all (r: r.url == pool.url && r.extraPackages == runners.${name}.extraPackages) members;

  checkWorker =
    name: runner:
    let
      unit = listener name;
      service = unit.serviceConfig;
      account = config.users.users.${runner.user};
      runtime = "/run/user/${toString account.uid}";
      manager = "user@${toString account.uid}";
      containers = config.systemd.services.${manager}.serviceConfig;
      env = runner.extraEnvironment;
    in
    assert runner.enable && runner.noDefaultLabels && runner.tokenType == "registration";
    assert unit.unitConfig.ConditionPathExists == runner.tokenFile;
    assert unit.environment.HOME == runner.workDir;
    assert service.User == account.name && !service.DynamicUser;
    assert account.isSystemUser && account.linger && account.autoSubUidGidRange;
    assert account.homeMode == "0700" && account.extraGroups == [ ];
    assert !(lib.elem account.name config.users.groups.docker.members);
    assert !(lib.elem account.name config.users.groups.wheel.members);
    assert !(lib.elem account.name config.nix.settings.trusted-users);
    assert lib.elem account.name config.services.openssh.settings.DenyUsers;
    assert service.PrivateUsers && service.NoNewPrivileges && service.ProtectSystem == "strict";
    assert service.ProtectHome == "tmpfs" && service.BindReadOnlyPaths == [ runtime ];
    assert service.CacheDirectoryMode == "0700" && service.StateDirectoryMode == "0700";
    assert !(lib.elem (baseNameOf runner.workDir) service.CacheDirectory);
    assert service.ReadWritePaths == [ runner.workDir ];
    assert lib.elem "d ${runner.workDir} 0700 ${account.name} ${account.group} - -"
      config.systemd.tmpfiles.rules;
    assert service.RuntimeDirectoryMode == "0700" && service.LogsDirectoryMode == "0700";
    assert service.BindPaths == [ ] && service.CapabilityBoundingSet == [ "" ];
    assert lib.elem "capset" service.SystemCallFilter;
    assert lib.elem runner.workDir service.ExecPaths && lib.elem env.NUGET_PACKAGES service.ExecPaths;
    assert lib.elem "${manager}.service" unit.requires && lib.elem "${manager}.service" unit.after;
    assert env.DOCKER_HOST == "unix://${runtime}/docker.sock";
    assert service.Slice == "githubci.slice" && containers.Slice == service.Slice;
    assert containers.IPAddressDeny == service.IPAddressDeny;
    assert lib.elem "-/run/docker.sock" service.InaccessiblePaths;
    assert lib.elem "-/run/docker.sock" containers.InaccessiblePaths;
    lib.all (pkg: lib.elem pkg runner.extraPackages) [
      docker.package
      pkgs.chromium
      devenv
      pkgs.gh
      pkgs.openssh
      pkgs.nodejs_24
    ];

  plansafe = lib.filter (r: r.extraLabels == [ "plansafe-legion" ]) workers;
  ports = lib.concatMap (
    r: with r.extraEnvironment; [
      PLANSAFE_E2E_APP_PORT
      PLANSAFE_E2E_API_PORT
    ]
  ) plansafe;
in
assert lib.all lib.id (lib.mapAttrsToList checkPool pools);
assert lib.all lib.id (lib.mapAttrsToList checkWorker runners);
assert lib.allUnique (map (r: r.tokenFile) workers);
assert lib.allUnique (map (r: r.extraEnvironment.DOCKER_HOST) workers);
assert lib.allUnique (map (r: r.workDir) workers);
assert lib.allUnique (
  lib.concatMap (name: (listener name).serviceConfig.CacheDirectory) (lib.attrNames runners)
);
assert lib.all (r: r.extraEnvironment.PLANSAFE_RUNNER_RELEASES == "1") plansafe;
assert lib.allUnique ports;
assert docker.enable && !docker.setSocketVariable;
assert docker.daemon.settings.default-runtime == "crun";
assert docker.daemon.settings.runtimes.crun.path == lib.getExe pkgs.crun;
assert lib.elem "native.cgroupdriver=systemd" docker.daemon.settings.exec-opts;
assert docker.daemon.settings.dns != [ ];
assert lib.all (ip: !(lib.hasPrefix "192.168." ip)) docker.daemon.settings.dns;
assert
  lib.sort builtins.lessThan config.systemd.user.services.docker.unitConfig.ConditionUser
  == lib.sort builtins.lessThan (map (r: "|${r.user}") workers);
pkgs.runCommand "legion-github-runners" { } ''touch "$out"''
