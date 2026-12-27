{
  config,
  lib,
  pkgs,
  ...
}:
let
  profileNames = {
    radarr = "Legion Movies 1080p";
    sonarr = "Legion TV 1080p";
    sonarr-anime = "Legion Anime 1080p";
  };
  mkProfile = name: {
    inherit name;
    min_format_score = 0;
    min_upgrade_format_score = 1;
    reset_unmatched_scores = {
      enabled = true;
      except_patterns = [ "^\\[Legion\\]" ];
    };
    upgrade = {
      allowed = true;
      until_quality = "1080p";
      until_score = 0;
    };
    qualities =
      map
        (resolution: {
          name = "${resolution}p";
          qualities = map (source: "${source}-${resolution}p") [
            "Bluray"
            "WEBDL"
            "WEBRip"
            "HDTV"
          ];
        })
        [
          "1080"
          "720"
        ];
  };
  recyclarrProfile = name: {
    # Keep old profiles and formats intact; only new requests select these profiles.
    delete_old_custom_formats = lib.mkForce false;
    quality_profiles = lib.mkForce [ (mkProfile profileNames.${name}) ];
  };
  server =
    name:
    let
      app = config.nixflix.${name};
    in
    {
      hostname = app.connectionAddress;
      inherit (app.config) apiKey;
      inherit (app.config.hostConfig) port;
      baseUrl = app.config.hostConfig.urlBase;
      activeDirectory = builtins.head app.mediaDirs;
      activeProfileName = profileNames.${name};
    };
  sonarr =
    name:
    let
      instance = server name;
    in
    instance
    // {
      activeAnimeDirectory = instance.activeDirectory;
      activeAnimeProfileName = instance.activeProfileName;
    };
  instances = lib.mapAttrsToList (
    name: profile:
    let
      app = server name;
    in
    {
      inherit name profile;
      url = "http://${app.hostname}:${toString app.port}${app.baseUrl}/api/v3";
    }
  ) profileNames;
  settings = pkgs.writeText "media-quality.json" (builtins.toJSON instances);
  seerrServices = [
    "seerr-radarr.service"
    "seerr-sonarr.service"
  ];
in
{
  nixflix.recyclarr.config = {
    radarr.radarr = recyclarrProfile "radarr";
    sonarr.sonarr = recyclarrProfile "sonarr";
    sonarr.sonarr_anime = recyclarrProfile "sonarr-anime";
  };

  nixflix.seerr = {
    radarr.Radarr = server "radarr" // {
      isDefault = true;
    };
    sonarr.Sonarr = sonarr "sonarr" // {
      isDefault = true;
    };
    sonarr."Sonarr Anime" = sonarr "sonarr-anime" // {
      animeSeriesType = "anime";
    };
  };

  # Apply local scoring before Seerr selects the profiles created by Recyclarr.
  systemd.services.media-quality = {
    description = "Configure local media-selection preferences";
    wantedBy = [ "multi-user.target" ];
    requires = [ "recyclarr.service" ];
    after = [ "recyclarr.service" ];
    partOf = [ "recyclarr.service" ];
    before = seerrServices;
    requiredBy = seerrServices;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.python3}/bin/python3 ${./configure.py} ${settings}";
      LoadCredential = map (
        name: "${name}:${config.clan.core.vars.generators.${name}.files.api-key.path}"
      ) (builtins.attrNames profileNames);
      UMask = "0077";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      TimeoutStartSec = 180;
    };
  };
}
