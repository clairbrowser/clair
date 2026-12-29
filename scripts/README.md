# Scripts

Tooling for the product: the engine, packaging, releases and local development. Scripts for how the CI itself works are in [`.github/scripts/`](../.github/scripts/).

## How to determine where a script should live

Ask one question: is the script about how the CI itself works, or about the product, with CI merely being what runs it?

- **About how the CI works** (which jobs of the merge gate a change runs, what the gate counts as a pass, preparing or checking a runner): [`.github/scripts/`](../.github/scripts/).
- **About the product** (computing the engine key, packaging the app, publishing a release): here, even when only a workflow runs it.

Then, inside either folder:

- Put the script in a group's folder when it belongs with the scripts there. Leave it at the top level when it doesn't: a folder for one script helps nobody.
- Its test, `<name>.test.sh`, sits beside it.
- A helper that only one Claude skill uses lives in that skill's folder.
- A script in `.github/scripts/` may call one here. A script here never calls one in `.github/scripts/`.
- Add the script to its folder's `README.md`.

## Groups

| Folder                 | Purpose                                                                  |
| ---------------------- | ------------------------------------------------------------------------ |
| [`engine/`](engine/)   | the engine as a build product: its key, its published builds, its updates |
| [`package/`](package/) | what `package.sh` needs, and the checks on what it makes                  |
| [`release/`](release/) | the steps of a release, from the version number to the appcast            |
| [`assets/`](assets/)   | rendering the committed artwork from its SVG sources                      |

## Scripts at the top level

| Script                       | Purpose                                                                                                                                               |
| ---------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| `run-local.sh`               | Packages the checkout's `ClairUI` against the published engine for its key and launches it with a throwaway profile. See [`docs/building.md`](../docs/building.md).           |
| `clean-code-sign-clones.sh`  | Deletes the code-sign clones Chromium leaves behind for a bundle ID. `run-local.sh`, the engine smoke test and the probe tooling call it.              |
| `check-localization.sh`      | Checks that `ClairUI`'s text stays translatable. Run it after changing a string; the merge gate runs it too. See "Localization" in [`docs/native-window.md`](../docs/native-window.md). |
| `self-hosted-runner.sh`      | Sets up, checks and removes the self-hosted Mac runner's account and service. Run by hand on that Mac. See [`docs/runner.md`](../docs/runner.md).                          |
| `update-bundled-lists.sh`    | Refreshes the filter lists, the list of tracking parameters and uBlock Origin's resources that ship in the app, in `native/ContentBlocking/`. [`.github/workflows/bundled-lists.yml`](../.github/workflows/bundled-lists.yml) runs it, and it can be run by hand; `ublock-resources.mjs` converts the resources. See [`docs/content-blocking.md`](../docs/content-blocking.md#refreshing-what-ships-in-the-app). |
| `bundled-lists-pr.sh`        | Keeps one pull request open with those files while uBlock Origin's resources or the tracking parameters are newer than the ones in the repository. [`.github/workflows/bundled-lists.yml`](../.github/workflows/bundled-lists.yml) runs it. |
| `make-test-appcast.sh`       | Adds a release to a local test appcast, signed with the test-only key. The runtime suite uses it. See [`docs/updates.md`](../docs/updates.md).                              |

## Tests

Each `<name>.test.sh` runs by itself, from any folder: `./scripts/run-local.test.sh`. The merge gate runs all of them ([`.github/workflows/ci.yml`](../.github/workflows/ci.yml)).
