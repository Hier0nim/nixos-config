{
  config,
  lib,
  ...
}:
let
  vpnServices = [
    "sonarr"
    "sonarr-anime"
    "radarr"
    "prowlarr"
    "qbittorrent"
    "sabnzbd"
    "flaresolverr"
  ];
  vpnUnits = map (name: "${name}.service") (
    lib.filter (name: config.systemd.services.${name}.vpnConfinement.enable) vpnServices
  );
in
{
  systemd.services =
    lib.genAttrs vpnServices (_: {
      # resolved replaces its stub atomically; keep the VPN bind's parent private.
      serviceConfig.TemporaryFileSystem = [ "/run/systemd/resolve:ro" ];
    })
    // {
      wg = {
        # WG setup needs the host stub target and DNS for its endpoint.
        wants = [ "systemd-resolved.service" ];
        after = [ "systemd-resolved.service" ];

        # WiFi can appear after a switch. Retry forever, but cap the backoff so
        # a missing network does not turn into a tight restart loop.
        startLimitIntervalSec = 0;
        serviceConfig = {
          Restart = "on-failure";
          RestartSec = "10s";
          RestartSteps = 4;
          RestartMaxDelaySec = "2min";
        };

        # BindsTo consumers are skipped while wg is down; start them again after
        # every successful wg start.
        postStart = lib.optionalString (vpnUnits != [ ]) ''
          ${config.systemd.package}/bin/systemctl --no-block start ${lib.escapeShellArgs vpnUnits} || true
        '';
      };
    };
}
