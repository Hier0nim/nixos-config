{ pkgs }:
{
  plansafe = {
    url = "https://github.com/Hackyeah2026/PlanSafe";
    extraPackages = [ pkgs.chromium ];
    extraEnvironment.DOTNET_PROCESSOR_COUNT = "4";
  };
}
