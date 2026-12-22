# Spec Delta

## REMOVED Requirements

### Requirement: Quality checks before merge
**Reason**: Replaced by "Quality checks run nightly" and "A failed nightly run retries once, then reports". The quality checks no longer run in the merge queue or for a push to `main`, so its scenarios about merge groups go; its two scenarios about what the suite covers move to "Quality checks run nightly" unchanged.
**Migration**: None for users. A pull request merges on the merge gate alone; run `gh workflow run quality.yml --ref <branch>` to check a branch before merging it.

### Requirement: Quality checks reuse a passed run
**Reason**: Replaced by "Nightly run reuses a passed quality run". No merge group or push runs the quality checks, and a merge group's passed merge gate no longer counts as a passed quality run.
**Migration**: None for users. A release whose commit only a merge group's run covered runs the suite itself.

### Requirement: Merge gate verdict
**Reason**: Replaced by "Verdict of the merge gate", which keeps its text and drops the scenario about quality checks skipped in the merge queue: the gate has no quality job.
**Migration**: None.

## ADDED Requirements

### Requirement: Quality checks run nightly
The quality checks SHALL run on hosted runners every night, on the latest commit of `main`, and MAY be started by hand on any branch. They package the app from the published engine and the commit's native layer, run the static app checks, and run the automated runtime suite against the app. No pull request, merge group or push SHALL start them: they gate releases, not merges.

#### Scenario: Nightly run
- **WHEN** the night's scheduled time comes and `main` holds code that no passed quality run covers
- **THEN** the quality checks run on `main`'s latest commit

#### Scenario: Pull request merged
- **WHEN** the merge queue merges a pull request that changes code
- **THEN** no quality run starts for its merge group or for the push to `main`, and the next nightly run covers it together with whatever else merged that day

#### Scenario: Branch checked before merging
- **WHEN** the quality checks are started by hand on a pull request's branch
- **THEN** they run on that branch's latest commit, and the pull request can merge whatever their result

#### Scenario: Runtime suite contents
- **WHEN** the quality checks run
- **THEN** the runtime suite covers at least: launch and page rendering, the Clair application menu items, the data directory and keychain item, a manual update check against local test appcasts, and session restore after a relaunch

#### Scenario: Native window coverage
- **WHEN** the quality checks run
- **THEN** the runtime suite also covers the native window's fundamentals: the window's structure, launch and session restore, the page shown in the card, tab selection, creation (at the top), closing and reordering in the sidebar, navigation controls, opening and switching tabs through the command bar, hiding and revealing the sidebar, a permission prompt with the sidebar shown and hidden, an extension action's popup, the downloads indicator, page full screen, and docked DevTools

### Requirement: A failed nightly run retries once, then reports
A nightly quality run whose first attempt fails SHALL have its failed jobs run once more, without anyone starting them. Its result SHALL be reported in the `quality-failure` issue only once no retry remains: a failure opens the issue, or adds to the open one, and a pass closes it. A run started by hand SHALL NOT be retried, and SHALL report to the issue only when asked to.

#### Scenario: Regression on main
- **WHEN** a commit that reached `main` breaks a runtime test, and the nightly run fails in its first attempt and again when its failed jobs are re-run
- **THEN** an open `quality-failure` issue names the commit the run tested, the failing tests, the run link, and the commits merged since the last quality run that passed on `main`

#### Scenario: Failure that passes when re-run
- **WHEN** a job of the nightly run fails in the first attempt, as when its runner is lost, and passes when it is re-run
- **THEN** no issue is opened for the first attempt, the run counts as passed, and it closes an open `quality-failure` issue

#### Scenario: Jobs re-run once only
- **WHEN** the nightly run's second attempt fails
- **THEN** nothing re-runs it again

#### Scenario: Failed jobs can't be re-run
- **WHEN** the nightly run's first attempt fails and its failed jobs can't be started again
- **THEN** the failure is reported in the `quality-failure` issue with the commit and the run link

#### Scenario: Last passed run unknown
- **WHEN** a failure is reported and the last quality run that passed on `main` can't be found
- **THEN** the issue still names the commit, the failing tests and the run link, without the commits since

#### Scenario: Run started by hand fails
- **WHEN** a quality run started by hand on a branch fails
- **THEN** nothing re-runs it, and it changes no issue unless it was started with the request to report

### Requirement: Nightly run reuses a passed quality run
The nightly run SHALL skip the runtime suite and count as passed when a quality run has already passed on a commit with the same file tree, or, when only documentation was added since, on the tree it was added to. Only a successful run of the quality checks' own workflow SHALL count as a passed quality run; a merge gate that passed SHALL NOT. A release SHALL look for a passed run the same way. A run started by hand SHALL always run the suite.

#### Scenario: Night with no merges
- **WHEN** the nightly run starts and `main` is where it was when the last nightly run passed
- **THEN** it finds that run, skips the suite, runs no macOS job, and passes

#### Scenario: Documentation-only merges
- **WHEN** the nightly run starts and every commit merged since the last passed run changes only files under `openspec/` and `docs/`
- **THEN** it skips the suite, runs no macOS job, and passes

#### Scenario: Code merged since the last pass
- **WHEN** the nightly run starts and a commit merged since the last passed run changes code, so `main`'s file tree is new
- **THEN** it runs the whole suite

#### Scenario: Merge of a branch that passed
- **WHEN** an up-to-date branch whose quality run, started by hand, passed is squash-merged, so `main` has the branch's file tree, and nothing else merges that day
- **THEN** the nightly run finds the branch's run and skips the suite, and a release of that commit finds the same run

