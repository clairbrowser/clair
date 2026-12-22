# build-pipeline Specification

## Purpose

Defines how Clair is built and checked, so that most changes are checked in minutes, the expensive Chromium build runs only when Chromium's inputs change, and runtime regressions are caught before any release.

## Requirements

### Requirement: Engine key
The repository SHALL define an engine key: a hash computed from the contents of every input to the Chromium build, as listed in design D10. Files that are not Chromium build inputs MUST NOT affect the key.

#### Scenario: Engine input changes
- **WHEN** a commit changes a file in `engine/patches/`
- **THEN** the engine key differs from the previous commit's key

#### Scenario: Native-only change
- **WHEN** a commit changes only Swift sources of the native layer
- **THEN** the engine key is the same as the previous commit's key

#### Scenario: Release commit
- **WHEN** the release commit changes `version.txt`, the release notes and the appcast
- **THEN** its engine key is the same as its parent's key

### Requirement: Prebuilt engines published per key
Each engine build SHALL be published as a GitHub prerelease named `chromium-engine-<key>` in `clairbrowser/engine`. It SHALL contain the built, unsigned Chromium app bundle, its SHA-256 checksum, and a manifest naming the key, the input files and their hashes, the ungoogled-chromium tag, the Chromium version and the toolchain versions. Packaging, quality checks and releases SHALL use the published engine for their commit's key, and MUST NOT compile Chromium themselves.

#### Scenario: App packaged from a prebuilt engine
- **WHEN** the quality checks run on a commit whose key is already published
- **THEN** they download `chromium-engine-<key>` from `clairbrowser/engine` and package the app without compiling any Chromium source

#### Scenario: Engine releases don't affect app releases
- **WHEN** an engine is published
- **THEN** `clairbrowser/clair` gains no release and no tag, and its releases and tags are app releases only

#### Scenario: Engine read without write access
- **WHEN** a job whose token can only read `clairbrowser/clair`, such as a fork pull request's, looks for the engine of a published key
- **THEN** it finds it, and can download it

#### Scenario: Engine still uploading
- **WHEN** a job looks for an engine whose release exists but is not yet published with all its assets
- **THEN** the engine counts as not published

### Requirement: Engine builds run on the owner's Mac when started by the owner
Chromium SHALL be compiled only on the repository owner's self-hosted Mac runner (label `clair-release`), in a run that the owner starts by hand on one of the repository's branches, or in a release. No pull request event MAY start a job on that runner. A build whose engine key is already published SHALL stop without rebuilding. The packaged engine SHALL pass the smoke test on a hosted Mac, which has a login session, before it is published.

#### Scenario: Owner builds an engine for a branch
- **WHEN** the owner starts the engine build for a branch whose key has no published engine
- **THEN** the self-hosted Mac builds and packages it with the release build settings, a hosted Mac runs the smoke test on that package, and `chromium-engine-<key>` is published

#### Scenario: Smoke test fails
- **WHEN** the packaged engine fails the smoke test
- **THEN** it is not published

#### Scenario: Engine already published
- **WHEN** the engine build is started for a key that is already published
- **THEN** it finishes without compiling and reports the existing engine

#### Scenario: Fork pull request
- **WHEN** a pull request from a fork changes a workflow to target the `clair-release` label
- **THEN** no job from that pull request runs on the self-hosted runner

### Requirement: Engine publishing credentials
An engine SHALL be published by a GitHub-hosted job, with a credential that can write only to `clairbrowser/engine`. No job on the self-hosted Mac SHALL hold a credential that can write to `clairbrowser/engine`, or to `clairbrowser/clair`'s contents or releases. The engine build SHALL need no write access to `clairbrowser/clair`'s contents.

#### Scenario: Engine built and published
- **WHEN** the self-hosted Mac finishes building an engine
- **THEN** once the smoke test passes, a GitHub-hosted job checks the engine against its SHA-256 and publishes it, and the published assets match the ones the Mac packaged

#### Scenario: What the Mac's jobs can reach
- **WHEN** an engine build runs, started by hand or by a release
- **THEN** none of its jobs on the self-hosted Mac can create, change or delete a release in either repository, or push to `clairbrowser/clair`

