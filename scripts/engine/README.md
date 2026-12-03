# Engine scripts

The engine is the patched Chromium that `engine.yml` builds and publishes to `clairbrowser/engine` as `chromium-engine-<key>`. These scripts work out which engine a commit needs, find and fetch it, check it, and keep it up to date. See `docs/building.md`.

| Script                  | Purpose                                                                                                                                     | Run by                                                        |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- |
| `engine-key.sh`         | Prints the engine key: a hash of every engine input. `--manifest` lists the inputs, to explain a changed key. It is an engine input itself. | the workflows, `run-local.sh`, `prune-engines.sh`, by hand    |
| `engine-published.sh`   | Says whether the engine for a key is published.                                                                                             | `ci.yml`, `engine.yml`, `quality.yml`, `release.yml`          |
| `download-engine.sh`    | Downloads the engine for a key and checks it against its SHA-256.                                                                           | `quality.yml`, `release.yml`                                  |
| `macos-sdk.sh`          | Finds the macOS SDK the engine builds with: the newest installed one of the major version in `engine/macos-sdk-major`.                      | `engine.yml`, the runner check                                |
| `smoke-test.sh`         | Launches a built engine, loads a page and checks where its profile goes.                                                                    | `engine.yml`                                                  |
| `prune-engines.sh`      | Deletes old engine releases, keeping the newest and those `main` or an open pull request needs.                                             | `prune.yml` in `clairbrowser/engine`                          |
| `engine-update.sh`      | Keeps one pull request open, from the branch `engine-update`, that moves the ungoogled-chromium pin to the newest tag.                      | `engine-update.yml`                                           |
| `order-key.test.sh`     | Tests the engine's sort keys (`clair_order_key.mm`) by compiling them with the system's clang. It has no script of its own.                 | the merge gate                                                |

Moving or changing `engine-key.sh` changes the engine key, so the engine has to be built again. `prune.yml` in `clairbrowser/engine` names `prune-engines.sh` by its path here.
