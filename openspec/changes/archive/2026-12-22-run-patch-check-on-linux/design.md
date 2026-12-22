# Design

## Context

- `Patch check` runs `./build.sh fetch prepare` on GitHub's `xcode-27` runner, after `.github/scripts/runner/prepare-runner.sh` frees disk, selects Xcode and installs Homebrew tools. It takes 13 to 27 minutes: about 17 for the clone, 3.5 for pruning, 2 for the toolchains, 2 to 3 for the runner, and under 2 for everything Clair applies.
- `build.sh` exits unless `uname -m` is `arm64`. `ubuntu-latest` is `x86_64`.
- **Fetch.** `engine/retrieve_and_unpack_resource.py -g arm64` runs ungoogled-chromium's `clone.py`, which is Python and git. ungoogled's patch to gclient skips every cipd and GCS dependency and runs no hooks, and no git dependency in Chromium's `DEPS` has a condition on the host, so the clone is the same tree on Linux as on a Mac.
- **Toolchains.** `prepare` then runs the same script with `-p arm64`: it downloads, verifies and unpacks LLVM, Node.js, Rust and Crubit, links them, and looks for Go. The script picks its downloads file and the Rust folder names by host architecture, and `engine/` has only `downloads-arm64.ini`, so it fails on `x86_64`. It is an input of the base key (`base_key` in `build.sh`): changing it makes the next engine build start from fresh source and compile everything, about 4 hours.
- **The series needs no toolchain.** `engine/patches/` touches 152 paths, none under `third_party/llvm-build`, `third_party/rust-toolchain` or `third_party/node`. It has no rename, mode change, binary hunk, or file added or deleted.
- **The icon.** `engine/steps/replace-icon-resources.sh` checks every destination, then calls `compile-icon.sh`, which needs `actool`, `iconutil`, `sips` and `plutil`, then copies. Only `compile-icon.sh` needs a Mac. `compile-icon.test.sh` and `replace-icon-resources.test.sh` compile the real icon set with `actool`, in the macOS script tests.
- **`patch`.** `engine/steps/patch-no-fuzz.sh` runs whichever `patch` is first on `PATH`: Apple's on the Macs (nothing installs GNU patch on either), GNU patch 2.8 on `ubuntu-latest`.
- `engine-update-status.sh` reads `Patch check` by its name, and counts a cancelled one that ran for the job's `timeout-minutes` as timed out. Its default has to match `ci.yml`.
- The script tests are split by where the scripts run: `Linux script tests` runs seven tests on `ubuntu-latest`, and `Script tests` every other `*.test.sh` on a Mac, in the merge group.

## Goals / Non-Goals

**Goals:**
- A pull request's push starts no macOS job.
- The Linux check proves what the Mac one proved about the patches: both series, with no fuzz for Clair's, the overlay, the contract header, the rebranding, every logo destination, and domain substitution.
- The engine build on the self-hosted Mac runs exactly what it ran.
- The pull request shows the check passing on Linux for a real engine-key change, and failing when a patch is deliberately broken.

**Non-Goals:**
- Proving on Linux what only a Mac can: the icon compile, the Mac's own `patch`, its case-insensitive disk.
- Running the toolchain step on Linux.
- A new job, or a new condition on an existing one.

## Decisions

### D1. A patch-only mode in `build.sh`, chosen with `-c`

`./build.sh -c fetch prepare` is the patch-only mode. With `-c`:

- the arm64 check is skipped, so any host runs it;
- only the `fetch` and `prepare` stages are allowed, and `-k` is refused: there is no engine to update in place;
- `prepare` skips the toolchains (D2) and passes `--no-compile` to the logo step (D3);
- `prepare` marks the tree with `build/src/.clair_patch_only` in place of `.clair_prepared`. `prepare` refuses a tree with either mark, `update` starts from fresh source as it does for any tree without `.clair_prepared`, and `configure` and `compile` refuse a tree marked patch-only, which has no toolchains.

Without `-c`, no line of the Mac's path changes but the logo step's arguments, which are the same as before.

An option, not a test of the host: a Mac can run the same mode, the engine build can never fall into it, and Linux without `-c` still gets the plain refusal. A second script for Linux was rejected: the two would drift, and the check is only worth its name while it runs the code the engine build runs.