#### Scenario: Publishing fails
- **WHEN** the publishing job fails after the build succeeded
- **THEN** the engine is either published with all its assets or not published at all, and re-running that job, while its run still holds the packaged engine, ends with that engine published, without compiling

#### Scenario: Engine build started again after a failed publish
- **WHEN** the engine build is started again for a key that was built but never published
- **THEN** it publishes that key's engine, and compiles only if the Mac's workspace no longer holds it

### Requirement: Old engines are pruned
After each engine is published, `clairbrowser/engine` SHALL delete old engines with their tags. It SHALL keep a set number of the engines published most recently, and any older engine whose key `main`'s key computation gives the head of `clairbrowser/clair`'s `main` or of one of its open pull requests, when that key can be worked out. Pruning SHALL treat a pull request's commit as data: it MUST NOT run code from a pull request. A deleted engine SHALL be recoverable by building its branch again.

#### Scenario: More engines than are kept
- **WHEN** an engine is published, there is now one engine more than the number kept, and neither `main` nor an open pull request needs the oldest
- **THEN** the oldest engine and its tag are deleted

#### Scenario: Old engine still needed
- **WHEN** the engine `main`'s head needs is older than every engine kept for being recent
- **THEN** `main`'s engine is kept, and the quality checks on `main` still find it

#### Scenario: Key of main can't be worked out
- **WHEN** the engine key of `main`'s head can't be worked out
- **THEN** pruning fails and deletes nothing

#### Scenario: Pruning runs with a key computation that isn't main's
- **WHEN** `main`'s head has another `scripts/engine/engine-key.sh` than the one pruning runs with, as when `main` moved on after pruning started
- **THEN** pruning fails and deletes nothing

#### Scenario: Key of a pull request can't be worked out
- **WHEN** the engine key of an open pull request's head can't be worked out
- **THEN** pruning reports that pull request and goes on, so that no pull request can stop pruning, and no engine is kept for it beyond the recent engines that are kept

#### Scenario: Pull request changes how the key is computed
- **WHEN** an open pull request, from a fork or not, changes how `scripts/engine/engine-key.sh` computes the key
- **THEN** nothing from the pull request is executed, and the key that `main`'s copy of the script gives its commit is the one protected. A different key that the pull request's own copy gives earns no protection from this pull request: an engine built under it is kept only while it is recent enough or another commit needs it

### Requirement: Incremental engine rebuilds
When the ungoogled-chromium pin is unchanged and only Clair's patches or overlay change, the engine build SHALL reuse the owner's Mac's existing source tree and build output, so that only the affected targets recompile. When it can't establish that the existing tree matches the previous key's inputs, it SHALL rebuild from a fresh source tree.

#### Scenario: Patch fix
- **WHEN** an engine build starts after only one Clair patch changed since the workspace's last build
- **THEN** the build reuses the workspace and recompiles only the targets affected by that patch

#### Scenario: Unknown workspace state
- **WHEN** the workspace's recorded key is missing, or its inputs can't be reverted cleanly
- **THEN** the build starts from a fresh source tree, and the published engine still matches its key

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

### Requirement: Draft pull requests run no merge gate
A draft pull request SHALL run no job of the merge gate, the engine and patch checks included, until it is marked ready for review. The engine update pull request SHALL run them as a draft too, because its patch check is what marks it ready.

#### Scenario: Push to a draft
- **WHEN** a commit is pushed to a draft pull request from a branch other than `engine-update`
- **THEN** every merge gate job is skipped

#### Scenario: Draft marked ready
- **WHEN** a draft pull request is marked ready for review
- **THEN** the merge gate runs on it with no new push

#### Scenario: Draft engine update
- **WHEN** a commit is pushed to the engine update pull request while it is a draft
- **THEN** the merge gate and the patch check run

### Requirement: Pushes to main run no merge gate
A push to `main` SHALL NOT run the merge gate. A commit that came through the merge queue passed it as its merge group; one pushed past `main`'s ruleset, such as the release commit pushed with the release deploy key or an admin's merge that bypasses the queue, has not passed it.

