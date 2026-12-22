# Spec Delta

## REMOVED Requirements

### Requirement: Quality checks before merge
**Reason**: Replaced by "Quality checks run nightly" and "A failed nightly run retries once, then reports". The quality checks no longer run in the merge queue or for a push to `main`, so its scenarios about merge groups go; its two scenarios about what the suite covers move to "Quality checks run nightly" unchanged.
**Migration**: None for users. A pull request merges on the merge gate alone; the author can start `quality.yml` by hand on a branch to check it before merging.

### Requirement: Quality checks reuse a passed run
**Reason**: No merge group or push runs the quality checks, so there is nothing for them to reuse. What a release counts as a pass is now in "Releases need passing quality checks": a run on exactly its commit, not one on the same file tree or a documentation-only step from it.
**Migration**: None for users. A release whose commit only a merge group's run covered, or only a run on another commit with the same files, runs the suite itself.

### Requirement: Merge gate verdict
**Reason**: Replaced by "Verdict of the merge gate", which keeps its text and drops the scenario about quality checks skipped in the merge queue: the gate has no quality job.
**Migration**: None.

## ADDED Requirements

### Requirement: Quality checks run nightly
The quality checks SHALL run on hosted runners every night, on the latest commit of `main`, and MAY be started by hand on any branch. They package the app from the published engine and the commit's native layer, run the static app checks, and run the automated runtime suite against the app. No pull request, merge group or push SHALL start them: they gate releases, not merges. The nightly run SHALL run the whole suite each night, whatever merged.

#### Scenario: Nightly run
- **WHEN** the night's scheduled time comes
- **THEN** the quality checks run on `main`'s latest commit

#### Scenario: Night with no merges
- **WHEN** the night's scheduled time comes and nothing has merged since the last nightly run passed
- **THEN** the quality checks run the whole suite again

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

### Requirement: Verdict of the merge gate
One job of the merge gate SHALL pass only when each other job of the gate passed, or was skipped where the gate expects it to be. It SHALL be the required check for merging into `main`.

#### Scenario: A job skipped after a failure
- **WHEN** a job of the merge gate is skipped because a job it needs failed
- **THEN** the merge gate fails, though GitHub counts the skipped job's own check as passed

#### Scenario: Deciding what changed fails
- **WHEN** the job that decides whether a change is documentation-only fails or is cancelled
- **THEN** the macOS jobs run, and the merge gate fails

## MODIFIED Requirements

### Requirement: Fast merge gate
Every pull request that is ready for review, and every merge group in `main`'s merge queue, SHALL run a merge gate on hosted runners that compiles no Chromium source and runs no runtime test. The gate covers the script tests, shellcheck, actionlint, strict OpenSpec validation, the Changie fragments, the appcast's XML, and the native layer's build and unit tests against the contract header. For a pull request that doesn't change the engine key, the gate SHALL finish within 10 minutes.

#### Scenario: Native-only pull request
- **WHEN** a pull request changes only the native layer's Swift sources
- **THEN** its checks finish within 10 minutes, and no job fetches Chromium source

#### Scenario: Merge group
- **WHEN** a pull request is added to `main`'s merge queue
- **THEN** the merge gate runs on its merge group's commit, and the queue merges it only if the gate passes there

#### Scenario: Merge group runs no runtime test
- **WHEN** a merge group's merge gate passes
- **THEN** the queue merges it without packaging the app or running the runtime suite

### Requirement: Releases need passing quality checks
A release SHALL ship only a commit the quality checks passed on. A successful run of the quality checks' own workflow on exactly that commit SHALL count, and no other run. The release SHALL run the quality checks itself when there is none, and SHALL stop before packaging if they fail or don't finish. If no engine is published for the release commit's key, the release SHALL build it on the owner's Mac first.

#### Scenario: Quality checks failed
- **WHEN** a release is started on a commit no quality run passed on, and the suite fails there
- **THEN** the release stops before packaging, with no tag, GitHub Release or appcast change

#### Scenario: Engine missing at release
- **WHEN** a release is started on a commit whose engine key has no published engine
- **THEN** the release builds and publishes the engine, runs the quality checks against it, and continues only if they pass

#### Scenario: Release the morning after
- **WHEN** a release is started on the commit the nightly run passed on
- **THEN** the release finds that run and packages without running the suite

#### Scenario: Release after the day's merges
- **WHEN** a release is started on a commit merged after the nightly run, whatever it changed
- **THEN** the release runs the whole suite on that commit before packaging, and continues only if it passes

#### Scenario: Only the merge gate passed
- **WHEN** a release is started on a commit whose merge group passed the merge gate, and no quality run passed on it
- **THEN** the merge gate's run doesn't count, and the release runs the suite

#### Scenario: Lookup fails
- **WHEN** a release can't list the quality runs on its commit
- **THEN** it runs the whole suite

### Requirement: Quality runs started by hand on a branch
A quality run started by hand on a branch SHALL cancel an older run started by hand on that branch that is still running. No nightly run, run on `main` or run in a release SHALL be cancelled by a newer one.

#### Scenario: Run started again on a branch
- **WHEN** the quality checks are started by hand on a branch while an earlier run started by hand on that branch is still running
- **THEN** the earlier run is cancelled

#### Scenario: Runs on main
- **WHEN** the quality checks are started by hand on `main` while the nightly run is still running
- **THEN** both quality runs finish
