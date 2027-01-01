# Building Clair

Clair is ungoogled-chromium plus Clair's patches, built for Apple Silicon Macs. The build is split in two:

- **The engine** is the patched Chromium. Only `.github/workflows/engine.yml` builds it, on the self-hosted Mac ([The self-hosted runner](runner.md)), and publishes it to [`clairbrowser/engine`](https://github.com/clairbrowser/engine) as the prerelease `chromium-engine-<key>`. A clean build takes about 4 hours.
- **The app** is `ClairUI`, packaging, signing and Sparkle. It builds in minutes against the published engine for the checkout's key, with no Chromium checkout.

[ADR 001](adrs/001-where-to-build-the-chromium-engine.md) records why the engine is built this way, and [ADR 003](adrs/003-ci-cd-shaped-by-hosted-macos-runner-limits.md) why the checks and merges are arranged as they are. [Testing](testing.md) describes every check.

## Building in GitHub Actions (the usual way)

Push the branch, start its engine build and read the log:

```sh
gh workflow run engine.yml -f ref=<branch>
gh run list --workflow engine.yml --limit 1   # gives the run ID
gh run view <run ID> --log
```

- **Which workflow.** That runs `main`'s copy of `engine.yml` against the branch. Add `--ref <branch>` when the branch changes the workflow itself.
- **How long.** The Mac keeps its workspace between runs, so a patch fix rebuilds in minutes, and a new pin compiles from scratch ([Engine build times](#engine-build-times)). A run whose engine is already published stops before building.
- **The engine key** is a hash of the engine's inputs: the ungoogled-chromium pin, `build.sh`, everything in `engine/` except the build steps' tests, `native/ClairHost.h` and the compiled-in branding. `scripts/engine/engine-key.sh` prints it, and `--manifest` lists every input, to explain a changed key. Swift sources aren't inputs.
- **Merging.** A pull request that changes the key can't merge until `chromium-engine-<key>` is published. Its `Engine check` fails until then, with the command that builds the engine, and passes by itself once the engine is published. Its `Patch check` says within about 10 minutes whether every patch applies. [Testing](testing.md#the-engine-check-and-the-patch-check) describes both.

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

OpenSpec's agent skills (`openspec-propose`, `openspec-apply-change` and the others) live on each machine, not in the repository: in `~/.agents/skills/`, linked from `~/.claude/skills/`. After installing the CLI, run `openspec update` once and answer Yes to set them up, and again after upgrading OpenSpec. CI validates with the version pinned in `ci.yml`.

## Building locally

### System requirements

Clair runs on macOS 15.6 or later, but building it needs a much newer Mac.

| | Engine (Chromium) | Native layer (`ClairUI`) |
|---|---|---|
| Mac | Apple Silicon, 32 GB of RAM or more, about 80 GB of free disk for a fresh workspace (50 GB allowed for it plus the 30 GB reserve), and less to update one already there | Apple Silicon |
| macOS | 26.6 or later, for Xcode 27.2 | 26.6 or later, for Xcode 27.2 |
| Xcode | 27.2 or later, with its Metal toolchain (`xcodebuild -downloadComponent MetalToolchain`): ANGLE compiles its shaders with it | 27.2 or later: the project is in Xcode's JSON format (`project.xcproj`), which Xcode 26 can't open |
| macOS SDK | The newest released SDK that Chromium's linker can read, passed with `-s`: for now the newest 26.x, since the linker can't read the macOS 27 SDK that Xcode 27 ships. The Command Line Tools include a 26.x SDK (`/Library/Developer/CommandLineTools/SDKs/`) | Xcode's own |
| Other tools | Python 3.13 with `pip3 install PySocks httplib2`, and `brew install go ninja coreutils esbuild typescript zstd quilt` | none |

The SDK's major version is in `engine/macos-sdk-major`, an engine input. `engine.yml` picks the newest installed SDK of that version (`scripts/engine/macos-sdk.sh`) and `configure` refuses any other, so change the file to move the engine to a new one. Software Update can replace the Command Line Tools' SDKs, and when the SDK changes, the engine build deletes `out/Default` and compiles from scratch. `gh workflow run runner-check.yml` checks all of this on the self-hosted Mac.

Then:

```sh
git clone --recurse-submodules https://github.com/clairbrowser/clair.git
cd clair
./build.sh -s /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk   # fetch, prepare, configure and compile
```

The stages can also be run one at a time: `./build.sh fetch prepare`, then `./build.sh configure`, then `./build.sh compile`. `./build.sh -h` lists the options. The app is built at `build/src/out/Default/`.

- **Patch-only mode.** `./build.sh -c fetch prepare` runs on any host, Linux included. It shows that every patch, the overlay and the logos apply, and leaves out the macOS toolchains and the compiling of the icon, so its tree can't be configured or compiled.
- **`prepare` refuses to run twice** on the same source. Run `fetch` again to start from clean source; it re-clones only when the existing source has been modified.

### Updating a prepared tree in place

`engine.yml` builds in a workspace it keeps between runs. It passes `-k`, so `prepare` keeps `build/base`: an APFS clone of the source after ungoogled-chromium's patches and before Clair's, which takes no extra disk until files change. `./build.sh -k update` then applies Clair's layer to a clone of that base and copies into `build/src` only the files whose contents differ, so ninja rebuilds only what the change affects. A patch that doesn't apply stops the update before `build/src` changes.

`update` starts from fresh source (`fetch prepare`), and so compiles from scratch, when:

- the ungoogled-chromium pin, `engine/downloads*.ini` or `engine/retrieve_and_unpack_resource.py` changed;
- the tree has no base, or `build/base_key` is unreadable;
- an earlier update stopped partway.

The log names the reason (`Can't update build/src in place: …`).

## Building the native layer

`ClairUI.framework`, Clair's Swift layer, builds with Xcode 27.2 or later and needs no Chromium checkout or engine:

```sh
xcodebuild -project native/ClairUI.xcodeproj -scheme ClairUI \
  -destination "platform=macOS,arch=arm64" build test
```

The scheme fetches Sparkle first, with `scripts/package/fetch-sparkle.sh`, into `build/sparkle`, where the project looks for `Sparkle.framework`.

- **The project** is in Xcode's JSON format (`project.xcproj`); don't add a `project.pbxproj`. Sources in `native/ClairUI/` and tests in `native/ClairUITests/` join their targets by being in those folders.
- **The contract.** `native/ClairHost.h` is the whole contract with Chromium, which Swift imports as the `ClairHost` module (`native/module.modulemap`). The header is an engine input, so changing it needs a new engine; Swift sources aren't. [The native window](native-window.md) describes the contract.
- **The engine's side.** `engine/patches/clair/native-layer-hook.patch` starts the loader in `engine/overlay/chrome/browser/clair/` once the main menu is built. It loads `Contents/Frameworks/ClairUI.framework` and calls `+startWithHost:` on its principal class, `ClairUIMain`. A bare engine has no framework: it logs `ClairUI: no framework at …` and runs without it.

[Updates](updates.md) describes how Clair updates itself, and how to test that against a local appcast.

## Packaging Clair.app

`package.sh` turns an engine into `Clair.app` and its DMG in about a minute, with no Chromium checkout:

```sh
gh release download chromium-engine-<key> --repo clairbrowser/engine -p '*.zip'
./package.sh Clair-Chromium-Engine-<key>-arm64.zip build/package
```

It builds `ClairUI`, embeds it with Sparkle, writes the version (`version.txt`), the build number (`git rev-list --count HEAD`) and Sparkle's keys into `Info.plist`, signs every nested bundle inside out, and writes `Clair-<version>-arm64.dmg`. `./package.sh -h` lists the options.

- **Ad hoc.** Without `--identity`, it signs ad hoc and without the hardened runtime: an ad hoc signature has no Team ID, so library validation would refuse every framework. Ad hoc packages are for testing on your own Mac. Remove the quarantine flag before opening one you downloaded.
- **For iCloud.** With `--profile`, it embeds a provisioning profile and claims iCloud and push notifications for the app. Without one, Clair can't sync ([Apple's developer account](setup.md#apples-developer-account)).
- **Notarized.** With `--identity` and an App Store Connect API key (`--notary-key`, `--notary-key-id`, `--notary-issuer`), it also notarizes and staples the app, then the DMG.
- **The DMG** is built with [`dmgbuild`](https://github.com/dmgbuild/dmgbuild), which writes the Finder window's layout itself, so packaging runs headless. `package.sh` installs it from hash-pinned wheels into `build/dmgbuild/`, which needs `python3` 3.11 or later on `PATH` (or `DMGBUILD_PYTHON`). The layout and its sources are in `resources/dmg/` (see its `README.md`). `--no-dmg` stops after the app.

## Running Clair locally

`scripts/run-local.sh` is the edit-to-run loop for `ClairUI`. It never fetches or builds Chromium:

```sh
./scripts/run-local.sh                                  # package and launch
./scripts/run-local.sh -- --enable-logging=stderr https://example.com/
./scripts/run-local.sh --profile build/run-local/keep   # keep a profile between runs
./scripts/run-local.sh --no-launch                      # package only, and print the app's path
```

It downloads and caches the published engine for the checkout's key, builds `ClairUI` in Debug so that a one-line Swift change rebuilds in seconds, packages ad hoc, and launches `Clair.app` in the foreground. `./scripts/run-local.sh -h` lists the options.

- **No engine for the key.** A branch that changes an engine input has no published engine until it's built: the script stops and prints the `engine.yml` command that builds it. Set `CLAIR_ENGINE_REPO` to read another repository's engines.
- **Your own Clair is safe.** It runs with a throwaway `--user-data-dir` under `build/run-local/profiles/` and `--use-mock-keychain`, so `~/Library/Application Support/Clair` and the "Clair Safe Storage" keychain item are never touched, and `--profile` refuses a folder inside Clair's own data folder. When Clair quits, the package is unregistered from Launch Services, so `open` keeps finding your installed Clair.
- **User defaults are shared** with an installed Clair (the sidebar's width and state, Sparkle's state). The script saves them before the launch and puts them back afterwards, so changes an installed Clair makes to them in the meantime are lost.
- **No update is offered:** a local package's build number is higher than any release's.

## Quality checks

`.github/workflows/quality.yml` packages the app from the commit's engine and runs the runtime suite in `tests/runtime/` against it, every night and before a release. [Quality checks](testing.md#quality-checks) in Testing says when they run, what to do when a night fails, how the three jobs are kept even, and how to run and debug the suite.

## Editing patches

Clair's patch series is `engine/patches/series`. Paths in it are relative to `engine/patches/`, and it is applied after ungoogled-chromium's own series, so that series has to be applied first. To edit or add a patch, use quilt (`brew install quilt`) on a fetched source tree:

```sh
./build.sh fetch
cd build/src
python3 ../../ungoogled-chromium/utils/patches.py apply . ../../ungoogled-chromium/patches
# QUILTRC=- skips quilt's own config, which would replace these settings.
export QUILTRC=- QUILT_PATCHES="$PWD/../../engine/patches" QUILT_SERIES=series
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

`git diff engine/patches/` should show only your change, plus any hunk line numbers that quilt updated. Then build the engine from a branch ([Building in GitHub Actions](#building-in-github-actions-the-usual-way)).

- **No fuzz.** Clair's series is applied with no fuzz (`engine/steps/patch-no-fuzz.sh`), so a change to any context line counts as not applying. Every patch is tried, and the log names each that fails on a `clair-patch-failed: <path>` line. A skipped patch can make a later one that builds on it fail too, so fix them from the top. ungoogled-chromium's own series keeps `patch`'s defaults and stops at its first failure.
- **Undo an ungoogled-chromium patch with a revert.** Add a Clair patch that reverts the hunk, with a comment naming the upstream patch and hunk, as `restore-web-store.patch`, `restore-google-search.patch` and `no-first-run-page.patch` do. Don't leave the patch out of ungoogled-chromium's series: that changes `build/base`, so the engine compiles from fresh source, about 4 hours. A revert applies with no fuzz, so an upstream change to the hunk fails the patch check and names the Clair patch.
- **A Google address in a Clair hunk** survives only in a file listed in `engine/steps/domain_substitution_exclude.list`, because Clair's patches apply before domain substitution. Don't pass an update address through `ChromeUpdateClientConfig`'s URL override instead: an override turns off CUP signing, which authenticates each answer beyond TLS. And don't revive Google Search by leaving `google_util.cc` out of domain substitution or with `--google-base-url`: both bring Google-domain detection back for the whole browser ([ADR 007](adrs/007-which-google-services-clair-turns-back-on.md)).
- **Let quilt write the hunks.** A hunk edited by hand can end up with fewer unchanged lines after its change than before it, and the two `patch` tools disagree about that: Apple's, which the engine build runs, applies it anywhere, and GNU patch, which the patch check runs on Linux, applies it with no fuzz only at the end of a file. The patch check then names the patch (`Hunk #n FAILED`) although the engine would build. `quilt refresh` writes the same number of lines on both sides, which both tools accept.
- **On the self-hosted Mac,** don't fetch Chromium by hand: that's left to `engine.yml`. Read the engine workspace instead, `/Users/clair-runner/actions-runner.noindex/_work/clair/clair/build`, which your account on that Mac can read but not change ([The self-hosted runner](runner.md)). Diff against `build/base`, the source before Clair's patches. `build/src` has had name and domain substitution applied, so its context lines won't match.

## Adding new source files: the overlay

New Chromium source files go in `engine/overlay/`, at their paths in the Chromium tree, for example `engine/overlay/chrome/browser/clair/clair_host.mm`. `prepare` copies them in right after `engine/patches/series` (`engine/steps/apply-overlay.sh`). The overlay only adds files: one whose path already exists in Chromium, or that a patch creates, fails `prepare` and is named in the log. Changes to Chromium's existing files are patches. Wiring a new file into the build (a `BUILD.gn` dependency, a call site) is a patch too, so keep that patch to the hook and put the logic in the overlay.

### Rust crates

A Rust crate Chromium's tree lacks is downloaded from crates.io in `prepare`, just before the overlay is copied. `engine/crates.ini` pins each one's version and SHA-256, and `engine/steps/add-crates.py` checks the archive and unpacks it to `third_party/rust/chromium_crates_io/vendor/`, where Chromium keeps its own. Its `BUILD.gn` and `README.chromium`, which puts it in `chrome://credits`, are in `engine/overlay/third_party/rust/<name>/v<epoch>/`. Only content blocking has any ([Content blocking](content-blocking.md#the-crates)).

They aren't in `engine/downloads-arm64.ini`: what that file names is unpacked into `build/base`, which the build makes from scratch whenever the file changes, and a compile from fresh source takes about 4 hours. The crates belong to Clair's layer, which is updated in place.

## Updating the engine

A bot opens the pull request. Every 6 hours, `.github/workflows/engine-update.yml` (`scripts/engine/engine-update.sh`) checks [ungoogled-chromium-macos](https://github.com/ungoogled-software/ungoogled-chromium-macos)'s tags, since Clair needs that repository's files for a version. When the newest one pins an ungoogled-chromium tag newer than `main`'s pin, the bot opens a draft pull request from the branch `engine-update` that moves the pin and adds its release note, and nothing else. Its description says whether the update is patch-level or a new major. The bot never starts an engine build, merges, force-pushes or rebases.

- **One pull request at a time.** A newer tag adds a commit on top of the branch, so fixes already pushed carry over, and the pull request returns to draft.
- **Held.** Once the author has started an engine build for the branch's pin (an `engine.yml` run titled `Engine: engine-update`, whatever its result), the bot leaves the branch alone and says in the description which newer tag it didn't take. Merge the pull request and the next run opens one for the newer tag, or take it now with `gh workflow run engine-update.yml -f take-newest=true`.
- **Declining a tag.** Close the pull request without merging it. The bot opens no new one until a newer tag exists.
- **Draft and ready.** After each CI run, `.github/workflows/engine-update-status.yml` marks the pull request ready when the patch check passed and returns it to draft when it failed. One comment lists every Clair patch that doesn't apply, or gives the command that builds the engine. Ready means the patches apply, not that the engine compiles.
- **Fixing patches.** Push fixes to `engine-update`: each push re-runs the patch check. Never force-push or rebase that branch. Fix the patches the comment lists from the top, with ungoogled-chromium-macos's and Helium's updates as references.
- **Building.** Any pin change compiles Chromium from scratch (about 4 hours). Only the author starts it, once the pull request is ready: `gh workflow run engine.yml -f ref=engine-update`.
- **Rust crates.** The description says whether the crates pinned in `engine/crates.ini` on the branch are current. The bot never changes them: update one on the branch before starting its build, or leave it ([Content blocking](content-blocking.md#the-crates)). Nothing else watches them.
- **Conflicts.** When the pull request conflicts with `main`, GitHub runs no CI on it, and the description says so: merge `main` into the branch.
- **A leftover branch.** If `engine-update` exists with no open pull request, the bot deletes it when every commit on it is the bot's, and otherwise stops and names it, for the author to delete or rename.

A patch-level update usually needs nothing more. For a new major, or when the patch check names a macOS patch, do these on the `engine-update` branch:

1. **Sync the files copied from ungoogled-chromium-macos** with the tag the pull request follows: `engine/downloads-arm64.ini`, `engine/retrieve_and_unpack_resource.py`, `engine/flags.macos.gn`, the patches in `engine/patches/ungoogled-chromium-macos/` (add and remove them in `engine/patches/series` as its own series does), and any change to the toolchain steps of its `build.sh` and `build_crubit.sh`, which `build.sh`'s `configure` stage ports. The pull request stays a draft until its patches are synced.
2. **Keep the download hashes.** Every download in `engine/downloads*.ini` must declare a hash: `engine/retrieve_and_unpack_resource.py` refuses a file with a download that has none. Upstream pins no hash for `[rust]` and `[rustc-dev]`, so keep Clair's `sha256` lines when syncing and update them with the version: each is the one rust-lang publishes beside the archive, at its URL with `.sha256` appended.
3. **Check the SDK.** The Xcode that ungoogled-chromium-macos's CI builds that tag with (`BASE_XCODE_PATH` in its `.github/scripts/github_prepare_xcode.sh`) has the newest SDK known to work with that Chromium. When its major version differs from `engine/macos-sdk-major`, set the file to it, or note in the pull request why Clair stays. Confirm the SDK version that Xcode ships, not assuming it matches Xcode's, and that the runner has it.
4. **Grep the new Chromium for `IDC_TAB_MENU`** (`chrome/browser/app_controller_mac.mm`, `chrome/browser/ui/cocoa/`). Clair deletes Chromium's Tab menu at start-up, and Chromium's code that looks it up today handles its absence. A new user that doesn't check for nil would crash when a window becomes main, which the patch check can't see.
5. **Check whether Chromium turned `kVerifyMTCs` on by default.** Chromium registers the certificate data's fast-push component (`oaanfgijljhkdknnacjidbpmmgnghhjj`) only when it is, and the update-check filter in `engine/patches/clair/restore-web-store.patch` lets through only CRLSet and the PKI metadata component, so the fast-push one would silently stay unfetched until the filter adds it.
6. **Grep for new reads of the outer bundle's version.** Packaging writes Clair's version into the app's `Info.plist` while the engine keeps Chromium's. On Chromium 156 no read of the outer bundle's `CFBundleShortVersionString` or `CFBundleVersion` needed a patch: the framework is found from the compiled-in version, `FileVersionInfo` and Crashpad read the framework's own plist, `UpgradeDetector` gets the compiled-in version because `enable_updater` is false, and app shims fall back to `Versions/Current`.
7. **Check `adblock`'s dependencies against the new tree.** Its crates use the ones Chromium has where they can. Compare the `//third_party/rust/…` paths in `engine/overlay/third_party/rust/*/*/BUILD.gn` and in `engine/overlay/components/clair_content_blocking/rust/BUILD.gn` with the new tree's `third_party/rust/`: a crate it dropped or moved to another epoch shows only when the engine compiles ([Content blocking](content-blocking.md#the-crates)). The pull request's "Rust crates" line says whether `adblock` has a new release, or a pinned crate an advisory: decide there whether to take it in this build.
8. **Look for new callers that create a browser without asking,** which would crash while onboarding shows ([Onboarding](native-window.md#onboarding)).
9. **Check two things by hand on the built engine,** which no test guards. Drag the window from the top of a page: it relies on `RenderWidgetHostViewCocoa` hit-testing the window's content view for every mouse event and setting the cursor through `NSCursor`. Then drag the scrollbar's thumb down from the top of a long page, which must scroll the page and leave the window: `engine/patches/clair/scrollbar-under-pointer.patch` reports the scrollbar from Blink's `EventHandler`. And open a Chrome Web Store page, whose fixes (`engine/overlay/components/clair_store_fixups`) fail open when the store changes its page: the button reads "Add to Clair", no "Switch to Chrome" banner or popup shows, installing asks in Clair's dialog and pins the extension, and an installed store extension updates.

The bot moves only the pin. Having it also copy ungoogled-chromium-macos's files, keeping Clair's edits to them, was put off until the pin-only bot had run through a major.

To move the pin by hand, for a tag the bot doesn't follow: ungoogled-chromium-macos doesn't tag every version, and the bot follows only the newest tag, so a security tag for the old Chromium major is never offered once a newer major is tagged:

```sh
git -C ungoogled-chromium fetch --tags
git -C ungoogled-chromium checkout <new tag>
git add ungoogled-chromium
```

### The engine update App

A pull request opened with a workflow's own token starts no checks, and that token can't change a pull request's draft state. So `engine-update.yml`, and `engine-update-status.yml` for the draft state only, act as a GitHub App. `bundled-lists.yml` uses the same one for its own pull request ([Content blocking](content-blocking.md#refreshing-what-ships-in-the-app)). Nothing simpler held up: starting `ci.yml` with `workflow_dispatch` gives the required merge gate a second trigger path, running the patch check inside the scheduled workflow leaves the pull request without its required checks until it's closed and reopened, and a personal token expires and acts as the owner.

- **Installed on** this repository only, with the repository permissions "Contents: read and write" and "Pull requests: read and write".
- **Its credentials** are in the `engine-update` environment: the client ID (the variable `ENGINE_UPDATE_APP_CLIENT_ID`) and the private key (the secret `ENGINE_UPDATE_APP_PRIVATE_KEY`). The environment's deployment branches are limited to `main`, so only workflows running from `main` can make the App's token.
- **What it can't do.** `main`'s ruleset still requires the merge gate from the App, and the App has no access to the `release` environment.
- **Replacing the key.** Generate a new one in the App's settings, update the secret and delete the old key.

## The engines repository

Engines are published to [`clairbrowser/engine`](https://github.com/clairbrowser/engine), a public repository that holds a README, one workflow (`prune.yml`) and the engine prereleases. This repository's releases and tags are app releases only. Anyone can read an engine, so a fork's quality checks and `scripts/run-local.sh` find the engines built here.

- **Publishing.** The Mac only builds, and no job on it holds a credential that can write to either repository. It hands the packaged engine to hosted jobs as the workflow artifact `engine-<key>`, kept for 3 days. A hosted Mac smoke-tests it, since that needs a login session the self-hosted runner doesn't have, and a hosted job then publishes the same artifact as a GitHub App ([The engine publish App](#the-engine-publish-app)). The release is a draft until every asset is uploaded, so an engine is either complete or not found.
- **Where an engine came from.** Its tag points at `clairbrowser/engine`'s own branch, because the source commit isn't in that repository. Its release notes and `engine.json` name the commit of this repository it was built from.
- **When the smoke test or publishing fails.** Nothing is published. Re-run the failed job (`gh run rerun <run> --failed`): it finds its run's artifact again and nothing is compiled. Once the artifact is gone, start `engine.yml` again: the Mac packages the engine again, without compiling while its workspace still holds that key's finished engine.
- **Pruning.** `clairbrowser/engine`'s `prune.yml` runs after each engine is published, with this repository's `scripts/engine/prune-engines.sh --keep 20 --engine-repo clairbrowser/engine`. It keeps the 20 engines published last and any older one that `main` or an open pull request here needs. An engine built for a pull request that changes how the key is computed is kept only while it is among those 20. To see what a prune would delete: `gh workflow run prune.yml --repo clairbrowser/engine -f dry_run=true`. To get a deleted engine back, run `engine.yml` on its branch again.
- **Rebuilding a published engine.** `engine.yml` stops early when its key is published, so delete the engine first: `gh release delete chromium-engine-<key> --repo clairbrowser/engine --cleanup-tag --yes`.
- **The runner.** The self-hosted Mac is registered on `clairbrowser/clair` only, so `clairbrowser/engine`, where every external contributor's workflow runs need approval, can't send it jobs. Never register the runner for the organization.
- **Why a hosted job publishes.** Publishing from the Mac would send the App's private key to a persistent self-hosted machine on every build. `clairbrowser/engine` pulling finished artifacts with its own token needs no credential, but it can only poll on a schedule, which GitHub runs late and turns off after 60 days without activity. One repository with engines in GitHub Packages would need `oras` or hand-written registry calls on every runner. The repository itself exists because engine prereleases filled this one's releases and tags, and publishing here gave a workflow on the author's Mac a token that could write this repository's contents.

### The engine publish App

A workflow's own token can write only to its own repository, so `engine.yml`'s `publish` job acts as a GitHub App of its own:

- **Installed on** `clairbrowser/engine` only, with the repository permission "Contents: read and write" and no other. It isn't the engine update App, whose key can write to this repository.
- **Its credentials** are in this repository's `engine-publish` environment: the client ID (the variable `ENGINE_PUBLISH_APP_CLIENT_ID`) and the private key (the secret `ENGINE_PUBLISH_APP_PRIVATE_KEY`). Only the `publish` job names that environment, and the token it makes is limited to the `engine` repository's contents.
- **Open to every branch.** The environment allows every branch, so that an engine build started for a branch can publish: anyone who can push a branch here can publish an engine, as they can start `engine.yml`. Pull requests from forks never get an environment's secrets.
- **In a release.** `release.yml` calls `engine.yml` with `secrets: inherit`, because a job in a called workflow otherwise gets its environment's variables but not its secrets.
- **Pruning depends on it.** Because an App publishes the release, the event starts `prune.yml`; a workflow's own token starts no workflow.
- **Replacing the key.** Generate a new one in the App's settings, update the secret and delete the old key.

## Engine build times

Measured on the self-hosted Mac (M1 Pro, 32 GB, internal disk):

| Build | Time |
|---|---|
| Clean: fetch, prepare and configure, then a full compile (57,495 ninja actions) | about 4 hours: 9 min with `build/download_cache` already filled, then 3 h 58 min |
| Patch fix in place: a one-line change to one `.cc` file | 6 min 30 s from start to published |
| A run whose engine is already published | 12 s |

A patch fix that takes hours wasn't made in place. The Build step's log says why: `Can't update build/src in place: …` ([Updating a prepared tree in place](#updating-a-prepared-tree-in-place)), or `The macOS SDK changed; deleting out/Default to compile everything again.`

Besides the patched files, an in-place update copies `Assets.car`, which `actool` doesn't build byte for byte the same, and a few grit `__pycache__` files. Neither costs a noticeable rebuild.

## Engine workspace size

The workspace takes about 38 GB after a full compile: about half is the prepared source and half `build/src/out/Default`, with under 1 GB of downloads. A published engine's zip is 164 MB.

`engine.yml` allows 50 GB for a fresh tree (`FRESH_TREE_GB`) plus a 30 GB reserve, and only warns when a build may leave less than the reserve free: the estimate is generous for an incremental build. Only the disk guard stops a build, once free space falls below 10 GB. `.github/scripts/runner/runner-check.sh` gives the same warning with the same values, so change them in both files.

`build/base` shares its blocks with `build/src` through APFS and adds only the files Clair's layer changes, but `du` counts it in full: measure the workspace without it, as `engine.yml` does.