#### Scenario: Merge queue lands a pull request
- **WHEN** the merge queue merges a merge group whose merge gate passed, pushing its commit to `main`
- **THEN** no merge gate job runs for that push

#### Scenario: Release commit
- **WHEN** a release pushes its release commit to `main` with the deploy key
- **THEN** no merge gate job runs for that push, and the commit's files have not passed the merge gate

### Requirement: Patch check for engine changes
A pull request that changes the engine key SHALL also run a patch check on a hosted runner, unless `chromium-engine-<key>` for its head commit's key is published when the run starts. It applies both patch series, the overlay and domain substitution to the pinned source, without compiling. It SHALL try every patch in Clair's series and fail naming each one that does not apply. Such a pull request SHALL NOT merge until its engine is published and its patch check, if it ran, has passed.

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

### Requirement: Engine update pull request
The repository SHALL check ungoogled-chromium-macos's tags on a schedule, at least once a day. When the newest one pins an ungoogled-chromium tag newer than `main`'s pin and no engine update pull request is open, it SHALL open a draft pull request that only moves the pin to that tag and adds its release note. It MUST NOT start an engine build or merge, and SHALL NOT open a pull request for a tag whose pull request was closed without merging.

#### Scenario: Patch-level tag
- **WHEN** ungoogled-chromium-macos tags a newer version of the Chromium major Clair already uses, and no engine update pull request is open
- **THEN** within a day a draft pull request exists that changes only the pinned tag and the release note

#### Scenario: New major
- **WHEN** ungoogled-chromium-macos tags a version of a newer Chromium major
- **THEN** the draft pull request says it is a new major, links ungoogled-chromium-macos's tag and its changes since the previous one, and lists the manual steps of an engine update

#### Scenario: Declined tag
- **WHEN** the owner closes an engine update pull request without merging it, and no newer tag exists
- **THEN** no new pull request is opened for that tag

#### Scenario: No build is started
- **WHEN** an engine update pull request is opened or updated
- **THEN** no job runs on the owner's self-hosted Mac until the owner starts the engine build

### Requirement: Engine update pull request takes newer tags
At most one engine update pull request SHALL be open at a time. When a newer tag appears while it is open, the pin SHALL move to that tag in the same pull request, keeping every commit already on its branch. Once the owner has started an engine build for the pull request's current pin, the pin SHALL NOT move unless the owner asks for the newer tag. The check MUST NOT rewrite or remove commits it did not make.

#### Scenario: Newer tag while fixes are in progress
- **WHEN** an engine update pull request holds commits the owner pushed, no engine build has been started for its current pin, and a newer tag appears
- **THEN** a commit that moves the pin to the newer tag is added on top of the owner's commits, and the pull request's title names the newer tag

#### Scenario: Engine build started
- **WHEN** a newer tag appears after the owner started an engine build for the open pull request's current pin, whether that build is running, failed or published an engine
- **THEN** the pull request's branch is left unchanged, and its description names the newer tag and says why it was not taken

#### Scenario: Owner asks for the newer tag
- **WHEN** the owner starts the check by hand and asks it to take the newest tag, on a pull request whose pin is held
- **THEN** a commit that moves the pin to the newest tag is added to the pull request

### Requirement: Engine update pull request follows the patch check
After each merge gate run on the engine update pull request's head commit, the pull request SHALL be ready for review when its patch check passed or was skipped, and a draft when it failed or timed out. One comment SHALL be kept up to date: after a failure it lists every Clair patch that does not apply, and after a pass it gives the command that builds the engine. A result for a commit that is no longer the head SHALL change nothing.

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

### Requirement: Merge gate keeps the native layer's text translatable
The merge gate SHALL fail a pull request when text in the native layer can't be translated: a string looked up outside the native layer's own catalog, a view that shows literal text without the catalog, in SwiftUI or AppKit, a string without a comment for translators, or a catalog that doesn't list exactly the strings the source uses. Text marked as shown verbatim SHALL pass only as a value or a literal without words. A missing translation SHALL NOT fail it.

