# GitHub Actions on Legion

Use only trusted private repositories. Any workflow in a registered repo can
run commands on Legion. Labels do not restrict access.

## Enable PlanSafe

1. In GitHub, open PlanSafe > Settings > Actions > Runners > New self-hosted
   runner. Choose Linux x64 and copy the registration token.
2. From `~/Projects/nixos-config`, run this and paste the token when prompted:

   ```sh
   CLAN_NO_COMMIT=1 nix develop --command clan vars generate server-legion \
     --generator github-runner-plansafe --no-regenerate
   ```

3. Commit the configuration and encrypted files. Deploy within an hour:

   ```sh
   nix develop --command clan machines update server-legion
   ```

4. Once GitHub shows `server-legion-plansafe` as idle, set the repository
   variable `PLANSAFE_LEGION_ENABLED=true`. Run CI on `main` in `verify` mode.
   Clear the variable to send new runs back to GitHub.

## Add another repository

Add `notes.url = "https://github.com/owner/notes";` to `runners.nix`.
Repeat steps 1-3 with `github-runner-notes`. Use `runs-on: notes-legion`
in the workflow. Nix and devenv are already available.

All runners share 4 CPUs and 6 GiB of RAM. Nix daemon builds run outside
these limits.
