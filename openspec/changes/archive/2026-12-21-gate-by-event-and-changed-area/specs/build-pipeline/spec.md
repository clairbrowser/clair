# Spec Delta

## REMOVED Requirements

### Requirement: Draft pull requests run no merge gate
**Reason**: Replaced by "Drafts run the merge gate, and marking one ready starts no run". A pull request's gate no longer builds on a Mac, so a draft has little to save, and starting the gate when a pull request is marked ready checked the engine update pull request twice on one commit.
**Migration**: None. A draft's pushes are checked like any pull request's.

### Requirement: Documentation-only changes use no Mac in the merge gate
**Reason**: Replaced by "Merge gate jobs run by changed area". One path map says which paths each job owns; a change to documentation is a change in no area.
**Migration**: None. A documentation-only change still runs no macOS job.

## ADDED Requirements

### Requirement: Drafts run the merge gate, and marking one ready starts no run
A draft pull request SHALL run the same merge gate jobs as any other pull request, on each push. Marking a pull request ready for review, or returning it to draft, SHALL start no merge gate run.

#### Scenario: Push to a draft
- **WHEN** a commit is pushed to a draft pull request
- **THEN** the merge gate runs for it as for any pull request

#### Scenario: Draft marked ready
- **WHEN** a draft pull request is marked ready for review with no new push
- **THEN** no merge gate run starts, and the checks of its last push stand

#### Scenario: Engine update marked ready
- **WHEN** the engine update pull request's patch check passes and the bot marks the pull request ready for review
- **THEN** no merge gate run starts for that commit again, and its engine check still fails until the engine is published

### Requirement: Merge gate jobs run by changed area
A job of the merge gate that belongs to an area SHALL run only when the run's event calls for it and the change touches a path in that area. One path map SHALL say which paths belong to each area. A change to a workflow SHALL count as every area. A change that touches no area SHALL run no job on macOS, and SHALL still run the OpenSpec validation and the Changie check.

#### Scenario: Documentation-only change
- **WHEN** a pull request or a merge group changes only files under `openspec/`, `docs/` and `.changes/`
- **THEN** no job of the merge gate runs on macOS, the OpenSpec validation and the Changie check run, and the merge gate passes only when every job that ran passed

#### Scenario: Release files and translation config
- **WHEN** a merge group changes only `.sparkle/appcast.xml`, `version.txt` or `crowdin.yml`
- **THEN** no job of the merge gate runs on macOS

#### Scenario: Documentation with code
- **WHEN** a merge group changes a file under `docs/` and a Markdown file under `native/`
- **THEN** the `native` area counts as changed, and the native layer's build and tests run

#### Scenario: Native layer change
- **WHEN** a merge group changes only Swift sources under `native/`
- **THEN** it runs the native layer's build and tests, and neither the macOS script tests nor the compiling of the runtime tests

#### Scenario: Runtime test change
- **WHEN** a merge group changes only files under `tests/runtime/ClairRuntimeTests`
- **THEN** the script tests' job compiles the runtime tests and checks that every test class the suite's groups name exists, without running the script tests, and the native layer's build and tests don't run

#### Scenario: Probe change
- **WHEN** a merge group changes only files under `tests/probe/`
- **THEN** no job of the merge gate runs on macOS: the probe is a development tool that nothing builds or tests

#### Scenario: Script change
- **WHEN** a pull request changes a script under `scripts/`
- **THEN** the Linux script tests run for the pull request, and the macOS script tests run in its merge group

#### Scenario: Workflow change
- **WHEN** a merge group changes a file under `.github/workflows/`
- **THEN** every area counts as changed, and every macOS job of the gate runs

#### Scenario: New top-level folder
- **WHEN** a change adds a top-level folder that is in no area and isn't listed as deliberately in none
- **THEN** the path map's test fails and names the folder

#### Scenario: Changed paths can't be listed
- **WHEN** a run's event gives no base and head to compare
- **THEN** every area counts as changed

## MODIFIED Requirements

### Requirement: Fast merge gate
Every pull request, and every merge group in `main`'s merge queue, SHALL run a merge gate on hosted runners that compiles no Chromium source and runs no runtime test. A pull request's gate SHALL run on Linux only, but for the patch check. A merge group's gate SHALL run the same jobs and, on at most two macOS runners, each job whose area changed. For a pull request that runs no patch check, the gate SHALL finish within 5 minutes.

#### Scenario: Native-only pull request
- **WHEN** a pull request changes only the native layer's Swift sources
- **THEN** its checks finish within 5 minutes, no job runs on macOS, and no job fetches Chromium source

#### Scenario: Merge group
- **WHEN** a pull request is added to `main`'s merge queue
- **THEN** the merge gate runs on its merge group's commit, with the macOS jobs its change calls for, and the queue merges it only if the gate passes there

#### Scenario: Merge group runs no runtime test
- **WHEN** a merge group's merge gate passes
- **THEN** the queue merges it without packaging the app or running the runtime suite

#### Scenario: What the gate covers
- **WHEN** the merge gate has run for a pull request and for its merge group, and the change touches every area
- **THEN** it has covered shellcheck, actionlint, strict OpenSpec validation, the Changie fragments, the appcast's XML, the native project's format, the engine check and the Linux script tests in both runs, and, in the merge group, the native layer's build and unit tests against the contract header, the macOS script tests, and the compiling of the runtime tests

