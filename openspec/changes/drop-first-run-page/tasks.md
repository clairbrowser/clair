# Tasks

## 1. Engine

- [ ] 1.1 Replace `engine/patches/clair/first-run-page.patch` with `no-first-run-page.patch` in `engine/patches/series` (design D1). Verify by the patch applying without fuzz in the patch check and the engine building in `engine.yml`.

## 2. Checks and release notes

- [ ] 2.1 Change the runtime suite's first run page test: with `--force-first-run`, no tab opens at `chrome://ungoogled-first-run`, and navigating there fails. Verify by the suite passing in `quality.yml`.
- [ ] 2.2 Name the new patch in `scripts/package/verify-app.sh`'s comment on other browsers' folders. Verify by reading it.
- [ ] 2.3 Add a Changie fragment (`changie new`). Verify that `.changes/unreleased/` holds it.
- [ ] 2.4 Run CI and `quality.yml` on the last push, with the engine for its key published. Verify that both pass.

## Workflow follow-up

- After the implementation PR merges, one docs-only PR ticks the tasks the last checks verified, syncs the delta specs and archives the change.
