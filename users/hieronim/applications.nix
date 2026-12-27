{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  seedFile = import ./seed-file.nix lib;
  equibopSettings = (pkgs.formats.json { }).generate "equibop-settings.json" {
    arRPC = true;
    arRPCProcessScanning = false;
    nativeTitleBar = false;
    staticTitle = true;
    discordBranch = "stable";
    enableSplashScreen = false;
    hardwareAcceleration = true;
    hardwareVideoAcceleration = true;
    minimizeToTray = true;
  };
  spicePkgs = inputs.spicetify-nix.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  discordTheme = "https://vokinn.github.io/kanagawa-discord/dist/kanagawa-wave.theme.css";
in
{
  imports = [
    inputs.spicetify-nix.homeManagerModules.default
    inputs.nix-index-database.homeModules.default
    inputs.pi-config.homeManagerModules.default
  ];

  home = {
    shellAliases.opencode = "opencode2";
    activation.seedEquibop = seedFile "${config.xdg.configHome}/equibop/settings.json" equibopSettings;
    file.".ideavimrc".source = ./files/ideavimrc;

    packages = with pkgs; [
      inputs.nvim.packages.${stdenv.hostPlatform.system}.default
      pavucontrol
      proton-pass
      qbittorrent
      # The Python metadata check expects the distribution name.
      (proton-vpn.overrideAttrs {
        pname = "proton-vpn-gtk-app";
      })
      protonmail-desktop
      libreoffice-stable
      via
      (heroic.override {
        extraPkgs = pkgs: [
          pkgs.gamescope
          pkgs.gamemode
        ];
      })
      prismlauncher
      inputs.opencode-flake.packages.${stdenv.hostPlatform.system}.default
      (import inputs.creamlinux-installer { inherit pkgs; })
    ];
  };

  programs = {
    nix-index-database.comma.enable = true;

    chromium.enable = true;

    equibop = {
      enable = true;
      equicord.settings = {
        autoUpdate = false;
        autoUpdateNotification = false;
        notifyAboutUpdates = false;
        useQuickCss = true;
        enableOnlineThemes = true;
        themeLinks = [ discordTheme ];
        enabledThemeLinks = [ discordTheme ];
        plugins = {
          ClearURLs.enabled = true;
          FixYoutubeEmbeds.enabled = true;
        };
      };
    };

    obs-studio = {
      enable = true;
      plugins = [ pkgs.obs-studio-plugins.obs-backgroundremoval ];
    };

    spicetify = {
      enable = true;
      enabledExtensions = with spicePkgs.extensions; [
        adblock
        shuffle
      ];
      enabledCustomApps = with spicePkgs.apps; [
        newReleases
        ncsVisualizer
      ];
      enabledSnippets = [ spicePkgs.snippets.pointer ];
      theme = spicePkgs.themes.sleek;
      colorScheme = "BladeRunner";
    };
  };

  xdg.mimeApps.defaultApplications = {
    "x-scheme-handler/mailto" = [ "proton-mail.desktop" ];
    "x-scheme-handler/spotify" = [ "spotify.desktop" ];
    "x-scheme-handler/discord" = [ "equibop.desktop" ];
  };

  xdg.configFile."gamescope/scripts/gamescope-explicit-sync-off.lua" = {
    force = true;
    source = ./files/gamescope-explicit-sync-off.lua;
  };
}