Before each series, `prepare` prints the `patch` it runs and its version, in both modes, so the check's log and the engine build's log each say which tool applied the patches.

### D2. The toolchains are left to the engine build

The patch-only mode doesn't run `retrieve_and_unpack_resource.py -p`. Nothing in Clair's layer reads the toolchains (see Context), so leaving them out changes no result of the steps that follow.

What is no longer checked on the pull request: that each download in `engine/downloads-arm64.ini` resolves, matches its hash and unpacks into the layout the script links. Those change only when that file or the script changes, by hand, for a new Chromium major. The engine build's `prepare` checks them about 10 minutes in.

Rejected: making the script run on Linux, which changes the base key (see Context); and a download-and-hash step with ungoogled's `downloads.py`, which costs 1.3 GB from three more hosts on every run and finds only a typo in a URL or a hash.

`prune-download-cache.py` still runs: it is portable, and on a fresh runner it finds nothing to delete.

### D3. `replace-icon-resources.sh --no-compile`

With `--no-compile`, the step reads `product-logos.txt`, checks every source and every destination, `Assets.car` and `app.icns` among them, and copies the logos. It doesn't call `compile-icon.sh` and leaves Chromium's `Assets.car` and `app.icns` in place.

The copies are kept, so the tree a patch-only `prepare` leaves differs from the engine build's only by those two files and the toolchains, which is what D8 compares.

### D4. The job

`Patch check` keeps its name, its `needs` and its condition, and runs on `ubuntu-latest`: check out with submodules, Python 3.13, two Python packages, then `./build.sh -c fetch prepare`.

`.github/scripts/runner/prepare-runner.sh` is deleted, and `CLAUDE.md`'s warning about running it on the self-hosted Mac with it. It freed disk on the hosted Mac, selected Xcode and installed Homebrew tools. The Linux runner needs none of that: the first run found 86 GB free, and the source tree takes 12 GB with its git objects, so nothing is removed. What is left is one step that installs `PySocks` and `httplib2` for gclient's gsutil, and the job prints the free disk before and after, for the day an image leaves less.

`merge-gate.sh`'s rules don't change: the patch check was never in its table, because the engine check needs it and fails unless it passed or was skipped.

### D5. The timeout

`timeout-minutes` drops from 60 to 30, in `ci.yml` and in `engine-update-status.sh`'s default, with its test: the job takes about 11 minutes on Linux (7 for the clone, 1.5 for pruning, 1 for Clair's layer), and 8 when a patch fails. On the Mac, 60 minutes allowed for a slow runner; a Linux runner starts at once and its time varies less.

### D6. The steps' tests run on Linux too

`patch-no-fuzz.test.sh`, `apply-overlay.test.sh`, `install-native-contract.test.sh` and `filter-domain-substitution.test.sh` join the Linux script tests' list. Their scripts now run on Linux in the patch check, with GNU patch and GNU tools, and the rule is that a script's test runs where the script runs. They keep running in the macOS script tests, because the engine build runs the same steps on the Mac. `linux_scripts` already covers `engine/steps/**`.

`patch-no-fuzz.test.sh` is the one that matters most: it pins that a changed outermost context line fails, which is what `--fuzz=0` means, on GNU patch, on every push that touches a script.

`replace-icon-resources.test.sh` stays on the Mac: most of it needs `actool`. Its new `--no-compile` cases run there with it.

### D7. The names

`Linux script tests` becomes `Script tests (Linux)` and `Script tests` becomes `Script tests (macOS)`. The job ids `linux-scripts` and `scripts` stay, so `merge-gate.sh`, its test and the `Merge gate` job's inputs don't change. No script finds either job by its name, and only `Merge gate` is a required check.

### D8. Proof, in the pull request's own runs

The pull request changes `build.sh`, so its engine key changes and its own pushes run the check. Each run is about 20 minutes, so they are planned:

