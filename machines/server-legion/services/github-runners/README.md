# GitHub Actions on Legion

Each repository has one pool. Any worker in the pool can run any job for
that repository, including deployment. Use this only for trusted repositories:
code from a pull request can affect later jobs on the same worker.

## Add a pool

Add an entry to `runners.nix` and use `runs-on: notes-legion` in the workflow:

```nix
notes = {
  url = "https://github.com/owner/notes";
  count = 2;
  firstUid = 1020;
};
```

Reserve consecutive unused UIDs starting at `firstUid`. Keep that value stable.
Each worker gets a private account, workspace, caches and rootless Docker daemon.
For jobs that listen on fixed ports, use the zero-based worker index in
`environment` as in the PlanSafe pool.

## Resize a pool

Change `count`. Existing workers keep their names and registrations. For
example, increasing `plansafe.count` from 2 to 3 adds `plansafe-3`.
Before reducing the count, drain and unregister the workers being removed.

All pools share 8 CPUs and a 14 GiB memory limit. More workers let more jobs
run concurrently without increasing that budget.

## Register workers

1. In the repository's GitHub settings, open Actions > Runners > New
   self-hosted runner and choose Linux x64. Get a fresh token for each new
   worker. The first worker uses the pool name, followed by `-2`, `-3`, etc.
2. From the `nixos-config` root, run this for each new worker, replacing
   `notes` with the worker name:

   ```sh
   CLAN_NO_COMMIT=1 nix develop --command clan vars generate server-legion \
     --generator github-runner-notes
   ```

3. Commit the configuration and encrypted files. Deploy within an hour:

   ```sh
   nix develop --command clan machines update server-legion
   ```

4. Check that the workers appear as idle in GitHub. Run concurrent jobs to
   confirm that they use different workers.

For PlanSafe, `PLANSAFE_LEGION_ENABLED=true` sends checks and deployments
on `main` to the pool. Pull requests run on GitHub-hosted workers.
Set it to `false` to use GitHub-hosted runners.
