# Spec Delta

## ADDED Requirements

### Requirement: Patch check leaves the Mac's steps to the engine build
The patch check SHALL need no Mac. It SHALL check that every logo it replaces has its place in the source, and SHALL NOT compile the app icon or fetch the macOS toolchains: the engine build does both, and a pull request can't merge without its engine.

#### Scenario: Icon set that doesn't compile
- **WHEN** a pull request changes the app icon set so that it no longer compiles, and every logo still has its place in the source
- **THEN** the patch check passes, and the pull request's engine build fails at the icon, so its engine is never published and it can't merge

#### Scenario: Toolchain download that doesn't match
- **WHEN** a pull request changes a macOS toolchain download so that its hash no longer matches
- **THEN** the patch check passes, and the pull request's engine build fails at that download, so its engine is never published and it can't merge

## MODIFIED Requirements

### Requirement: Fast merge gate
Every pull request, and every merge group in `main`'s merge queue, SHALL run a merge gate on hosted runners that compiles no Chromium source and runs no runtime test. A pull request's gate SHALL run on Linux only. A merge group's gate SHALL run the same jobs and, on at most two macOS runners, each job whose area changed. For a pull request that runs no patch check, the gate SHALL finish within 5 minutes.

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

#### Scenario: Pull request that changes a patch
- **WHEN** a commit is pushed to a pull request that changes a patch in `engine/patches/`, and its engine isn't published
- **THEN** the patch check runs on Linux, and no job runs on macOS for that push

### Requirement: Patch check for engine changes
A pull request that changes the engine key and a path the patch check applies SHALL also run a patch check on a Linux runner, unless its head commit's engine is published when the run starts. It applies both patch series, the overlay and domain substitution to the pinned source, without compiling. It SHALL try every patch in Clair's series and fail naming each one that does not apply. Such a pull request SHALL NOT merge until its engine is published and its patch check, if it ran, has passed.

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
