# Building Clair

Clair is ungoogled-chromium plus Clair's patches, built for Apple Silicon Macs. The same `build.sh` stages run on your Mac and in GitHub Actions.

## Building in GitHub Actions (the usual way)

The build is split in two. [ADR 001](adrs/001-where-to-build-the-chromium-engine.md) records why the engine is built this way, and [ADR 003](adrs/003-ci-cd-shaped-by-hosted-macos-runner-limits.md) why the checks and merges are arranged as they are:

- **The engine**, the patched Chromium, is built only on the self-hosted Mac runner (see [The self-hosted runner](runner.md)) by `.github/workflows/engine.yml`, when the author starts it: `gh workflow run engine.yml -f ref=<branch>`. That uses `main`'s copy of `engine.yml`; add `--ref <branch>` when the branch changes the workflow itself. It publishes the prerelease `chromium-engine-<key>` to [`clairbrowser/engine`](https://github.com/clairbrowser/engine), where the key is a hash of the engine's inputs (`scripts/engine/engine-key.sh --manifest` lists them). Read its log with `gh run view --log`. That repository holds only engines and deletes its old ones, and this repository's releases and tags are app releases only: see [The engines repository](#the-engines-repository).
- **The engine check**, the `Engine check` job in `.github/workflows/ci.yml`, compares each pull request's engine key with its base's. When they're the same (a Swift, script or docs change), it passes at once. When they differ, `chromium-engine-<key>` isn't published in `clairbrowser/engine` yet, and the pull request changes something the patch check applies (the `patch` area below), the `Patch check` job runs `./build.sh fetch prepare` on a hosted runner (about 20 minutes); once the engine is published, the job is skipped, because `engine.yml` applied the same inputs to build it. Every patch in Clair's series is tried: when any doesn't apply, the job fails after the series, before the overlay is copied, and the log names each of them on a `clair-patch-failed: <path>` line. A skipped patch can make a later one that builds on it fail too, so fix them from the top. Clair's series is applied with no fuzz (`engine/steps/patch-no-fuzz.sh`), so a change to any context line counts as not applying; ungoogled-chromium's own series keeps `patch`'s defaults and stops at its first patch that doesn't apply. The same stage copies the overlay, compiles Clair's icon and replaces Chromium's logos (see `resources/icon/README.md`); a logo path that no longer exists in Chromium also fails the job and is named in the log. The engine check then fails until `chromium-engine-<key>` is published, and its error gives the `gh workflow run engine.yml` command to build it. Once `engine.yml` publishes an engine, it re-runs the engine check of every open pull request waiting for that key, so the pull request turns green by itself. The `Engine key` job's log lists the engine inputs the pull request changed. A new push to the same pull request cancels the checks that are running. In `main`'s merge queue, the engine check uses the key of the merge group's own commit, which is what lands, and needs that engine published; the patch check doesn't run there. Two pull requests that each change the engine can need an engine neither built: merge `main` into the second one's branch, build its engine and queue it again.
- **The merge gate** is `.github/workflows/ci.yml`, for every pull request and every merge group in `main`'s merge queue. Which jobs run follows from the event and the changed paths. A pull request gets its feedback from Linux in about a minute and uses a Mac only for the patch check. Its merge group is the last check before `main`: it runs each macOS job whose area changed, on the commit that will land.

  | Job | Runner | Pull request | Merge group |
  |---|---|---|---|
  | `Changes` | Linux | always | always |
  | `Lint` | Linux | always | always |
  | `Linux script tests` | Linux | `linux_scripts` changed | `linux_scripts` changed |
  | `Engine key`, `Engine check` | Linux | always | always |
  | `Patch check` | macOS | `patch` changed, and the engine isn't published | never |
  | `Native layer build and tests` | macOS | never | `native` changed |
  | `Script tests` | macOS | never | `mac_scripts` changed |
  | `Runtime compile` | macOS | never | `runtime_build` changed |
  | `Probe compile` | macOS | never | `probe_build` changed |
  | `Merge gate` | Linux | always | always |

  The `Changes` job maps the changed paths to areas with `.github/scripts/merge-gate/changed-areas.sh`, the one place that says which paths each job owns:

  | Area | Paths |
  |---|---|
  | `native` | `native/**`, `resources/icon/logo-mono-large.svg`, `resources/icon/logo-mono-tile.svg`, `scripts/package/fetch-sparkle.sh`, `scripts/check-localization.sh` |
  | `patch` | `engine/**` but for `*.test.sh`, `resources/icon/**`, `ungoogled-chromium`, `build.sh`, `native/ClairHost.h` |
  | `mac_scripts` | `scripts/**`, `.github/scripts/**`, `engine/steps/**`, `engine/overlay/**`, `resources/**`, `package.sh`, `.changie.yaml`, `native/ClairHost.h`, `tests/probe/**` |
  | `linux_scripts` | `.github/scripts/**`, `scripts/**`, `engine/steps/**`, `tests/probe/**` |
  | `runtime_build` | `tests/runtime/ClairRuntimeTests*` |
  | `probe_build` | `tests/probe/ClairProbe*`, `tests/probe/lib.sh`, `tests/probe/tools/**` |

  A change under `.github/workflows/` counts as every area. A path in no area (`docs/`, `openspec/`, `.changes/`, `.sparkle/`, `crowdin.yml`, `version.txt`, Markdown at the repository root) starts no job but the ones that always run. A new top-level file or folder has to be added to the map, or to the list of paths in no area in `changed-areas.test.sh`: the test fails until it is. What each job does:

  - **`Lint`** runs shellcheck and actionlint at pinned versions, `openspec validate --all --strict`, the Changie fragment check, the appcast check, and the check that `native/ClairUI.xcodeproj` is in Xcode's JSON format.
  - **`Linux script tests`** runs the tests of the scripts that run on Linux: the engine update scripts', the translation sync's, the gate's own (`changed-areas.sh`, `merge-gate.sh`), `scripts/engine/engine-published.sh` and `.github/scripts/quality/report-quality.sh`.
  - **`Native layer build and tests`** builds `ClairUI`, runs its unit tests and runs `scripts/check-localization.sh`.
  - **`Script tests`** runs each `*.test.sh` beside its script in `scripts/`, `.github/scripts/`, `engine/steps/` and `tests/probe/`, three at a time through `.github/scripts/merge-gate/run-tests.sh`, but for the ones the Linux job runs.
  - **`Runtime compile`** builds the runtime suite, which only `quality.yml` runs, and checks that every class the suite's groups name exists. **`Probe compile`** builds the probe and its tools, which run by hand.
  - **`Merge gate`** runs last, whatever the others' results, and passes only when each job did what the first table says for the event and the changed areas (`.github/scripts/merge-gate/merge-gate.sh`, which holds the same table): GitHub counts a skipped required check as passed, so a job skipped after a failure fails the gate, and so does one that ran where it shouldn't. It's the check `main`'s ruleset requires.

  Because a pull request's own run builds nothing on a Mac, run the local checks for what you changed before queueing it ("Local checks" in `CLAUDE.md`): a failure in the merge group removes the pull request from the queue. A draft pull request runs the same jobs as any other, and marking one ready for review starts no run, since its last push was already checked. A push to `main` doesn't run the gate. A commit that came through the merge queue already passed it as its merge group; one pushed past `main`'s ruleset never did: the release commit, pushed with the release deploy key (see [`docs/releasing.md`](releasing.md)), or an admin's merge that bypasses the queue. The gate runs no runtime test: the runtime suite runs nightly and gates releases (see [Quality checks](#quality-checks)).

To try an engine, download it with `gh release download chromium-engine-<key> --repo clairbrowser/engine`, unzip it and remove the quarantine flag first: `xattr -dr com.apple.quarantine Clair.app`.

## Development tools

Working on Clair, as opposed to building it, needs a few more tools:

| Tool | Used for | Install |
|---|---|---|
| [OpenSpec](https://openspec.dev) 2.1 or later | Planning changes in `openspec/`, and the `openspec-*` agent skills | See [OpenSpec's installation guide](https://openspec.dev/docs/installation) |
| GitHub CLI (`gh`) | Engine builds, job logs, pull requests | `brew install gh` |
| [Changie](https://changie.dev) | Release-note fragments (see `.changes/README.md`) | `brew install changie` |
| [Crowdin CLI](https://crowdin.github.io/crowdin-cli/) 5 | Shipping a language and checking `crowdin.yml` (see "Localization" in `docs/native-window.md`). Run `crowdin login` once; routine translation updates need neither | `brew install crowdin` |
| `shellcheck`, `actionlint`, `cmark-gfm` | Running the merge gate's script tests and lints locally. Optional, because CI runs them | `brew install shellcheck actionlint cmark-gfm` |

Since OpenSpec 2.1, its agent skills (`openspec-propose`, `openspec-apply-change` and the others) live on each machine, not in the repository: in `~/.agents/skills/`, linked from `~/.claude/skills/`. After installing the CLI, run `openspec update` once and answer Yes to set them up. Run it again after upgrading OpenSpec to refresh them. CI runs `openspec validate --all --strict` with the version pinned in `.github/workflows/ci.yml`.

## Building locally

### System requirements

Building and running have different requirements: Clair runs on macOS 15.6 or later, but building it needs a much newer Mac.

| | Engine (Chromium) | Native layer (`ClairUI`) |
|---|---|---|
| Mac | Apple Silicon, 32 GB of RAM or more, about 80 GB of free disk for a fresh workspace (50 GB allowed for it plus the 30 GB reserve), and less to update one already there | Apple Silicon |
| macOS | 26.6 or later, for Xcode 27.2 | 26.6 or later, for Xcode 27.2 |
| Xcode | 27.2 or later, with its Metal toolchain (`xcodebuild -downloadComponent MetalToolchain`): ANGLE compiles its shaders with it | 27.2 or later: the project is in Xcode's JSON format (`project.xcproj`), which Xcode 26 can't open |
| macOS SDK | The newest released SDK that Chromium's linker can read, passed with `-s`: for now the newest 26.x, since the linker can't read the macOS 27 SDK that Xcode 27 ships. The Command Line Tools include a 26.x SDK (`/Library/Developer/CommandLineTools/SDKs/`) | Xcode's own |
| Other tools | Python 3.13 with `pip3 install PySocks httplib2`, and `brew install go ninja coreutils esbuild typescript zstd quilt` | none |

`engine.yml` picks the newest installed SDK of the major version in `engine/macos-sdk-major` itself (`scripts/engine/macos-sdk.sh`), and `configure` refuses any other, since the engine key covers that file; to move the engine to a new SDK major version, change it. On the self-hosted Mac, `.github/workflows/runner-check.yml` (`.github/scripts/runner/runner-check.sh`) checks the Xcode version, the Metal toolchain, the SDK, Python, the Homebrew tools and the engine workspace's own Node and build records, and warns when free disk is low. Software Update can replace the Command Line Tools' SDKs; when the SDK changes, the engine build deletes `out/Default` and compiles from scratch. A clean engine build takes about 4 hours on an M1 Pro (see [Engine build times](#engine-build-times)).

Then:

```sh
git clone --recurse-submodules https://github.com/clairbrowser/clair.git
cd Clair
./build.sh -s /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk   # fetch, prepare, configure and compile
```

The stages can also be run one at a time: `./build.sh fetch prepare`, then `./build.sh configure`, then `./build.sh compile`. Run `./build.sh -h` for the options. The app is built at `build/src/out/Default/`.

`prepare` refuses to run twice on the same source. Run `fetch` again to start from clean source. It re-clones only when the existing source has been modified.

### Updating a prepared tree in place

`engine.yml` builds in a workspace it keeps between runs, and passes `-k` so `prepare` keeps `build/base`: an APFS clone of the source as it is after ungoogled-chromium's patches and before Clair's. Cloning takes no extra disk space until files change. `./build.sh -k update` then brings a prepared tree up to date when only Clair's patches changed:

1. It clones `build/base` to `build/next` and applies Clair's layer there: `engine/patches/series`, the overlay, the UI string rebranding, the icon and logos, and domain substitution. A patch that doesn't apply stops the update before `build/src` changes.
2. It copies into `build/src` only the files whose contents differ, using the list of files the previous layer touched (`build/layer_files`) and the files the new one touched. Files that come out the same keep their modification times, so ninja rebuilds only the targets the change affects.

`update` starts from fresh source (`fetch prepare`) instead when the tree has no base, when the ungoogled-chromium pin, `engine/downloads*.ini` or `engine/retrieve_and_unpack_resource.py` changed, when an earlier update stopped partway, or when `build/base_key` is unreadable. The log names the reason, with the recorded and current base keys when they differ. `configure` deletes `out/Default` when the macOS SDK changes, so no objects compiled with the old SDK are linked into the new engine.

## Building the native layer

`ClairUI.framework`, Clair's Swift layer, builds with Xcode 27.2 or later and needs no Chromium checkout or engine:

```sh
xcodebuild -project native/ClairUI.xcodeproj -scheme ClairUI \
  -destination "platform=macOS,arch=arm64" build test
```

The scheme fetches Sparkle first, with `scripts/package/fetch-sparkle.sh`, into `build/sparkle`, which is where the project looks for `Sparkle.framework`.

Or open `native/ClairUI.xcodeproj` in Xcode. The project is in Xcode's JSON format (`project.xcproj`); don't add a `project.pbxproj`. Sources in `native/ClairUI/` and tests in `native/ClairUITests/` join their targets by being in those folders.

How updates work, and how to test them against a local appcast, is in [updates.md](updates.md).

`native/ClairHost.h` is the whole contract with Chromium. Swift imports it as the `ClairHost` module (`native/module.modulemap`). Chromium loads the framework, takes its principal class (`ClairUIMain`) and calls `+startWithHost:` with its host. The header is an engine input, so changing it needs a new engine; Swift sources aren't.

On the Chromium side, `engine/patches/clair/native-layer-hook.patch` calls `clair::StartNativeLayer()` once the main menu is built. The loader and Chromium's host live in `engine/overlay/chrome/browser/clair/`, and `prepare` copies `ClairHost.h` beside them (`engine/steps/install-native-contract.sh`). The engine looks for `Contents/Frameworks/ClairUI.framework`; a bare engine has none, logs `ClairUI: no framework at …` and runs without it.

## Packaging Clair.app

`package.sh` turns an engine into `Clair.app` and its DMG in about a minute, with no Chromium checkout:

```sh
gh release download chromium-engine-<key> --repo clairbrowser/engine -p '*.zip'
./package.sh Clair-Chromium-Engine-<key>-arm64.zip build/package
```

It builds `ClairUI` (or takes `--clairui <framework>`), fetches Sparkle with `scripts/package/fetch-sparkle.sh`, writes the version from `version.txt`, the build number from `git rev-list --count HEAD` and Sparkle's keys into `Info.plist`, signs every nested bundle inside out, and writes `Clair-<version>-arm64.dmg`. Without `--identity`, it signs ad hoc and without the hardened runtime: an ad hoc signature has no Team ID, so library validation would refuse every framework. Ad hoc packages are for testing on your own Mac. Remove the quarantine flag before opening one you downloaded. With `--identity` and an App Store Connect API key (`--notary-key`, `--notary-key-id`, `--notary-issuer`), it also notarizes and staples the app, then the DMG built from it. `./scripts/package/package.test.sh` checks it against a stand-in engine and stand-ins for Apple's tools.

The DMG is built with [`dmgbuild`](https://github.com/dmgbuild/dmgbuild), which writes the Finder window's layout into the volume's `.DS_Store` itself, so packaging runs headless, with no Finder scripting. Its settings, the layout, the background and their sources are in `resources/dmg/` (see its `README.md`): a fixed window with Clair on the left, Applications on the right and an arrow between them, and the app's own `app.icns` as the volume icon. `package.sh` installs `dmgbuild` with `scripts/package/fetch-dmgbuild.sh`, from hash-pinned wheels in `resources/dmg/requirements.txt` into a virtual environment in `build/dmgbuild/`, which needs `python3` 3.11 or later on `PATH` (or `DMGBUILD_PYTHON`). `--dmgbuild <path>` names one already installed. `./scripts/package/package.test.sh` mounts the DMG it builds and checks the layout against `resources/dmg/layout.json`.

## Running Clair locally

`scripts/run-local.sh` is the edit-to-run loop for `ClairUI` (design D15 of `replace-browser-window`). It never fetches or builds Chromium:

```sh
./scripts/run-local.sh                                  # package and launch
./scripts/run-local.sh -- --enable-logging=stderr https://example.com/
./scripts/run-local.sh --profile build/run-local/keep   # keep a profile between runs
```

1. It downloads `chromium-engine-<key>` for the checkout's engine key from `clairbrowser/engine` with `gh` (set `CLAIR_ENGINE_REPO` to read another repository's engines), checks it against its SHA-256, and caches it in `build/run-local/engines/` (the three most recently used keys stay). If the key has no published engine, which happens when the branch changes an engine input, it stops and prints the `engine.yml` command that builds it.
2. It builds `ClairUI` in Debug, in a derived-data folder it keeps, so a one-line Swift change rebuilds in seconds, and packages ad hoc with `package.sh --no-dmg`.
3. It launches `Clair.app` in the foreground with a throwaway `--user-data-dir` under `build/run-local/profiles/`, `--use-mock-keychain`, and Crashpad's dumps in that profile. Your own `~/Library/Application Support/Clair` and the "Clair Safe Storage" keychain item are never touched, and `--profile` refuses a folder inside Clair's own data folder. Arguments after `--` go to Clair. When Clair quits, the throwaway profile is deleted and the package is unregistered from Launch Services, so `open` keeps finding your installed Clair. It also deletes the code-sign clones Chromium leaves in `$(getconf DARWIN_USER_TEMP_DIR)../X/com.clairbrowser.clair.code_sign_clone/` when it's stopped with Ctrl-C or crashes, several hundred MB each, apart from any a running Clair still uses (`scripts/clean-code-sign-clones.sh`). Clair's user defaults (the sidebar's width and state, Sparkle's state) are shared with an installed Clair, so the script saves them before the launch and puts them back afterwards; changes an installed Clair makes to them in the meantime are lost.

`--no-launch` packages only and prints the app's path. Sparkle still keeps its preferences in the `com.clairbrowser.clair` defaults domain, which the installed Clair shares; a local package's build number is higher than any release's, so it's never offered an update.

## Quality checks

`.github/workflows/quality.yml` packages the app from the commit's engine and runs the runtime suite in `tests/runtime/` against it. The quality checks gate releases, not merges: a pull request merges on the merge gate alone, and a release ships only a commit they passed on ([Releasing](releasing.md)). [ADR 003](adrs/003-ci-cd-shaped-by-hosted-macos-runner-limits.md) records why.

### When they run

- **Every night**, at 07:00 UTC (2am in New York in winter, 3am in summer), on `main`'s latest commit, whatever merged that day. GitHub's schedule is in UTC and a run can start late.
- **By hand**, on any branch, when the author starts them: `gh workflow run quality.yml`, with `--ref <branch>` for a branch other than `main`. A newer run started by hand on a branch cancels the older one. Add `-f report_issue=true` to have it report to the `quality-failure` issue as the nightly run does. An agent never starts them ("Testing policy" in `CLAUDE.md`).
- **In a release**, when no run has passed on exactly the commit being released (`.github/scripts/quality/find-quality-pass.sh`). A release of the commit the night tested runs none.

The nightly run and a run started by hand always run the whole suite. If there's no engine for the commit's key, the run fails with "no engine for <key>" and the command to build it.

### When a night fails

A failed nightly run covers every commit merged since the last run that passed, up to a day of them, and `main` stays red until a fix merges and a run passes. A release started meanwhile runs the suite on its own commit and stops when it fails.

- **One retry.** When the nightly run's first attempt fails, `.github/workflows/retry-quality.yml` re-runs its failed jobs once. A run can't re-run itself, so that workflow starts when the run ends. A run started by hand isn't retried.
- **The issue.** If the second attempt fails too, the run opens the `quality-failure` issue, or comments on the open one, with the commit, the failing tests, the run, and a link to the commits since the last run that passed on `main` (`.github/scripts/quality/report-quality.sh`). A later pass closes the issue.
- **Fixing it.** Read the failing tests in the issue and find the pull request among the linked commits. The author can check the fix on its branch before merging (`gh workflow run quality.yml --ref <branch>`) and, after it merges, close the issue without waiting for the night (`gh workflow run quality.yml -f report_issue=true`); otherwise the next night's pass closes it.
- **A test that passed on the retry** hid a bug all the same: fix it or delete it ([Testing](testing.md#a-retried-pass-is-a-failure)).

### The three jobs

The suite runs as three parallel jobs on hosted runners, split by test class so each runs about the same time: Runtime Tests (1) (`AppTests`, `UpdateMenuTests`, `IdleInstallTests`, `CertificateDataTests`, `RestoreTests`, `SharedTabsTests`, `CommandBarTests`, `SpacesTests`, `EngineTextTests`, `BookmarksTests`, `PinsTests`, `MediaPlayerTests`); Runtime Tests (2) (`ProfilesTests`, `LinkRulesTests`, `ExtensionActionTests`, `DialogTests`, `FullscreenTests`, `ToolbarTests`, `TabAutoCloseTests`, `TabSwitcherTests`, `NestedFoldersTests`); and Runtime Tests (3), everything else, which skips the classes the other two name so a new class always runs. The groups are listed once, in `.github/scripts/quality/runtime-test-group.sh`, which prints a group's `xcodebuild` options; group 3's are derived from the other two. When the suite doesn't run, GitHub shows the skipped job as Runtime Tests. When a job grows, first shorten it by the rules in [Testing](testing.md); only then rebalance, from a full run's job durations and per-class times (`Executed N tests … in S seconds` in each job's log): group 1 also packages the update, and group 3 verifies the app. Each job downloads `chromium-engine-<key>` and packages the app ad hoc; group 3 also runs `scripts/package/verify-app.sh --skip-signing`.

### The suite

The suite covers the tests in design D12. `ClairRuntimeTests/` holds the XCUITest bundle, which drives the native UI through the accessibility APIs and reads page state over the Chrome DevTools Protocol. `tests/runtime/run.sh` prepares a package of the commit and a local web server, and, when the tests it's given include an update test (`AppTests`, `UpdateMenuTests`, `IdleInstallTests`), a newer package to update to and the test appcasts signed with the test-only key (`docs/updates.md`). Only that update package is a DMG, so only it needs dmgbuild. It retries a failed test once before the test counts; a test that needed its retry is a bug to fix ([Testing](testing.md#a-retried-pass-is-a-failure)).

`run.sh` runs on hosted runners, because the tests delete Clair's data directory, preferences and keychain item for the current user. [`.github/workflows/quality.yml`](../.github/workflows/quality.yml) tells it so with `CLAIR_RUNTIME_DELETE_MY_DATA=1`, since each of its jobs gets a fresh hosted runner. It also runs on your Mac with `CLAIR_RUNTIME_DELETE_MY_DATA=1`, which says you're ready to lose your own Clair data. To debug a failure, read the failing test's message in the job log. A failed job's `runtime-results-<group>` artifact, such as `runtime-results-1`, has the result bundle, each launch's Clair log, the web server's log and Sparkle's log. To run part of the suite, pass xcodebuild's options to both `run.sh prepare` and `run.sh test`, for example `-only-testing:ClairRuntimeTests/FullscreenTests`, which then packages no update and needs no dmgbuild.

A few things in the suite look odd, for reasons that aren't obvious:

- **Launching:** XCUITest sees Clair only when it launches it with `XCUIApplication(url:)`. That handle doesn't follow a relaunch, so tests read the state after a relaunch over DevTools.
- **Failed steps:** tests never set `continueAfterFailure = false`. In an async test, that hangs until the test's time allowance runs out: 2 minutes, or 5 for the idle-install tests. Steps that later ones depend on call `require()`, which throws.
- **The test runner's sandbox:** Xcode sandboxes UI test runners by default, and `ClairRuntimeTests.entitlements` turns that off, so the tests can reset Clair's state.
- **Downloads:** ungoogled-chromium asks where to save every download, so the download test sets a folder over DevTools.

## Editing patches

Clair's patch series is `engine/patches/series`. Paths in it are relative to `engine/patches/`, and it is applied after ungoogled-chromium's own series, so that series has to be applied first. To edit or add a patch, use quilt (`brew install quilt`) on a fetched source tree:

```sh
./build.sh fetch
cd build/src
python3 ../../ungoogled-chromium/utils/patches.py apply . ../../ungoogled-chromium/patches
# QUILTRC=- skips quilt's own config, which would replace these settings.
export QUILTRC=- QUILT_PATCHES="$PWD/../../patches" QUILT_SERIES=series
export QUILT_REFRESH_ARGS="-p ab --no-timestamps --no-index"
quilt push -a       # apply Clair's patches one by one
```

To change an existing patch, go back to it, edit, and save the change. Use `quilt add <file>` first if the patch doesn't touch that file yet:

```sh
quilt pop clair/my-change.patch
# edit the file...
quilt refresh
```

To add a patch, start it where it belongs in the series. `quilt new` adds it to `engine/patches/series` after the current patch:

```sh
quilt new clair/my-change.patch
quilt add path/to/file.cc
# edit the file...
quilt refresh
```

`git diff engine/patches/` should show only your change, plus any hunk line numbers that quilt updated. Then rebuild the engine from a branch of this repository:

```sh
git switch -c fix/my-change
git add patches && git commit -m "fix: describe the change"
git push -u origin fix/my-change
gh workflow run engine.yml -f ref=fix/my-change
gh run list --workflow engine.yml --limit 1   # gives the run ID
gh run view <run ID> --log
```

Don't fetch Chromium by hand on the self-hosted Mac, because that's left to `engine.yml`. To write a patch there, read the engine workspace without changing it: the `build/` folder of the self-hosted runner's workspace, `/Users/clair-runner/actions-runner.noindex/_work/clair/clair/build`, which your account on that Mac can read but not change (see [The self-hosted runner](runner.md)). Diff against `build/base`, the source before Clair's patches. `build/src` has had name and domain substitution applied, so its context lines won't match.

## Adding new source files: the overlay

New Chromium source files go in `engine/overlay/`, at their paths in the Chromium tree, for example `engine/overlay/chrome/browser/clair/clair_host.mm`. `prepare` copies them in right after `engine/patches/series` (`engine/steps/apply-overlay.sh`). The overlay only adds files: one whose path already exists in Chromium, or that a patch creates, fails `prepare` and is named in the log. Changes to Chromium's existing files are patches. Wiring a new file into the build (a `BUILD.gn` dependency, a call site) is a patch too, so keep that patch to the hook and put the logic in the overlay.

## Updating the engine

A bot opens the pull request. `.github/workflows/engine-update.yml` checks [ungoogled-chromium-macos](https://github.com/ungoogled-software/ungoogled-chromium-macos)'s tags every 6 hours (`scripts/engine/engine-update.sh`), since Clair needs that repository's files for a version. Each of its tags pins ungoogled-chromium as a submodule. When the newest one pins an ungoogled-chromium tag newer than `main`'s pin, the bot opens a draft pull request from the branch `engine-update` that moves the pin to that ungoogled-chromium tag and adds its release note (a Changie fragment of kind `Updated`, replacing any unreleased engine fragment on `main`), and nothing else. Its description says whether the update is patch-level or a new major, and links the ungoogled-chromium-macos tag it follows and that repository's changes since the tag of `main`'s pin. It never starts an engine build or merges.

- **One pull request at a time.** A newer tag, of the same major or the next, adds a commit on top of the branch, so fixes already pushed carry over, and the pull request returns to draft. Once the author has started an engine build for the branch's pin (an `engine.yml` run titled `Engine: engine-update`, whatever its result), the pin is **held**: the bot leaves the branch alone and says in the description which newer tag it didn't take. Merge the pull request, and the next run opens one for the newer tag, or take it now with `gh workflow run engine-update.yml -f take-newest=true`.
- **Declining a tag.** Close the pull request without merging it. The bot opens no new one until a newer tag exists.
- **Draft and ready.** After each CI run on the pull request's head, `.github/workflows/engine-update-status.yml` (`.github/scripts/engine-update-status.sh`) marks it ready for review when the patch check passed, and returns it to draft when it failed. One comment lists every Clair patch that doesn't apply, or gives the command that builds the engine. Push fixes to `engine-update`: each push re-runs the patch check, and the pull request turns ready by itself once every patch applies. Marking it ready starts no CI run, since the run that made it ready already checked that commit. Ready means the patches apply, not that the engine compiles.
- **Building.** Any pin change compiles Chromium from scratch on the self-hosted Mac (about 4 hours). Only the author starts it, once the pull request is ready: `gh workflow run engine.yml -f ref=engine-update`.
- **The branch.** The bot never force-pushes, rebases or merges. When the pull request conflicts with `main`, GitHub runs no CI on it, and the description says so: merge `main` into the branch. If `engine-update` exists with no open pull request, the bot deletes it when every commit on it is the bot's, and otherwise stops and names it, for the author to delete or rename.

A patch-level update usually needs nothing more. For a new major, or when the patch check names a macOS patch, sync the files copied from ungoogled-chromium-macos with the tag the pull request follows, on the `engine-update` branch: `engine/downloads-arm64.ini`, `engine/retrieve_and_unpack_resource.py`, `engine/flags.macos.gn`, the patches in `engine/patches/ungoogled-chromium-macos/` (add and remove them in `engine/patches/series` as its own series does) and any change to the toolchain steps of its `build.sh` and `build_crubit.sh`, which `build.sh`'s `configure` stage ports. The pull request stays a draft until its patches are synced.

Every download in `engine/downloads*.ini` must declare a hash: `engine/retrieve_and_unpack_resource.py` refuses a file with a download that has none, before downloading anything, and `engine/steps/retrieve-and-unpack-resource.test.sh` checks the files in CI. Upstream pins no hash for `[rust]` and `[rustc-dev]`, so keep Clair's `sha256` lines when syncing and update them with the version: each is the one rust-lang publishes beside the archive, at its URL with `.sha256` appended.

Check the Xcode that ungoogled-chromium-macos's CI builds that tag with (`BASE_XCODE_PATH` in `.github/scripts/github_prepare_xcode.sh`): it is the newest SDK known to work with that Chromium. When its major version differs from `engine/macos-sdk-major`, set the file to it, or note in the pull request why Clair stays. Confirm the SDK version that Xcode ships rather than assuming it matches Xcode's, and that the runner has it: a new major version compiles the engine from scratch.

Fix the Clair patches the comment lists from the top, using ungoogled-chromium-macos's and Helium's updates as references: a skipped patch can make a later one that builds on it fail too.

Clair deletes Chromium's Tab menu at start-up (`add-tab-switcher-and-tabs-menu` design D5), and Chromium's code that looks it up today handles its absence. On each update, grep the new Chromium for `IDC_TAB_MENU` (`chrome/browser/app_controller_mac.mm`, `chrome/browser/ui/cocoa/`): a new user that doesn't check for nil would crash when a window becomes main, which the patch check can't see.

To move the pin by hand instead, for a tag the bot doesn't follow (ungoogled-chromium-macos doesn't tag every version: of 157, it skipped `157.0.8103.38` and `157.0.8103.50`):

```sh
git -C ungoogled-chromium fetch --tags
git -C ungoogled-chromium checkout <new tag>
git add ungoogled-chromium
```

### The engine update App

A pull request opened with a workflow's own token starts no checks, and a workflow's own token can't change a pull request's draft state, so `engine-update.yml`, and `engine-update-status.yml` for the draft state only, act as a GitHub App, installed on this repository only, with the repository permissions "Contents: read and write" and "Pull requests: read and write". In the repository's settings, the `engine-update` environment holds its client ID (the variable `ENGINE_UPDATE_APP_CLIENT_ID`) and private key (the secret `ENGINE_UPDATE_APP_PRIVATE_KEY`). Its deployment branches are limited to `main`, so only workflows running from `main` can make the App's token. `main`'s ruleset still requires the merge gate from the App, and the App has no access to the `release` environment. To replace the key, generate a new one in the App's settings, update the secret and delete the old key.

## The engines repository

Engines are published to [`clairbrowser/engine`](https://github.com/clairbrowser/engine), a public repository that holds a README, one workflow (`prune.yml`) and the engine prereleases. This repository has no engine releases or tags. Each workflow that publishes or reads engines names that repository once, as `ENGINE_REPO`, and passes it to `gh` with `--repo`. Anyone can read an engine, so a fork's quality checks and `scripts/run-local.sh` find the engines built here.

- **Publishing.** The Mac only builds. `engine.yml`'s `engine` job packages the engine, and its `upload` job hands the package to GitHub as the workflow artifact `engine-<key>`, kept for 3 days. The `smoke` job, on a hosted Mac, launches that package headless and normally (`scripts/engine/smoke-test.sh`): it needs a login session, which the self-hosted runner doesn't have (see [The self-hosted runner](runner.md)). Once it passes, the `publish` job, on a GitHub-hosted runner, downloads the same artifact, checks that it holds exactly the zip, its `.sha256` and `engine.json` and that the zip matches its SHA-256, and publishes it as a GitHub App ([The engine publish App](#the-engine-publish-app)). The release is a draft until every asset is uploaded, so an engine is either complete or not found. No job on the Mac holds a credential that can write to either repository.
- **Where an engine came from.** Its tag points at `clairbrowser/engine`'s own branch, because the source commit isn't in that repository. Its release notes link the commit of this repository it was built from, and `engine.json` records it.
- **When the smoke test or publishing fails.** Nothing is published. Re-run the failed job (`gh run rerun <run> --failed`): it finds its run's artifact again and nothing is compiled. Once the artifact is gone, start `engine.yml` again: the Mac packages the engine again, without compiling while its workspace still holds that key's finished engine.
- **Pruning.** `clairbrowser/engine`'s `prune.yml` runs after each engine is published. It checks out this repository's `main` and runs `scripts/engine/prune-engines.sh --keep 20 --engine-repo clairbrowser/engine`, which keeps the 20 engines published last and any older one that `main` or an open pull request here needs, and deletes the rest with their tags. The script works out each commit's key with `main`'s copy of `scripts/engine/engine-key.sh`, which only reads the commit's files, so nothing from a pull request runs. An engine built for a pull request that changes how the key is computed is therefore kept only while it is among those 20. If `main`'s own key can't be worked out, or `main` has moved on to another `engine-key.sh` since the checkout, the prune fails and deletes nothing. To see what a prune would delete: `gh workflow run prune.yml --repo clairbrowser/engine -f dry_run=true`. To get a deleted engine back, run `engine.yml` on its branch again.
- **Rebuilding a published engine.** `engine.yml` stops early when its key is published, so delete the engine first: `gh release delete chromium-engine-<key> --repo clairbrowser/engine --cleanup-tag --yes`.
- **The runner.** The self-hosted Mac is registered on `clairbrowser/clair` only, so `clairbrowser/engine`, where every external contributor's workflow runs need approval, can't send it jobs. Never register the runner for the organization.

### The engine publish App

A workflow's own token can write only to its own repository, so the `publish` job acts as a GitHub App of its own, installed on `clairbrowser/engine` only, with the repository permission "Contents: read and write" and no other. It isn't the engine update App, whose key can write to this repository. In this repository's settings, the `engine-publish` environment holds its client ID (the variable `ENGINE_PUBLISH_APP_CLIENT_ID`) and private key (the secret `ENGINE_PUBLISH_APP_PRIVATE_KEY`). Only the `publish` job names that environment, and the token it makes is limited to the `engine` repository's contents. The environment is open to every branch, so that a run started with `--ref <branch>` can publish: anyone who can push a branch here can publish an engine, as they can start `engine.yml`, and pull requests from forks never get an environment's secrets. `release.yml` calls `engine.yml` with `secrets: inherit`, because a job in a called workflow otherwise gets its environment's variables but not its secrets. Because an App publishes the release, the event starts `prune.yml`; a workflow's own token starts no workflow. To replace the key, generate a new one in the App's settings, update the secret and delete the old key.

## Engine build times

Measured on the self-hosted Mac (M1 Pro, 32 GB, internal disk) for the first engine, `chromium-engine-70bf0b64d9e3cb3c` (Chromium 156.0.8078.73), on 2026-10-31:

| Stage | Time |
|---|---|
| Fetch, prepare and configure, with `build/download_cache` already filled | 9 min |
| Full compile from scratch, 57,495 ninja actions (rebuild of the same engine, 2026-10-31) | 3 h 58 min |
| Verify, smoke test, package and publish | about 1 min |
| A run whose engine is already published | 12 s |
| Fresh tree that also creates `build/base` (`fetch prepare configure compile` with `-k`, PR #17) | 3 h 48 min for the Build step, 3 h 50 min for the run |
| Patch fix in place (`update configure compile`: a one-line change to one `.cc` file, 2026-11-01) | 5 min 30 s for the Build step, 6 min 30 s from start to published |

In the patch-fix run, the update took about 1.5 minutes (`sync_tree: 6 copied, 0 removed, 1459 unchanged`). After its first action, ninja's restat cut the work to 14 steps: the changed object, the framework relink and the library checks. Besides the patched file, the sync copies `chrome/app/theme/chromium/mac/Assets.car`, which `actool` doesn't build byte for byte the same, and a few grit `__pycache__` files. Neither costs a noticeable rebuild.

## Engine workspace size

Measured with `du` in the same workspace after the full compile:

| Part | Size |
|---|---|
| `build/src` without `out/` (the prepared source, including 4.6 GB of LLVM, 1.8 GB of Rust toolchain and 1.4 GB of `.git`) | 18.8 GB |
| `build/src/out/Default` (7.4 GB of objects, 2.8 GB of dSYMs, the 0.37 GB `Clair.app`) | 18.2–19.3 GB |
| `build/download_cache` | 0.9 GB |
| Whole workspace | about 38 GB |
| Published engine zip | 164 MB |

`prepare` deletes the files in `build/download_cache` that neither ungoogled-chromium's `downloads.ini` nor `engine/downloads-arm64.ini` names any more (`engine/steps/prune-download-cache.py`), so the archives an engine update replaces, such as an old Rust nightly or Chromium source archive, don't pile up. Everything under `build/src/out` is deleted whenever `prepare` runs.

`build/base`, the pristine clone kept by `build.sh -k`, shares its blocks with `build/src` through APFS and adds only the files Clair's layer changes, but `du` counts it in full. `engine.yml` sizes the workspace without it and allows 50 GB for a fresh tree, plus the 30 GB reserve. That estimate is generous for an incremental build, so it only warns when a build may leave less than the reserve free; only the disk guard stops a build, once free space falls below 10 GB. [`.github/scripts/runner/runner-check.sh`](../.github/scripts/runner/runner-check.sh) gives the same warning, with the same values.
