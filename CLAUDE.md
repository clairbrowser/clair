# Clair

Clair is a macOS web browser in the style of Arc, built on ungoogled-chromium. It targets Apple Silicon only, with macOS 15.6 as the minimum. Its interface is native AppKit/SwiftUI in Crest's style (`pauljoda/Crest`): a Swift framework, `ClairUI`, that Chromium loads at start-up, with WebUI only for Chromium's internal pages. Change 1 uses it only for Sparkle 2 updates, the update menu and the About window. The UX spike (roadmap step 2 in change 1's `proposal.md`) replaces Chromium's window with a native one.

Patch Chromium whenever a change needs it. A patch to an existing Chromium file can conflict on a version bump and then has to be fixed, but that cost is expected and acceptable. Don't work around Chromium to avoid a patch: no duplicating its logic, contorting `ClairUI` or overlay code, or settling for weaker behavior. Prefer the patch whenever it gets the behavior we want with less or cleaner code. Keep each patch small and focused, so it is easy to rebase. New source files go in `engine/overlay/`, and the native interface in `ClairUI`.

## Planning: OpenSpec

The work is planned as OpenSpec changes in `openspec/changes/<name>/`, each with `proposal.md`, `design.md`, `specs/` and `tasks.md`. Change 1, `ship-plain-ungoogled-build`, is archived in `openspec/changes/archive/2026-11-05-ship-plain-ungoogled-build/`: its `proposal.md` holds the product decisions, the roadmap and the MVP feature list, and its `arc-reference/` the Arc behavior references. Its capability specs are in `openspec/specs/`. A change that copies Dia keeps its probed screenshots and measurements in its own `dia-reference/`, indexed by a README, and they move with it when it's archived.

OpenSpec's CLI and its `openspec-*` skills are installed on each machine, not in the repository (see "Development tools" in `docs/building.md`).

When work needs a change, following OpenSpec's own guidance:

- **A change is required for:** new features or behavior; breaking changes (the `ClairHost.h` contract, data formats, identifiers); architecture changes or new patterns; performance work that changes behavior; security changes; anything that takes several steps or touches several systems, such as `ClairUI` and the engine.
- **No change is needed for:** bug fixes that restore specified behavior; typos, formatting and comments; non-breaking dependency updates; configuration and environment changes; tests for existing behavior; documentation fixes. Such work may still correct a spec directly where it was wrong.

- Read the relevant change's proposal, design and specs before implementing anything.
- Mark a task `- [x]` only once its stated verification has passed. For anything that needs a build, that means the CI build passing.
- If implementation contradicts the specs or design, update those artifacts rather than drifting from them silently.

## Building: engine and app

Never fetch Chromium or build it by hand on the development machine; only `engine.yml` builds it. The build is split in two (design D9–D12 of change 1):

- **Engine:** the patched Chromium. `scripts/engine-key.sh` hashes its inputs (ungoogled pin, `build.sh`, everything in `engine/` except the build steps' tests, `native/ClairHost.h`, compiled-in branding) into a key. `engine.yml` builds it only on the self-hosted Mac (label `clair-release`, M1 Pro with 32 GB, internal disk; the runner runs as its own `clair-runner` account, see `docs/runner.md`), when it's started by hand, and publishes the prerelease `chromium-engine-<key>` to the repository `clairbrowser/engine`, which holds only engines and prunes its old ones (see "The engines repository" in `docs/building.md`). `clairbrowser/clair`'s releases and tags are app releases only. The Mac only builds: a GitHub-hosted job publishes, as a GitHub App from the `engine-publish` environment. To read an engine, pass `--repo clairbrowser/engine` to `gh release`. The Mac keeps its workspace, so a patch fix rebuilds incrementally. To rebuild after a fix: push the branch, then `gh workflow run engine.yml -f ref=<branch>`, and read the log. That runs `main`'s `engine.yml` against the branch; when the branch changes `engine.yml` itself, add `--ref <branch>`. Start a branch's engine build, or its quality checks (`gh workflow run quality.yml --ref <branch>`), whenever its work needs one, without asking the owner first. The `engine-update` branch is the exception (see below).
- **App:** `ClairUI`, packaging, signing and Sparkle. It builds in minutes against the prebuilt engine for the current key.
- **Merge gate** (`ci.yml`, required, minutes): the `scripts/*.test.sh` and `engine/steps/*.test.sh` tests, `shellcheck -S warning`, `actionlint`, `openspec validate --all --strict`, the Changie and appcast checks (the `Lint` job, on Linux), `ClairUI`'s build and unit tests, and the engine check. A documentation-only change (`scripts/docs-only.sh`) skips the two macOS jobs. The `Merge gate` job passes only when every other job passed or was skipped on purpose (`scripts/merge-gate.sh`). A PR that changes the engine key also runs the patch check (`./build.sh fetch prepare` on a hosted runner, about 20 minutes) unless its engine is already published, and its engine check fails until that engine is published; `engine.yml` then re-runs it. Never add a macOS job or matrix entry: the organization runs at most 5 hosted macOS jobs at once.
- **Quality checks** (`quality.yml`): run in `main`'s merge queue, called by `ci.yml` for each merge group, and after every push to `main`, which skips the suite when a passed run covers its tree (`scripts/find-quality-pass.sh`). They package the app from the engine and run the runtime suite in `tests/runtime/`. A failure opens a `quality-failure` issue; fix it from there. No release ships with quality checks failing or unfinished. The suite runs as three groups of test classes, one job each (the `matrix` in `quality.yml`). Whenever you read a run's results, compare the three jobs' durations: if the longest and the shortest differ by more than 5 minutes, tell the owner and suggest which test classes to move between groups to bring the longest down.
- **Patch check** (the `Patch check` job in `ci.yml`): runs only when a PR changes the engine key and `chromium-engine-<key>` isn't published in `clairbrowser/engine` yet. No hosted workflow compiles Chromium.
- **Engine update PR:** `engine-update.yml` checks ungoogled-chromium-macos's tags every 6 hours and keeps one draft PR open from the branch `engine-update`, moving the pin to the ungoogled-chromium tag that the newest one pins, with its Changie fragment, as a GitHub App. `engine-update-status.yml` marks it ready when its patch check passes, returns it to draft when it fails, and keeps one comment listing the patches that don't apply or the engine build command. Fix patches by pushing to `engine-update`: each push re-runs the patch check, and the PR turns ready by itself. Never force-push or rebase that branch, and don't start its engine build for the owner; once the owner has, the bot stops moving its pin. See "Updating the engine" in `docs/building.md`.
- The self-hosted Mac never runs pull request jobs, especially not fork PRs. Release secrets live in the `release` environment, and engine builds and quality checks never see them. Never run `.github/scripts/prepare-runner.sh` on the self-hosted runner: it deletes Xcode versions and simulators.
- Every macOS job and the self-hosted Mac use Xcode 27 (hosted runner label `xcode-27`).
- Read job logs with `gh run view --job <id> --log`, or with `gh api --allow-escape-sequences repos/clairbrowser/clair/actions/jobs/<id>/logs`. Fix what they show, then push.

To run the current `ClairUI` against the published engine for the checkout, use `scripts/run-local.sh` (see `docs/building.md`). It launches Clair with a throwaway profile and the mock keychain. The runtime suite (`tests/runtime/run.sh`) may also run locally, but it deletes the current user's Clair data, keychain item and preferences; hosted runners remain the default. The owner prefers few external packages on the development machine: ask before adding one.

### Comparing with Arc and driving the UI

To compare Clair with Arc, or check a UI change by hand, use the probe tooling in `tests/probe/` (see its `README.md`): an XCUITest probe that drives either app (Arc ignores synthetic mouse events), a test copy of Clair with a throwaway profile and the mock keychain, a page server with deliberately slow responses, 60 fps screen recordings, and pixel measurements. Improve the tooling there rather than rebuilding it in a scratchpad.

- Start Clair with `tests/probe/launch-clair.sh`, never another copy: XCUITest attaches to whatever Launch Services knows, and can launch the runner's build with the owner's real profile and keychain.
- The first probe run and the first debugger attach each show a macOS permission prompt on the owner's screen, and the probe needs automation mode once. Ask the owner rather than waiting on a hung run, and never kill an attached `lldb`: that kills the app.
- Write every probe loop and multi-step helper as a `#!/bin/bash` script file and run that, never inline in the agent's shell: it is zsh, which doesn't word-split `$var`, so a loop over `"name x y"` passes one argument and the probe gets a command without coordinates.
- Don't commit the screenshots or recordings.

## Text in ClairUI

Every piece of text `ClairUI` shows is a lookup in its string catalog, `native/ClairUI/Localizable.xcstrings`, with the English as the key, ClairUI's bundle and a comment for translators: `String(localized: "Close Tab", bundle: #bundle, comment: "…")`, or `Text("…", bundle: #bundle, comment: "…")`. A sentence with a count or a name is one lookup with the value interpolated, never joined from pieces, and English's plural forms go in the catalog. Text from the user, a website, an extension or Chromium is shown as it comes, through `Text(verbatim:)` or a plain `String`; a literal with words in it there, or in an AppKit label, button, alert, title, tooltip or placeholder, is Clair's wording and needs a lookup. Find Chromium's menu items by their command tags, never by their titles, which are in Chromium's language. Sync the catalog after changing a string, and `scripts/check-localization.sh` in the merge gate checks all of this. See "Localization" in `docs/native-window.md`.

## Git and PRs

- Use Conventional Commits (`feat:`, `fix:`, `build:`, `ci:`, `docs:`, `chore:`…) for commits and PR titles. The PR title becomes the squash commit message.
- Work on a branch and open a PR. Never push to `main`.
- A user-facing change adds a Changie fragment in the same PR (`changie new`). CI, refactors and docs don't.
- **Every push to a PR that changes the engine key cancels the patch check in progress** and, unless that key's engine is published by then, starts it again, including docs-only pushes, because the check compares the whole PR's key with its base's. To avoid the wait, build the engine first and push docs afterwards. A push never affects an `engine.yml` run, which checks out its branch when it starts.
- Until `main`'s ruleset requires the merge queue, a PR that changes `ClairUI` views the runtime suite drives also runs the quality checks on its branch before merging (`gh workflow run quality.yml --ref <branch>`): a view hidden in #92 left the accessibility tree and broke `main`'s suite. Start them together with CI on the last push, with every note in that push, and don't push again while checks run, since every push re-runs CI. Once the queue is required, it runs them on the merged commit, and a branch run is only for early signal.
- Never merge a PR whose checks haven't passed (CI, plus Build and quality when they ran).
- When merging a PR, use `gh pr merge --squash --delete-branch`, then switch to `main` and pull.
- After an OpenSpec change's implementation PR merges, one docs-only PR finishes it: it ticks the quality task (and any other task the implementation PR's last checks verified), syncs the change's delta specs and archives the change. Don't push to the implementation PR just to tick tasks.

## Repository layout

- `ungoogled-chromium/`: a submodule pinned to an ungoogled-chromium tag. `engine-update.yml` opens the PR that bumps it.
- `engine/`: everything `build.sh` adds to ungoogled-chromium. A file here is an engine input, so changing one changes the engine key.
- `engine/patches/series`: Clair's patch series, applied after ungoogled's. Paths in it are relative to `engine/patches/`:
  - `ungoogled-chromium-macos/`: copied from ungoogled-chromium-macos
  - `helium/`: adapted from Helium (GPLv3)
  - `clair/`: Clair's own patches

  Keep original patch headers.
- `engine/overlay/`: new Chromium source files at their paths in the Chromium tree, copied in after the patches. Only new files; edits to existing files are patches.
- `engine/flags.macos.gn`, `engine/flags.clair.gn`, `engine/downloads-arm64.ini`, `engine/macos-sdk-major` and `engine/retrieve_and_unpack_resource.py`: the GN flags, the toolchain downloads, the SDK version and the script that fetches the source and toolchains.
- `engine/steps/`: the scripts `build.sh` runs to apply the patches, the overlay, the branding and the icon, each with a `*.test.sh`.
- `native/`: `ClairHost.h` (the contract between Chromium and `ClairUI`), the `ClairUI` Xcode project (JSON format, `project.xcproj`, Xcode 27.2 or later) and the Swift sources and unit tests.
- `package.sh`: turns an engine into `Clair.app`: embeds `ClairUI` and Sparkle, writes the version and Sparkle keys into `Info.plist`, signs, and builds the DMG.
- `build.sh`: the staged engine build (`fetch`, `prepare`, `configure`, `compile`), used by `engine.yml` and the patch check. See `docs/building.md`.
- `tests/runtime/`: the runtime suite (XCUITest and the Chrome DevTools Protocol) that `quality.yml` runs. It deletes Clair's data for the current user, so it runs on hosted runners by default, and locally only when losing that data is fine.
- `tests/probe/`: the tooling for driving Arc and Clair side by side by hand (an XCUITest probe, a test copy of Clair, recordings and measurements). See its `README.md`.
- `.github/scripts/`: CI helpers (runner preparation, packing and unpacking the build directory, the smoke test).
- `scripts/`: release, CI and development tooling (the engine key, appcast entries, deltas, release notes rendering, release preflight, `run-local.sh`, the self-hosted runner's setup in `self-hosted-runner.sh`), each with a `*.test.sh`. `package.sh`'s test is here too.
- `resources/`: the icon and logos (`icon/`, an engine input), the DMG layout (`dmg/`) and the signing entitlements (`entitlements/`).
- `licenses/`: the licenses of the projects `CREDITS.md` lists.
- `.claude/skills/clair-review/` and `scripts/review.sh`: the whole-codebase architecture, quality and security review, run with `/clair-review` (see its `SKILL.md`). Its reports go to `build/review/`, which git ignores. Never commit or quote them: the repository is public and they describe unfixed security problems.
- `.claude/skills/clair-fix/`: fixes one section report's findings one at a time, most severe first, with `/clair-fix <report.md>` (see its `SKILL.md`). `scripts/review.sh work` keeps the record of each finding beside its report.
- `.sparkle/`: `appcast.xml`, served from `main` as Sparkle's feed.
- `.changes/`: release notes as [Changie](https://changie.dev) fragments, configured in `.changie.yaml`. Each release's notes end up in `.changes/<version>.md` and `CHANGELOG.md`. See `.changes/README.md`.

## Identifiers: never change these

- Bundle ID: `com.clairbrowser.clair`
- Data folder: `~/Library/Application Support/Clair`
- Keychain item: "Clair Safe Storage"
- Sparkle feed: `https://github.com/clairbrowser/clair/raw/main/.sparkle/appcast.xml`
- Version scheme: `0.y.z` until the MVP, which becomes `1.0.0`. The build number is the commit count. The Chromium version stays what websites and extensions see.

## Scripts

Shell scripts target macOS: `/bin/bash` 3.2 and the BSD userland. Validate inputs that end up in XML or shell, and keep each script's test file up to date.