#### Scenario: Merge group that changes every area
- **WHEN** a merge group changes Swift sources, scripts and runtime tests
- **THEN** it holds two macOS runners: one builds and tests the native layer, and the other runs the script tests and then compiles the runtime tests

#### Scenario: Pull request that changes every area
- **WHEN** a commit is pushed to a pull request that changes Swift sources, scripts and runtime tests
- **THEN** no job builds or tests them on macOS for that push

### Requirement: Patch check for engine changes
A pull request that changes the engine key and a path the patch check applies SHALL also run a patch check on a hosted runner, unless its head commit's engine is published when the run starts. It applies both patch series, the overlay and domain substitution to the pinned source, without compiling. It SHALL try every patch in Clair's series and fail naming each one that does not apply. Such a pull request SHALL NOT merge until its engine is published and its patch check, if it ran, has passed.

#### Scenario: Patch no longer applies
- **WHEN** a pull request bumps the ungoogled-chromium tag and one Clair patch no longer applies
- **THEN** the patch check fails and names that patch

#### Scenario: Several patches no longer apply
- **WHEN** a pull request bumps the ungoogled-chromium tag and three patches in `engine/patches/series` no longer apply
- **THEN** one run of the patch check fails and names all three

#### Scenario: Context around a patch changed
- **WHEN** one context line of a patch in `engine/patches/series` no longer matches the source, including a hunk's outermost line
- **THEN** the patch check fails and names that patch, because Clair's series is applied with no fuzz

#### Scenario: Engine not yet built
- **WHEN** an engine pull request's patch check passes but its engine has not been published
- **THEN** the engine check fails with a message naming the key and the command to build it, and the pull request can't merge

#### Scenario: Engine already published
- **WHEN** a pull request changes the engine key and `chromium-engine-<key>` is already published for its head commit's key
- **THEN** the patch check is skipped and the engine check passes

#### Scenario: Icon change
- **WHEN** a pull request changes an icon the engine compiles in, and its engine isn't published
- **THEN** the patch check runs, and fails if a logo it replaces has no place in the source

#### Scenario: Engine key changed by another input
- **WHEN** a pull request changes only how the engine key is worked out, so its key changes, and nothing under `engine/` but tests or under `resources/icon/`, nor the `ungoogled-chromium` pin, `build.sh` or `native/ClairHost.h`
- **THEN** the patch check is skipped, and the engine check fails until its engine is published

### Requirement: Verdict of the merge gate
One job of the merge gate SHALL pass only when each other job of the gate did what the run's event and the changed areas call for: passed where it should run, and was skipped where it shouldn't. It SHALL be the required check for merging into `main`.

#### Scenario: A job skipped after a failure
- **WHEN** a job of the merge gate is skipped because a job it needs failed
- **THEN** the merge gate fails, though GitHub counts the skipped job's own check as passed

#### Scenario: Deciding what changed fails
- **WHEN** the job that maps the change to areas fails or is cancelled
- **THEN** no job that runs by area runs, and the merge gate fails

#### Scenario: macOS jobs skipped for a pull request
- **WHEN** a pull request changes Swift sources and scripts, its macOS jobs are skipped, and its Linux jobs passed
- **THEN** the merge gate passes

#### Scenario: macOS job skipped though its area changed
- **WHEN** a merge group changes Swift sources and its native layer build and tests are skipped
- **THEN** the merge gate fails

#### Scenario: Job with two areas skipped
- **WHEN** a merge group changes only runtime tests, and the script tests' job, which compiles them, is skipped
- **THEN** the merge gate fails

#### Scenario: Job that ran where it shouldn't
- **WHEN** a macOS job of the gate runs for a pull request, or in a merge group whose change doesn't touch its area
- **THEN** the merge gate fails, whatever the job's result

### Requirement: Engine update pull request follows the patch check
After each merge gate run on the engine update pull request's head commit, the pull request SHALL be ready for review when its patch check passed or was skipped, and a draft when it failed or timed out, or when it was skipped because a job it needs failed. One comment SHALL be kept up to date: after a failure it lists every Clair patch that does not apply, and after a pass it gives the command that builds the engine. A result for a commit that is no longer the head SHALL change nothing.

#### Scenario: Every patch applies
- **WHEN** the patch check passes on a draft engine update pull request
- **THEN** the pull request is marked ready for review, and its comment gives the command to build the engine

#### Scenario: Patches fail
- **WHEN** the patch check fails on an engine update pull request because two Clair patches don't apply
- **THEN** the pull request is a draft, and its comment names both patches

#### Scenario: Owner pushes a fix
- **WHEN** the owner pushes a commit that makes the last failing patch apply
- **THEN** once that commit's patch check passes, the pull request is marked ready for review with no further action from the owner

#### Scenario: A fix breaks a patch
- **WHEN** a push to a ready engine update pull request makes a patch fail
- **THEN** the pull request returns to draft, and its comment names that patch

#### Scenario: Failure outside the patches
- **WHEN** the patch check fails before or after the patch series, for example while fetching the source
- **THEN** the pull request is a draft, and its comment says the check failed at another step and links to its log

#### Scenario: Result for an old commit
- **WHEN** a merge gate run finishes for a commit that a later push replaced
- **THEN** the pull request's state and comment do not change

#### Scenario: Patch check skipped without checking
- **WHEN** the job that maps the change to areas fails on the engine update pull request, so its patch check is skipped
- **THEN** the pull request is a draft, and its comment says what the commit changes couldn't be worked out and links to that job
