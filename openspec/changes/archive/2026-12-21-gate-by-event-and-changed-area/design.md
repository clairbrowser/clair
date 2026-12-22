# Design

## Context

- `ci.yml` runs for `pull_request` (`opened`, `synchronize`, `reopened`, `ready_for_review`) and `merge_group`. Every job carried the condition "not a draft, or the branch is `engine-update`".
- Its `Changes` job ran `docs-only.sh`, and the two macOS jobs, `Script tests` and `Native layer build and tests`, ran for both events unless the change was documentation-only. `Native layer build and tests` also built the runtime suite and the probe, to keep them compiling.
- `Patch check` (macOS, about 20 minutes) ran for a pull request whose engine key differs from its base's and whose engine isn't published. `Engine check` needs it and fails unless it passed or was skipped.
- `engine-update-status.yml` runs after each CI run on `engine-update` and marks the pull request ready when `Engine key` passed and `Patch check` passed or was skipped. It marks it ready with a GitHub App's token, so the `ready_for_review` event started `ci.yml` again on the same commit: a second patch check, and a second run of both macOS jobs.
- `engine.yml`'s `recheck` job re-runs a pull request's failed `Engine check` once the engine is published. It finds the job among the commit's check runs with `filter=latest`.
- `main`'s ruleset requires one check, `Merge gate`, and a merge queue. GitHub counts a skipped required check as passed, and uses the newest check run of that name on a commit.
- The organization runs at most 5 hosted macOS jobs at once.

## Goals / Non-Goals

**Goals:**
- Whether a job runs can be read in one table, from the event and the changed paths, with no skips layered on each other.
- A pull request's pushes build nothing on a Mac.
- A merge group runs only the macOS jobs its change calls for, two at most.
- A change to documentation, specs, release notes or the appcast uses no Mac.
- The engine update pull request is checked once per commit.
- `Merge gate` stays the one required check, and no job passes it by being skipped after a failure.

**Non-Goals:**
- Finding a native build failure before the merge queue. The local checks do that.
- Changing any runner label, the self-hosted Mac's jobs or `engine.yml`'s smoke test.
- Moving the patch check, or any script test, to Linux.

## Decisions

### D1. Jobs by event

| Job | Runner | `pull_request` | `merge_group` |
|---|---|---|---|
| `Changes` | Linux | always | always |
| `Lint` | Linux | always | always |
| `Linux script tests` | Linux | `linux_scripts` | `linux_scripts` |
| `Engine key` | Linux | always | always |
| `Patch check` | macOS | `patch`, and the engine isn't published | never |
| `Engine check` | Linux | always | always |
| `ClairUI tests` | macOS | never | `native` |
| `Script tests` | macOS | never | `mac_scripts` or `runtime_build` |
| `Merge gate` | Linux | always | always |

Each path-filtered job needs `Changes` and has one condition, such as `github.event_name == 'merge_group' && needs.changes.outputs.native == 'true'`. A job that needs a failed job is skipped, so when `Changes` fails none of them runs, and the gate fails on `Changes` (D3). Before, a failed `Changes` ran the macOS jobs; that spent Macs on a run that couldn't pass.

The table is written three times, on purpose: as the comment at the top of `ci.yml`, as the jobs' conditions, and in `merge-gate.sh`, which fails the gate when the jobs' results disagree with it.

Alternative: **keep the macOS jobs on pull requests and skip them in the merge queue when a run already passed on the same file tree.** An earlier commit of this pull request did that, with a record per job and tree. It was dropped: what a merge group would run depended on what `main` had done since the pull request's run, which nobody can read from the pull request.

### D2. One path map

`.github/scripts/merge-gate/changed-areas.sh` reads the changed paths and prints `<area>=true` or `<area>=false` for each area. `Changes` appends its output to the job's outputs.

| Area | Paths | Job |
|---|---|---|
| `native` | `native/**`, `resources/icon/logo-mono-large.svg`, `resources/icon/logo-mono-tile.svg`, `scripts/package/fetch-sparkle.sh`, `scripts/check-localization.sh` | `ClairUI tests` |
| `patch` | `engine/**` but for `*.test.sh`, `resources/icon/**`, `ungoogled-chromium`, `build.sh`, `native/ClairHost.h` | `Patch check` |
| `mac_scripts` | `scripts/**`, `.github/scripts/**`, `engine/steps/**`, `engine/overlay/**`, `resources/**`, `package.sh`, `.changie.yaml`, `native/ClairHost.h` | `Script tests` |
| `linux_scripts` | `.github/scripts/**`, `scripts/**`, `engine/steps/**` | `Linux script tests` |
| `runtime_build` | `tests/runtime/ClairRuntimeTests*` | `Script tests`, its compile step |

- **What the areas were checked against.** `patch`: what `./build.sh fetch prepare` reads, which includes `resources/icon/`, for the logos it puts in place of Chromium's; that folder was added to the author's list. `native`: the ClairUI project bundles the two logos, and its scheme's pre-action runs `fetch-sparkle.sh`. `mac_scripts`: the paths the script tests read outside their own folders, which are `resources/` (icons, the DMG's files), `engine/overlay/` (`order-key.test.sh` compiles it), `native/ClairHost.h`, `package.sh`, and `.changie.yaml`, which the release scripts' tests copy; the last was added to the author's list for that reason.
- **A workflow counts as every area.** A change under `.github/workflows/` can change what any job does.
- **Areas overlap** where a file matters to several jobs: `native/ClairHost.h` is in `native`, `patch` and `mac_scripts`.
- **A path git quoted** (a name with a tab or a newline) can't be matched, so it counts as every area.
- **No range to compare.** `changed-areas.sh --all` prints every area as true. `Changes` uses it when the event gives no usable base and head.
- **Paths are listed without rename detection**, so moving a file out of an area still lists its old path.
- **Known gaps, left as they are.** `version.txt`, `.sparkle/` and `tests/runtime/update-key/` are read by a few script tests and are in no area: only a release changes the first two, past the gate, and the third never changes. `tests/runtime/run.sh`, `server.py` and `pages/` are in no area: `Lint` checks `run.sh`, and the nightly run is their test.