#### Scenario: Merge gate passed
- **WHEN** the only successful runs on a commit's file tree are the merge gate's, for its pull request and its merge group
- **THEN** no passed quality run covers the commit

#### Scenario: Lookup fails
- **WHEN** the nightly run can't list the passed runs
- **THEN** it runs the whole suite

### Requirement: Verdict of the merge gate
One job of the merge gate SHALL pass only when each other job of the gate passed, or was skipped where the gate expects it to be. It SHALL be the required check for merging into `main`. A skipped macOS job SHALL count only when the job that decides what runs passed and said why: that the change is documentation-only, or, in a merge group, that a run already passed that job on the merge group's file tree.

#### Scenario: A job skipped after a failure
- **WHEN** a job of the merge gate is skipped because a job it needs failed
- **THEN** the merge gate fails, though GitHub counts the skipped job's own check as passed

#### Scenario: Deciding what changed fails
- **WHEN** the job that decides whether a change is documentation-only fails or is cancelled
- **THEN** the macOS jobs run, and the merge gate fails

#### Scenario: macOS job skipped for a passed run
- **WHEN** a merge group's macOS job is skipped, and the lookup found a run that passed that job on the merge group's file tree
- **THEN** the merge gate counts the job as passed, and still needs every other job

#### Scenario: macOS job skipped with no passed run
- **WHEN** a macOS job is skipped in a merge group whose lookup found no run for that job, found one only for the other job, or didn't finish, or in a pull request that isn't documentation-only
- **THEN** the merge gate fails

## MODIFIED Requirements

### Requirement: Fast merge gate
Every pull request that is ready for review, and every merge group in `main`'s merge queue, SHALL run a merge gate on hosted runners that compiles no Chromium source and runs no runtime test. The gate covers the script tests, shellcheck, actionlint, strict OpenSpec validation, the Changie fragments, the appcast's XML, and the native layer's build and unit tests against the contract header. For a pull request that doesn't change the engine key, the gate SHALL finish within 10 minutes.

#### Scenario: Native-only pull request
- **WHEN** a pull request changes only the native layer's Swift sources
- **THEN** its checks finish within 10 minutes, and no job fetches Chromium source

#### Scenario: Merge group
- **WHEN** a pull request is added to `main`'s merge queue
- **THEN** the merge gate runs on its merge group's commit, but for a macOS job that already passed on that commit's file tree, and the queue merges it only if the gate passes there

#### Scenario: Merge group runs no runtime test
- **WHEN** a merge group's merge gate passes
- **THEN** the queue merges it without packaging the app or running the runtime suite

### Requirement: Releases need passing quality checks
A release SHALL ship only a commit whose quality checks have passed, counting a reused run as a pass. The release process SHALL run the quality checks for its commit when they haven't already passed, and SHALL stop if they fail or haven't finished. If no engine is published for the release commit's key, the release SHALL build it on the owner's Mac first.

#### Scenario: Quality checks failed
- **WHEN** a release is started on a commit whose quality checks failed
- **THEN** the release stops before packaging, with no tag, GitHub Release or appcast change

#### Scenario: Engine missing at release
- **WHEN** a release is started on a commit whose engine key has no published engine
- **THEN** the release builds and publishes the engine, runs the quality checks against it, and continues only if they pass

#### Scenario: Release the morning after
- **WHEN** a release is started on `main` and nothing but documentation has merged since the nightly run passed
- **THEN** the release finds that run and packages without running the suite

#### Scenario: Release after the day's merges
- **WHEN** a release is started on a commit that changed code after the last nightly run, and no quality run started by hand has passed on its file tree
- **THEN** the release runs the whole suite on that commit before packaging, and continues only if it passes

#### Scenario: Only the merge gate passed
- **WHEN** a release is started on a commit whose merge group passed the merge gate, and no quality run covers it
- **THEN** the merge gate's run doesn't count, and the release runs the suite

### Requirement: Quality runs started by hand on a branch
A quality run started by hand on a branch SHALL cancel an older run started by hand on that branch that is still running. No nightly run, run on `main` or run in a release SHALL be cancelled by a newer one.

#### Scenario: Run started again on a branch
- **WHEN** the quality checks are started by hand on a branch while an earlier run started by hand on that branch is still running
- **THEN** the earlier run is cancelled

#### Scenario: Runs on main
- **WHEN** the quality checks are started by hand on `main` while the nightly run is still running
- **THEN** both quality runs finish

### Requirement: Merge gate reuses a passed macOS job
A merge group SHALL skip a macOS job of the merge gate (the script tests, or the native layer's build and tests) only when a run already passed that job on a commit with the merge group's file tree and left a record of it that counts. Each of the two jobs SHALL be decided by itself. When no such run is found, or the lookup fails, the job SHALL run. A pull request's own merge gate SHALL always run both jobs, unless the change is documentation-only.

#### Scenario: Queued pull request whose merge already passed
- **WHEN** the merge gate of a pull request from this repository passed while `main` was where it is when the pull request is queued, so its merge group has the file tree those jobs tested, and both jobs left their records
- **THEN** the merge group runs neither macOS job of the merge gate, so it holds no hosted Mac and merges once its Linux jobs pass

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
- **WHEN** a merge group passed its macOS jobs, which left their records, and failed its engine check, and the pull request is queued again with `main` unchanged
- **THEN** the new merge group skips both macOS jobs
