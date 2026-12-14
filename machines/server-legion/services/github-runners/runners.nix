{
  plansafe = {
    url = "https://github.com/Hackyeah2026/PlanSafe";
    count = 2;
    firstUid = 1005;

    # Workers share the host loopback interface.
    environment = index: {
      PLANSAFE_RUNNER_RELEASES = "1";
      PLANSAFE_E2E_APP_PORT = toString (55171 + index);
      PLANSAFE_E2E_API_PORT = toString (55492 + index);
    };
  };
}
