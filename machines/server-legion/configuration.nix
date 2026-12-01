{
  self,
  pkgs,
  lib,
  ...
}:
{
  imports = [
    ../../modules/nixos/common.nix
    ../../users/hieronim
    ./hardware.nix
    ./fans.nix
    ./storage.nix
    ./services
  ];

  nix.settings.trusted-users = lib.mkOverride 40 [
    "root"
    "hieronim"
  ];

  nixpkgs.config.allowUnfree = true;
  nix.registry.nixpkgs.flake = self.inputs.nixpkgs;

  networking = {
    hostName = "server-legion";
    networkmanager.enable = true;
    networkmanager.wifi.powersave = false;
  };

  virtualisation.docker.package = pkgs.docker_29;

  users = {
    mutableUsers = false;
    users.hieronim = {
      isNormalUser = true;
      uid = 1000;
      home = "/home/hieronim";
      shell = pkgs.zsh;
      extraGroups = [ "wheel" ];
      # Keep the user manager running so the Home Manager expiry timer runs
      # without an interactive login.
      linger = true;
    };
    users.root.shell = pkgs.zsh;
  };

  programs = {
    zsh.enable = true;
    neovim = {
      enable = true;
      defaultEditor = true;
    };
  };

  services = {
    open-design.enable = true;
    openssh = {
      enable = true;
      openFirewall = true;
      settings = {
        PermitRootLogin = "prohibit-password";
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
      };
    };
    logind.settings.Login = {
      HandleLidSwitch = "ignore";
      HandleLidSwitchExternalPower = "ignore";
      HandleLidSwitchDocked = "ignore";
    };
  };

  environment.systemPackages = with pkgs; [
    btrfs-progs
    cifs-utils
    hdparm
    lm_sensors
    smartmontools
    nvme-cli
    usbutils
    pciutils
    ghostty.terminfo
  ];

  # The broken nvidia-smi left tens of thousands of dumps; nothing here needs them.
  systemd.coredump.settings.Coredump.Storage = "none";

  system.stateVersion = "25.05";
}
