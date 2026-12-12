{ lib, pkgs, ... }:
{
  environment.systemPackages = [ pkgs.dix ];

  time.timeZone = "Europe/Warsaw";
  i18n = {
    defaultLocale = "en_US.UTF-8";
    extraLocaleSettings.LC_ALL = "en_US.UTF-8";
  };

  networking.firewall.enable = true;

  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      auto-optimise-store = true;
      trusted-users = lib.mkForce [ "root" ];
    };

    # Expire system generations before collecting, otherwise GC frees almost
    # nothing. Home Manager generations are expired per user.
    gc = {
      automatic = true;
      dates = "daily";
      randomizedDelaySec = "1h";
      options = "--delete-older-than 7d";
    };
  };
}