- **A new top-level file or folder has to be placed.** `changed-areas.test.sh` lists the repository's tracked top-level entries, and the children of `tests/` and `.github/`, and fails when one is in no area and isn't in its list of paths deliberately in none. It also fails when an entry of that list is in an area or no longer exists. Otherwise the map fails open: a folder nobody listed would start no job, and nobody would be told.

The map is a shell script with one `case` per area, not a third-party action: it is tested with the gate's other scripts and reads the same on both events.

### D3. The verdict

`merge-gate.sh --event <event> --area <area>=<true|false|>... <job>=<result>...` holds D1's table for the jobs the gate needs (`Engine key` and `Patch check` are judged by `Engine check`, which needs them). For each job:

- **always:** it must have passed.
- **never** (a macOS job on a pull request): it must have been skipped. One that ran fails the gate even if it passed, so a condition that drifts from the table is caught by the first pull request.
- **by area:** passed when the area changed, skipped when it didn't. `Script tests` goes by two areas, and runs when either changed. When `Changes` said nothing (it failed, was cancelled, or gave no value), the job must have passed, so a skip fails.

It refuses a missing or unknown job, area, event or result.

### D4. The patch check, by area

`Patch check` needs `Changes` and `Engine key`, and runs for a pull request when `patch` changed, the engine key differs from the base's, and that key's engine isn't published. A change that moves the key without touching `patch` (`engine-key.sh` itself) starts no patch check: `Engine check` still fails until its engine is published, and the engine build applies everything.

`Engine check` is unchanged: it accepts a patch check that passed or was skipped, then looks for the engine.

A skipped patch check used to mean one thing to `engine-update-status.sh`: the engine was already published. It can now also mean that `Changes` failed. The script reads the `Changes` job's result as it reads `Engine key`'s, and returns the pull request to draft, with a comment linking the job, when it didn't pass.

### D5. Drafts, and no run on "ready for review"

`ci.yml` no longer listens for `ready_for_review`, and no job has a draft condition. A draft runs the same jobs as any pull request on each push; marking it ready starts nothing, because its last push was checked.

The draft rule existed to keep a work in progress from holding Macs. A pull request's pushes now hold none, but for the patch check, so the rule had one thing left to save, and it cost: a condition on every job that named a branch, and the engine update pull request's second run.

Alternatives for the second run alone:
- **Skip every job when the event is `ready_for_review` on `engine-update`.** The run still exists, with every job skipped, `Merge gate` included. GitHub counts that as passed and takes the newest check run, so the pull request would show a passed gate over a failed engine check. `engine.yml`'s `recheck` would then find a skipped `Engine check` as the latest and never re-run the real one. `engine-update-status.sh` would also read that run's skipped `Engine key` as a failure and return the pull request to draft.
- **Skip only the patch check on that event.** The gate stays honest, but the Linux jobs still run twice, and the condition would also apply when a person marks the pull request ready over a failed patch check.

What it costs: a draft that changes `patch` runs the patch check on each push, about 20 minutes of one Mac, where it ran none before. A newer push cancels the older run.

### D6. Two macOS jobs, and Lint's project check

The gate has two macOS jobs, because the runners they are to move to give two machines at once: a third job would wait for one of the others.

- **`ClairUI tests`**, renamed from `Native layer build and tests`: the build of `ClairUI`, its unit tests and the localization check, for `native`.
- **`Script tests`** has two parts, each with a step condition for its own area. The script tests run when `mac_scripts` changed. Then "Compile the runtime tests" runs when `runtime_build` changed: it builds `ClairRuntimeTests` for testing, after `runtime-test-group.test.sh`, which checks that every class the suite's groups name exists in the sources. That test is also one of the script tests, but those run only when a script changes, and a renamed test class changes none. The compile used to sit at the end of the native job; it is here because this is the short job, so it adds nothing to the gate's time. It comes after the script tests, because Xcode's tools can unmount the disk images those tests build.
- **The verdict sees jobs, not steps.** It checks that `Script tests` ran when either area changed; that the right step ran inside it is left to the two step conditions.
- **The probe's build**, which also ran at the end of the native job, is gone, with `launch-clair.test.sh`, the one test of the probe's scripts: the probe is a development tool that nothing ships, and whoever changes it builds it to use it. `tests/probe/` is in no area; `Lint` still shellchecks its scripts.
- **The check that `native/ClairUI.xcodeproj` holds `project.xcproj` and no `project.pbxproj`** needs no Mac, and moves to `Lint`.

Alternative: **a job of its own for compiling the runtime tests.** It would have one condition and show by name in the checks, and it would be a third Mac job.

## Risks / Trade-offs

- **A native failure is found in the merge queue.** A pull request whose Swift doesn't build shows a passed gate until it is queued, then leaves the queue. The local checks (`CLAUDE.md`, "Local checks") are the only earlier signal.
- **A passed gate on a pull request says less than it did.** It means the Linux checks passed.
- **The path map can miss a dependency.** A job that reads a file outside its area won't run when only that file changes. D2 lists what was checked and the gaps left open; a new dependency has to be added to the map with it.
- **`ClairUI tests` has 25 minutes,** up from 20: it takes 13 to 16 on a hosted Mac, and it is now the merge group's only run of the unit tests.
- **Drafts cost Linux minutes,** and a Mac for the patch check when they change `patch`.
