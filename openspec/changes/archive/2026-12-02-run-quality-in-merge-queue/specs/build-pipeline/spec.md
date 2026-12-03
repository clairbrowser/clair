# Spec Delta

## RENAMED Requirements

- FROM: `### Requirement: Quality checks after merge`
- TO: `### Requirement: Quality checks before merge`

## MODIFIED Requirements

### Requirement: Fast merge gate
Every pull request, and every merge group in `main`'s merge queue, SHALL run a merge gate on GitHub-hosted runners that compiles no Chromium source. The gate covers the script tests, shellcheck, actionlint, strict OpenSpec validation, the Changie fragments, the appcast's XML, and the native layer's build and unit tests against the contract header. For a pull request that doesn't change the engine key, the gate SHALL finish within 10 minutes.

#### Scenario: Native-only pull request
- **WHEN** a pull request changes only the native layer's Swift sources
- **THEN** its checks finish within 10 minutes, and no job fetches Chromium source

#### Scenario: Merge group
- **WHEN** a pull request is added to `main`'s merge queue
- **THEN** the merge gate runs on its merge group's commit, and the queue merges it only if the gate passes there

### Requirement: Quality checks before merge
Each merge group in `main`'s merge queue SHALL run quality checks on GitHub-hosted runners, on its own commit, and SHALL NOT merge unless they pass. They package the app from the published engine and the commit's native layer, run the static app checks, and run the automated runtime suite against the app. Every push to `main` SHALL also run them, and they MAY be started by hand on any branch. A failure on `main` SHALL be reported in an issue naming the commit, the failing tests and the run.

#### Scenario: Regression caught in the merge queue
- **WHEN** a queued pull request breaks a runtime test
- **THEN** its merge group's quality checks fail, it leaves the queue, and `main` doesn't change

#### Scenario: Regression on main
- **WHEN** a commit that reached `main` breaks a runtime test
- **THEN** the quality run for that commit fails, and an open `quality-failure` issue names the commit, the failing test and the run link

#### Scenario: Merge group's quality checks wait for the fast checks
- **WHEN** a merge group's merge gate runs
- **THEN** its quality checks start only once its script tests and native layer tests have passed, or been skipped for a documentation-only change, so the merge group never uses more than three macOS runners at once

#### Scenario: Merge group that fails the fast checks
- **WHEN** a merge group's script tests or native layer tests fail
- **THEN** its quality checks don't start, and the merge group doesn't merge

#### Scenario: Pull request before it is queued
- **WHEN** a pull request's merge gate has passed and no quality run has covered it
- **THEN** it can be added to the merge queue, without anyone starting the quality checks on its branch

#### Scenario: Runtime suite contents
- **WHEN** the quality checks run
- **THEN** the runtime suite covers at least: launch and page rendering, the Clair application menu items, the data directory and keychain item, a manual update check against local test appcasts, and session restore after a relaunch

#### Scenario: Native window coverage
- **WHEN** the quality checks run
- **THEN** the runtime suite also covers the native window's fundamentals: the window's structure, launch and session restore, the page shown in the card, tab selection, creation (at the top), closing and reordering in the sidebar, navigation controls, opening and switching tabs through the command bar, hiding and revealing the sidebar, a permission prompt with the sidebar shown and hidden, an extension action's popup, the downloads indicator, page full screen, and docked DevTools

### Requirement: Quality checks reuse a passed run
A merge group or a push to `main` SHALL skip the runtime suite and count as passed when a quality run has already passed on a commit with the same file tree, or, when it adds only documentation to its parent, on its parent's tree, found the same way. A merge group whose merge gate passed SHALL count as a quality run that passed on its commit. A release SHALL look for a passed run the same way.

#### Scenario: Merge through the merge queue
- **WHEN** a merge group's merge gate passes and the queue merges it
- **THEN** the quality run for the push to `main` finds the merge group's run, skips the suite, passes, and closes any open `quality-failure` issue, and a release of that commit finds the same run

#### Scenario: Queued branch that already passed
- **WHEN** a pull request whose quality checks passed on its branch is queued while its branch is up to date, so its merge group has the branch's file tree
- **THEN** the merge group's quality checks find the branch's run and skip the suite

#### Scenario: Merge of a branch that passed
- **WHEN** an up-to-date branch whose quality run passed is squash-merged, so `main` has the branch's file tree
- **THEN** the quality run for the merge commit finds the branch's run, skips the suite, passes, and closes any open `quality-failure` issue

#### Scenario: Merge of a branch that was behind
- **WHEN** a branch whose quality run passed is merged after other merges to `main`, so the merged commit's file tree is new
- **THEN** the merge group's quality checks, or the quality run for the merge commit when it bypassed the queue, run the whole suite

#### Scenario: Documentation-only merge
- **WHEN** a merge group or a merge to `main` changes only files under `openspec/` and `docs/`, and the quality checks passed on its parent
- **THEN** its quality checks skip the suite, run no macOS job, and pass

## ADDED Requirements

### Requirement: Merge gate verdict
One job of the merge gate SHALL pass only when each other job of the gate passed, or was skipped where the gate expects it to be. It SHALL be the required check for merging into `main`.

#### Scenario: A job skipped after a failure
- **WHEN** a job of the merge gate is skipped because a job it needs failed
- **THEN** the merge gate fails, though GitHub counts the skipped job's own check as passed

#### Scenario: Deciding what changed fails
- **WHEN** the job that decides whether a change is documentation-only fails or is cancelled
- **THEN** the macOS jobs run, and the merge gate fails

#### Scenario: Quality checks skipped in the merge queue
- **WHEN** a merge group's quality checks are skipped because its engine check or one of its macOS jobs failed
- **THEN** the merge gate fails, and the merge group doesn't merge

### Requirement: Documentation-only changes use no Mac in the merge gate
A pull request, merge group or push to `main` that changes only documentation (`openspec/`, `docs/`, `.changes/` and Markdown files at the repository root) SHALL run no merge gate job on macOS, and SHALL still run the OpenSpec validation and the Changie check.

#### Scenario: Documentation-only pull request
- **WHEN** a pull request, a merge group or a push to `main` changes only files under `openspec/` and `docs/`
- **THEN** no job of the merge gate runs on macOS, the OpenSpec validation and the Changie check run, and the merge gate passes only when every job that ran passed

#### Scenario: Documentation with code
- **WHEN** a pull request changes a file under `docs/` and a Markdown file under `native/`
- **THEN** the merge gate's macOS jobs run, as for any pull request that changes code

### Requirement: Quality runs started by hand on a branch
A quality run started by hand on a branch SHALL cancel an older run started by hand on that branch that is still running. No quality run on `main`, in the merge queue or in a release SHALL be cancelled by a newer one.

#### Scenario: Run started again on a branch
- **WHEN** the quality checks are started by hand on a branch while an earlier run started by hand on that branch is still running
- **THEN** the earlier run is cancelled

#### Scenario: Runs on main
- **WHEN** two pushes to `main` follow each other while the first one's quality run is running
- **THEN** both quality runs finish

### Requirement: Engine check in the merge queue
A merge group whose commit's engine key differs from `main`'s SHALL NOT merge until `chromium-engine-<key>` for that key is published. The merge queue SHALL NOT run the patch check.

#### Scenario: Two engine changes meet in the merge queue
- **WHEN** two queued pull requests each change engine inputs and each has its own engine published, but no engine is published for the key of the merge group that holds both
- **THEN** that merge group's engine check fails, naming the key and how to build it, and it doesn't merge