1. **A pass.** The first push carries the whole change, and a temporary step that uploads a SHA-256 list of every file in the patched tree.
2. **A failure.** A push that changes one outermost context line of one Clair patch, which `patch`'s default fuzz would accept. The check must fail and name the patch on a `clair-patch-failed:` line.
3. **A pass on the final state.** A push that reverts the break, removes the temporary step and sets the timeout from the first two runs.
4. **The engine build** for the branch, in place. Its log gives the Mac's `patch` and its version.
5. **A comparison** of the list from run 1 with the engine build's `build/src`, read over the share, once the workspace's `build/engine_key` is this branch's key. Every file but the toolchains, `Assets.car`, `app.icns` and what the build itself writes must be identical: that shows the clone is the same on both hosts and that the two `patch` tools agree on today's series.

**What the runs showed** (pull request 503):

1. The first run failed, on two hunks GNU patch rejects and Apple's applies (D10).
2. With those rewritten, the check passed in 11 minutes with GNU patch 2.8: 7 for the clone, 1.5 for pruning, 1 for Clair's layer, 1 for the temporary list. The tree took 12 GB of the runner's 86 GB free.
3. With one outermost context line changed in `clair/no-extension-uninstall-page.patch`, it failed in under 8 minutes, after the series and before the overlay, naming that patch alone.
4. The final state passed in 8 minutes 53 seconds.
5. The engine build updated in place in 5 minutes, with Apple's patch (`patch 2.0-12u11-Apple`), and copied no file: the rewritten hunks produce the same source.
6. Of the 526,377 files in the Linux tree, 526,371 are byte for byte the Mac's, and none differs. The other six are the esbuild module that `configure` replaces with a link. The Mac's tree has 3,812 files more, all written by `configure` (the bindgen build and cargo's cache) but one `.DS_Store`. The toolchains, `Assets.car`, `app.icns`, `out/` and Python's caches were left out of the comparison.

### D9. Two diagrams

`docs/testing.md` gains a Mermaid flowchart of a pull request: a push's jobs, the merge group's, and the engine build as a side branch, since the engine check waits on it. `docs/releasing.md` gains one of a release: `Validate`, `Engine`, `Quality`, `Package`, `Publish`. A node is a job, and an arrow into it carries the condition under which it is skipped. Steps inside a job aren't drawn, but for a step with a condition of its own.

### D10. Two hunks rewritten for GNU patch

The first run on Linux failed on two Clair patches that the Mac applies: `restore-web-store.patch` (`protocol_serializer.cc`, three unchanged lines before its change and one after) and `space-shortcut-modifier.patch` (`global_keyboard_shortcuts_mac.mm`, four before and three after). With no fuzz, GNU patch applies a hunk that has fewer unchanged lines after its change than before it only at the end of a file; Apple's patch applies it anywhere. Of the series' 301 hunks, seven have unequal context: the other five passed, four because they end at their file's last line and one because its shorter side is the leading one.

Both hunks now have the same number of lines on each side, as `quilt refresh` writes them: two lines of context added to the first, one removed from the second. Neither changes what the patch does. `docs/building.md` says to let quilt write the hunks, and why.

The difference is on the safe side: Linux rejects what the Mac accepts, so the check can fail for a patch the engine would build, and never passes one because of it. Rejected: giving GNU patch fuzz, which would accept a changed context line, the thing `patch-no-fuzz.sh` exists to refuse.

## Risks / Trade-offs

- **A patch that GNU patch rejects and Apple's applies.** Found in the first run (D10): a hunk with fewer unchanged lines after its change than before. The check fails and names the patch, though the engine would build; `quilt refresh` fixes it.
- **A patch that GNU patch applies and Apple's rejects.** None is known. The pull request's check would pass, and the engine build would fail at `prepare`, before any compile. Nothing merges on a false pass, since the engine check needs the published engine. D8's comparison shows the two produce the same tree today, and the series has none of the forms where patch tools differ most (see Context). Installing GNU patch on the runner would remove the difference, and is the author's decision.
- **A clash that differs only in case.** Linux's disk is case-sensitive, so an overlay file or a patch whose path differs from a Chromium file only in case passes the check and fails on the Mac. Only the engine build covers it.
- **The icon and the toolchains are found later.** A broken icon set is found by the macOS script tests in the merge group, or by the engine build; a broken download by the engine build. Both are rare and neither can merge.
- **The engine key changes.** This change needs an engine build, in place, of a few minutes.
