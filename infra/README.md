# Infrastructure

Services outside GitHub that the project runs, kept as code. Each folder is one service, deployed by hand from the development Mac: merging a change here deploys nothing.

| Folder | Service | What it does |
| --- | --- | --- |
| [`nightly-quality`](nightly-quality) | Cloudflare Worker `clair-nightly-quality` | Starts the quality checks (`quality.yml`) on `main` every night |

## nightly-quality

A Cloudflare Worker with a Cron Trigger and no URL. At 07:00 UTC it asks GitHub to start `quality.yml` on `main` with `report_issue` set, as `gh workflow run quality.yml -f report_issue=true` would. GitHub's own schedule started this repository's runs 5.5 to 11 hours late, so the clock is here instead ([Testing](../docs/testing.md#why-it-is-arranged-this-way)).

| File | Holds |
| --- | --- |
| `src/index.js` | The Worker: one request to GitHub |
| `cloudflare.config.ts` | Its name, its schedule and the secret it needs |
| `package.json`, `pnpm-lock.yaml`, `pnpm-workspace.yaml`, `vite.config.ts` | What the `cf` CLI needs to build it: `cf` itself and Cloudflare's Vite plugin, as development dependencies |

It runs on Cloudflare's free plan, which allows five Cron Triggers an account.

### Set up

Once on a machine:

1. Install Node.js, pnpm and Cloudflare's CLI, `cf` ([Install `cf`](https://developers.cloudflare.com/cf/get-started/)).
2. Install the project's packages: `cd infra/nightly-quality && pnpm install --frozen-lockfile`. They go in `node_modules/`, which git ignores.
3. Sign in to the Cloudflare account that owns the Worker: `cf login`. It opens a browser.

Once for the Worker, and again when the token expires:

1. On GitHub, create a fine-grained personal access token (Settings > Developer settings > Personal access tokens > Fine-grained tokens): resource owner `clairbrowser`, only the repository `clairbrowser/clair`, and the repository permission **Actions: Read and write**. Nothing else. Note its expiry date: the night's run stops when it expires.
2. Copy the token, then store it as the Worker's secret. Reading it from the clipboard keeps it out of the shell's history:

   ```sh
   cf workers secrets update GITHUB_TOKEN --worker clair-nightly-quality --text "$(pbpaste)"
   ```

Deploy the Worker once before setting its secret. Until the secret is set, a night's invocation fails with GitHub's 401 and starts nothing.

### Deploy

```sh
cd infra/nightly-quality
cf deploy --dry-run   # builds and checks, uploads nothing
cf deploy
```

Deploy after every change to this folder has merged. A new or changed Cron Trigger can take up to 15 minutes to reach Cloudflare's network, and a run due before then is missed.

To change the time, edit the `schedule` in `cloudflare.config.ts`, which is in UTC, and the time in [Testing](../docs/testing.md#why-it-is-arranged-this-way), then deploy.

### Check that it works

- The morning after, the newest run should be the night's: `gh run list --workflow quality.yml --branch main --limit 3`.
- The Worker's own log shows each night's invocation and GitHub's answer when it refused: the Worker's page in the Cloudflare dashboard, under Observability, or live with `cf observability tail --worker clair-nightly-quality`.
- A night with no run means the Worker failed or wasn't invoked. The usual cause is an expired token: GitHub answers 401, and the log says so.

Don't start the Worker by hand to test it: that starts the quality checks, which hold three hosted Macs for half an hour.

### Remove

```sh
cf workers delete clair-nightly-quality
```

That deletes the Worker with its Cron Trigger and its secret, and the nightly run stops. Then delete the token on GitHub. To have nightly runs again without the Worker, give `quality.yml` a `schedule` trigger, and have its `report` job and `retry-quality.yml` accept the `schedule` event.