#### Scenario: A lookup that would miss the catalog
- **WHEN** a pull request adds a string lookup that doesn't name the native layer's own bundle
- **THEN** the merge gate fails and names the file and line

#### Scenario: Literal text in a view
- **WHEN** a pull request adds a button whose title is a plain literal that bypasses the catalog
- **THEN** the merge gate fails and names the file and line

#### Scenario: Literal text in an AppKit view
- **WHEN** a pull request gives an AppKit label, button, alert, tooltip or placeholder a plain literal with words in it
- **THEN** the merge gate fails and names the file and line

#### Scenario: A string the catalog doesn't list
- **WHEN** a pull request adds a string to the source without adding it to the catalog
- **THEN** the merge gate fails and names the string

#### Scenario: A string the source no longer uses
- **WHEN** a pull request removes a string from the source and leaves it in the catalog
- **THEN** the merge gate fails and names the string

#### Scenario: A string without a comment
- **WHEN** a pull request adds a string with no comment for translators
- **THEN** the merge gate fails and names the string

#### Scenario: Text marked as shown verbatim
- **WHEN** a pull request shows a value through the form reserved for text that isn't Clair's, such as a page's title, or a literal sign such as "/"
- **THEN** the merge gate passes

#### Scenario: Wording marked as shown verbatim
- **WHEN** a pull request shows a literal with a word in it, such as "Save", through the form reserved for text that isn't Clair's
- **THEN** the merge gate fails and names the file and line

#### Scenario: An untranslated string
- **WHEN** the catalog has French and a pull request adds a string with a comment and no French translation
- **THEN** the merge gate passes

### Requirement: Native layer tests run in English
The native layer's unit tests and the runtime suite SHALL run Clair and its native layer in English, whatever the machine's language and whatever languages the catalog has, so a test can name a control by its English text. The probe SHALL launch Clair in English unless it's asked for another language.

#### Scenario: A machine in another language
- **WHEN** the catalog has German and the unit tests and the runtime suite run on a machine whose system language is German
- **THEN** the tests that expect English text, such as the menu item "Edit Pinned Page", pass

#### Scenario: The probe in another language
- **WHEN** the probe launches Clair with French asked for
- **THEN** that test copy of Clair runs in French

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

### Requirement: Documentation-only changes use no Mac in the merge gate
A pull request or merge group that changes only documentation (`openspec/`, `docs/`, `.changes/` and Markdown files at the repository root) SHALL run no merge gate job on macOS, and SHALL still run the OpenSpec validation and the Changie check.

#### Scenario: Documentation-only pull request
- **WHEN** a pull request or a merge group changes only files under `openspec/` and `docs/`
- **THEN** no job of the merge gate runs on macOS, the OpenSpec validation and the Changie check run, and the merge gate passes only when every job that ran passed

#### Scenario: Documentation with code
- **WHEN** a pull request changes a file under `docs/` and a Markdown file under `native/`
- **THEN** the merge gate's macOS jobs run, as for any pull request that changes code

### Requirement: Quality runs started by hand on a branch
A quality run started by hand on a branch SHALL cancel an older run started by hand on that branch that is still running. No nightly run, run on `main` or run in a release SHALL be cancelled by a newer one.

#### Scenario: Run started again on a branch
- **WHEN** the quality checks are started by hand on a branch while an earlier run started by hand on that branch is still running
- **THEN** the earlier run is cancelled

#### Scenario: Runs on main
- **WHEN** the quality checks are started by hand on `main` while the nightly run is still running
- **THEN** both quality runs finish

### Requirement: Engine check in the merge queue
A merge group whose commit's engine key differs from `main`'s SHALL NOT merge until `chromium-engine-<key>` for that key is published. The merge queue SHALL NOT run the patch check.

#### Scenario: Two engine changes meet in the merge queue
- **WHEN** two queued pull requests each change engine inputs and each has its own engine published, but no engine is published for the key of the merge group that holds both
- **THEN** that merge group's engine check fails, naming the key and how to build it, and it doesn't merge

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
