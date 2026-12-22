# Spec Delta

## ADDED Requirements

### Requirement: Merge gate reuses a passed macOS job
A merge group SHALL skip a macOS job of the merge gate (the script tests, or the native layer's build and tests) only when a run already passed that job on a commit with the merge group's file tree and left a record of it that counts. Each of the two jobs SHALL be decided by itself. When no such run is found, or the lookup fails, the job SHALL run. A pull request's own merge gate SHALL always run both jobs, unless the change is documentation-only.

#### Scenario: Queued pull request whose merge already passed
- **WHEN** the merge gate of a pull request from this repository passed while `main` was where it is when the pull request is queued, so its merge group has the file tree those jobs tested, and both jobs left their records
- **THEN** the merge group runs neither macOS job of the merge gate, and its quality checks start without waiting for them

#### Scenario: Main moved after the pull request's run
- **WHEN** `main` gained a commit that changes files after the pull request's merge gate ran, so the merge group's file tree is one no run has tested
- **THEN** the merge group runs both macOS jobs

#### Scenario: Only one job passed before
- **WHEN** the pull request's run passed the script tests and left their record, and its native layer tests failed or were cancelled
- **THEN** the merge group skips the script tests and runs the native layer's build and tests

#### Scenario: Lookup fails
- **WHEN** the merge group can't list the records or read a run, as when GitHub's API fails or limits it
- **THEN** the job runs, with a warning in the log

#### Scenario: Merge group queued again
- **WHEN** a merge group passed its macOS jobs, which left their records, and failed its quality checks, and the pull request is queued again with `main` unchanged
- **THEN** the new merge group skips both macOS jobs

### Requirement: Passed macOS jobs are recorded by the tree they tested
A macOS job of the merge gate that passes SHALL be recorded under the file tree of the commit it checked out, which for a pull request is the merge of its branch into its base, not the branch's head. A record SHALL count only when its run is the merge gate's, for a pull request or a merge group of this repository, not of a fork, and the job concluded successfully in that run's latest attempt, whatever the run's other jobs did.

#### Scenario: Record can't be saved
- **WHEN** a macOS job passes and its record can't be saved
- **THEN** the job still passes, and a merge group with that file tree runs the job

#### Scenario: Branch head with the merge group's tree, tested on another merge
- **WHEN** the pull request's run tested the merge of its branch into a base that held changes the merge group doesn't have, though the branch's head has the merge group's file tree
- **THEN** the run's record names the tree it tested, not the branch head's, and the merge group runs both macOS jobs

#### Scenario: Job skipped in the earlier run
- **WHEN** the earlier run skipped its macOS jobs, as a draft's run or a documentation-only one does
- **THEN** it leaves no record, though the run passed

#### Scenario: Job failed when the run was started again
- **WHEN** a job passed in a run's first attempt, and failed when the run was started again
- **THEN** its record doesn't count

#### Scenario: Record from a fork or another workflow
- **WHEN** the only record for the merge group's tree was left by a fork's pull request run, or by a workflow other than the merge gate's
- **THEN** it doesn't count, and the job runs

## MODIFIED Requirements

### Requirement: Fast merge gate
Every pull request that is ready for review, and every merge group in `main`'s merge queue, SHALL run a merge gate on hosted runners that compiles no Chromium source. The gate covers the script tests, shellcheck, actionlint, strict OpenSpec validation, the Changie fragments, the appcast's XML, and the native layer's build and unit tests against the contract header. For a pull request that doesn't change the engine key, the gate SHALL finish within 10 minutes.

#### Scenario: Native-only pull request
- **WHEN** a pull request changes only the native layer's Swift sources
- **THEN** its checks finish within 10 minutes, and no job fetches Chromium source

#### Scenario: Merge group
- **WHEN** a pull request is added to `main`'s merge queue
- **THEN** the merge gate runs on its merge group's commit, but for a macOS job that already passed on that commit's file tree, and the queue merges it only if the gate passes there

### Requirement: Quality checks before merge
Each merge group in `main`'s merge queue SHALL run quality checks on hosted runners, on its own commit, and SHALL NOT merge unless they pass. They package the app from the published engine and the commit's native layer, run the static app checks, and run the automated runtime suite against the app. Every push to `main` SHALL also run them, and they MAY be started by hand on any branch. A failure on `main` SHALL be reported in an issue naming the commit, the failing tests and the run.

#### Scenario: Regression caught in the merge queue
- **WHEN** a queued pull request breaks a runtime test
- **THEN** its merge group's quality checks fail, it leaves the queue, and `main` doesn't change

#### Scenario: Regression on main
- **WHEN** a commit that reached `main` breaks a runtime test
- **THEN** the quality run for that commit fails, and an open `quality-failure` issue names the commit, the failing test and the run link

#### Scenario: Merge group's quality checks wait for the fast checks
- **WHEN** a merge group's merge gate runs
- **THEN** its quality checks start only once its script tests and native layer tests have passed, or been skipped for a documentation-only change or because they already passed on the merge group's file tree, so the merge group never uses more than three macOS runners at once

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

### Requirement: Merge gate verdict
One job of the merge gate SHALL pass only when each other job of the gate passed, or was skipped where the gate expects it to be. It SHALL be the required check for merging into `main`. A skipped macOS job SHALL count only when the job that decides what runs passed and said why: that the change is documentation-only, or, in a merge group, that a run already passed that job on the merge group's file tree.

#### Scenario: A job skipped after a failure
- **WHEN** a job of the merge gate is skipped because a job it needs failed
- **THEN** the merge gate fails, though GitHub counts the skipped job's own check as passed

#### Scenario: Deciding what changed fails
- **WHEN** the job that decides whether a change is documentation-only fails or is cancelled
- **THEN** the macOS jobs run, and the merge gate fails

#### Scenario: Quality checks skipped in the merge queue
- **WHEN** a merge group's quality checks are skipped because its engine check or one of its macOS jobs failed
- **THEN** the merge gate fails, and the merge group doesn't merge

#### Scenario: macOS job skipped for a passed run
- **WHEN** a merge group's macOS job is skipped, and the lookup found a run that passed that job on the merge group's file tree
- **THEN** the merge gate counts the job as passed, and still needs every other job, the quality checks among them

#### Scenario: macOS job skipped with no passed run
- **WHEN** a macOS job is skipped in a merge group whose lookup found no run for that job, found one only for the other job, or didn't finish, or in a pull request that isn't documentation-only
- **THEN** the merge gate fails
