# The nightly quality checks' clock

The Cloudflare Worker `clair-nightly-quality`, with a Cron Trigger and no URL. It is deployed by hand from the development Mac: merging a change here deploys nothing.

At 07:00 UTC it asks GitHub to start `quality.yml` on `main` with `report_issue` set, as `gh workflow run quality.yml -f report_issue=true` would.

| File | Holds |
| --- | --- |
| `src/index.js` | The Worker: it signs in to GitHub as the App and starts the workflow |
| `cloudflare.config.ts` | Its name, its schedule and the secrets it needs |
| `package.json`, `pnpm-lock.yaml`, `pnpm-workspace.yaml`, `vite.config.ts` | What the `cf` CLI needs to build it: `cf` itself and Cloudflare's Vite plugin, as development dependencies |

`vite-plus` builds only with the exact version of `@voidzero-dev/vite-plus-core` it asks for (`npm view vite-plus@<version> dependencies.vite`). Dependabot updates `vite-plus` alone, so on its pull request move the core's version by hand, in both `package.json` and `pnpm-workspace.yaml`, and run `pnpm install`. The merge gate's `Worker build` job fails until they match.

It runs on Cloudflare's free plan, which allows five Cron Triggers an account.

## Why

GitHub's own schedule (`on: schedule` in a workflow) started this repository's runs 5.5 to 11 hours late. That put the night's run in the working day, when a hosted Mac is hardest to get. Cloudflare's Cron Trigger starts on time, so the clock is here instead. [Testing](../../docs/testing.md#why-it-is-arranged-this-way) says why the run is at night at all.

## Set up

Once on a machine:

1. Install Node.js, pnpm and Cloudflare's CLI, `cf` ([Install `cf`](https://developers.cloudflare.com/cf/get-started/)).
2. Install the project's packages: `cd infra/nightly-quality && pnpm install --frozen-lockfile`. They go in `node_modules/`, which git ignores.
3. Sign in to the Cloudflare account that owns the Worker: `cf login`. It opens a browser.

Once for the Worker, the GitHub App it acts as. An App belongs to the organization, not to a person, and its key doesn't expire:

1. On GitHub, open the `clairbrowser` organization's Settings > Developer settings > GitHub Apps > New GitHub App. Name it, give any homepage URL, and turn **Webhook > Active** off. Under Repository permissions set **Actions: Read and write** and nothing else. Leave "Only on this account" selected, and create it.
2. On the App's page, note its **Client ID**, then under Private keys click **Generate a private key**. A `.pem` file downloads.
3. Open **Install App**, install it on `clairbrowser`, and choose "Only select repositories" with `clair` alone.
4. Deploy the Worker for the first time with its two secrets: `cf deploy` refuses a new Worker whose secrets aren't set. The key is converted on the way in, because GitHub hands it out as PKCS#1 and the Worker reads PKCS#8, and the file that holds both is deleted straight after:

   ```sh
   cd infra/nightly-quality
   secrets="$(mktemp)"
   jq -n --arg id "<client ID>" \
     --arg key "$(openssl pkcs8 -topk8 -nocrypt -in ~/Downloads/<name>.private-key.pem)" \
     '{NIGHTLY_QUALITY_APP_CLIENT_ID: $id, NIGHTLY_QUALITY_APP_PRIVATE_KEY: $key}' > "$secrets"
   cf deploy --secrets-file "$secrets"
   rm "$secrets"
   ```

5. Delete the downloaded `.pem` file.

Later deploys keep the secrets. To replace one, such as a new key after the old one was lost or leaked (generate it on the App's page and delete the old one there):

```sh
cf workers secrets update NIGHTLY_QUALITY_APP_PRIVATE_KEY --worker clair-nightly-quality --type secret_text \
  --text "$(openssl pkcs8 -topk8 -nocrypt -in ~/Downloads/<name>.private-key.pem)"
```

## Deploy

```sh
cd infra/nightly-quality
cf deploy --dry-run   # builds and checks, uploads nothing
cf deploy
```

Deploy after every change to this folder has merged. A new or changed Cron Trigger can take up to 15 minutes to reach Cloudflare's network, and a run due before then is missed.

To change the time, edit the `schedule` in `cloudflare.config.ts`, which is in UTC, and the time in [Testing](../../docs/testing.md#why-it-is-arranged-this-way), then deploy.

## Check that it works

- The morning after, the newest run should be the night's: `gh run list --workflow quality.yml --branch main --limit 3`.
- The Worker's own log shows each night's invocation and GitHub's answer when it refused: the Worker's page in the Cloudflare dashboard, under Observability, or live with `cf observability tail --worker clair-nightly-quality`.
- A night with no run means the Worker failed or wasn't invoked. The log has GitHub's answer: a 401 means the client ID or the key is wrong, and a 404 that the App isn't installed on the repository.

Don't start the Worker by hand to test it: that starts the quality checks, which hold three hosted Macs for half an hour.

## Remove

```sh
cf workers delete clair-nightly-quality
```

That deletes the Worker with its Cron Trigger and its secrets, and the nightly run stops. Then delete the App on GitHub. To have nightly runs again without the Worker, give `quality.yml` a `schedule` trigger, and have its `report` job and `retry-quality.yml` accept the `schedule` event.
