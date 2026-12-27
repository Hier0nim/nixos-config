{
  self,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    self.inputs.luciole.nixosModules.default
    self.inputs.umbriel.nixosModules.default
    self.inputs.noctalia.nixosModules.default
    self.inputs.noctalia-greeter.nixosModules.default
  ];

  security.rtkit.enable = true;

  home-manager.users.hieronim.programs.chromium = {
    commandLineArgs = [
      "--enable-features=Vulkan"
      "--use-angle=vulkan"
    ];
    # ANGLE otherwise prefers the RTX even without PRIME offload.
    package = pkgs.chromium.overrideAttrs (old: {
      buildCommand = old.buildCommand + ''
        wrapProgram "$out/bin/chromium" --run '
          if [[ ''${__NV_PRIME_RENDER_OFFLOAD:-0} == 1 ]]; then
            export VK_LOADER_DRIVERS_SELECT="nvidia*"
          else
            export VK_LOADER_DRIVERS_SELECT="radeon*"
          fi'
      '';
    });
  };

  programs = {
    luciole.enable = true;
    umbriel.enable = true;
    noctalia = {
      enable = true;
      recommendedServices.enable = true;
      systemd = {
        enable = true;
        target = "umbriel-session.target";
      };
    };
    dconf.enable = true;
    seahorse.enable = true;
    rog-control-center.enable = true;
    steam = {
      enable = true;
      gamescopeSession.enable = false;
      remotePlay.openFirewall = false;
      dedicatedServer.openFirewall = false;
    };
    gamescope = {
      enable = true;
      capSysNice = true;
    };
    gamemode.enable = true;
  };

  services = {
    pipewire = {
      enable = true;
      alsa = {
        enable = true;
        support32Bit = true;
      };
      pulse.enable = true;
    };
    printing.enable = true;
    gvfs.enable = true;
    udisks2.enable = true;
    gnome = {
      gnome-keyring.enable = true;
      localsearch.enable = true;
      tinysparql.enable = true;
    };
    samba-wsdd = {
      enable = true;
      discovery = true;
    };
    displayManager.noctalia-greeter = {
      enable = true;
      settings = {
        session.default = "Umbriel";
        user.default = "hieronim";
        cursor = {
          theme = "Bibata-Modern-Classic";
          size = 24;
          path = pkgs.bibata-cursors;
        };
      };
    };
  };

  # Umbriel generates a portals.conf with only a default backend list, so
  # name Luciole's FileChooser backend explicitly.
  xdg.portal.config.umbriel."org.freedesktop.impl.portal.FileChooser" = [
    "luciole"
    "gtk"
  ];

  # Noctalia's Before=graphical-session.target conflicts with Umbriel's startup order.
  systemd.user.services.noctalia.before = lib.mkForce [ ];

  systemd.user.services.rog-control-center = {
    description = "rog-control-center";
    after = [ "umbriel-session.target" ];
    partOf = [ "umbriel-session.target" ];
    wantedBy = [ "umbriel-session.target" ];
    unitConfig.ConditionEnvironment = "WAYLAND_DISPLAY";
    serviceConfig = {
      Type = "simple";
      ExecStartPre = "${lib.getExe' pkgs.glib.bin "gdbus"} wait --session --timeout 60 org.kde.StatusNotifierWatcher";
      ExecStart = "${lib.getExe' pkgs.asusctl "rog-control-center"} --autostart --background";
      Restart = "no";
      TimeoutStartSec = 65;
      TimeoutStopSec = 10;
    };
  };

  environment.systemPackages = [ pkgs.mangohud ];

  fonts = {
    enableDefaultPackages = true;
    packages = with pkgs; [
      nerd-fonts.jetbrains-mono
      inter
      source-serif
      noto-fonts
    ];
    fontconfig.defaultFonts = {
      monospace = [ "JetBrainsMono Nerd Font Mono" ];
      sansSerif = [
        "Inter"
        "Noto Sans"
      ];
      serif = [
        "Source Serif 4"
        "Noto Serif"
      ];
      emoji = [ "Noto Color Emoji" ];
    };
  };
}
