{ self, ... }:
{
  imports = [
    self.inputs.home-manager.nixosModules.home-manager
  ];

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "bak";
    extraSpecialArgs = { inherit (self) inputs; };
    users.hieronim = import ./home.nix;
  };
}
