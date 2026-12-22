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

### Requirement: Pushes to main run no merge gate
A push to `main` SHALL NOT run the merge gate. A commit that came through the merge queue passed it as its merge group; one pushed past `main`'s ruleset, such as the release commit pushed with the release deploy key or an admin's merge that bypasses the queue, has not passed it.

#### Scenario: Merge queue lands a pull request
- **WHEN** the merge queue merges a merge group whose merge gate passed, pushing its commit to `main`
- **THEN** no merge gate job runs for that push

#### Scenario: Release commit
- **WHEN** a release pushes its release commit to `main` with the deploy key
- **THEN** no merge gate job runs for that push, and the commit's files have not passed the merge gate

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

### Requirement: Releases need passing quality checks
A release SHALL ship only a commit the quality checks passed on, unless the author starts it with them skipped. A successful run of the quality checks' own workflow on exactly that commit SHALL count, and no other run. The release SHALL run them itself when there is none, and SHALL stop before packaging if they fail or don't finish. If no engine is published for the release commit's key, the release SHALL build it on the owner's Mac first.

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

#### Scenario: Quality checks skipped by the author
- **WHEN** the author starts a release with the quality checks skipped
- **THEN** the release looks for no quality run and runs no suite, says so in a warning on the run, and packages the commit

#### Scenario: Only the merge gate passed
- **WHEN** a release is started on a commit whose merge group passed the merge gate, and no quality run passed on it
- **THEN** the merge gate's run doesn't count, and the release runs the suite

#### Scenario: Lookup fails
- **WHEN** a release can't list the quality runs on its commit
- **THEN** it runs the whole suite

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
A quality run on `main` whose first attempt fails, the nightly run or one started by hand, SHALL have its failed jobs run once more, without anyone starting them. The nightly run's result SHALL be reported in the `quality-failure` issue only once no retry remains: a failure opens the issue, or adds to the open one, and a pass closes it. A run on another branch SHALL NOT be retried. A run started by hand SHALL report to the issue only when asked to.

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

### Requirement: Patch check leaves the Mac's steps to the engine build
The patch check SHALL need no Mac. It SHALL check that every logo it replaces has its place in the source, and SHALL NOT compile the app icon or fetch the macOS toolchains: the engine build does both, and a pull request can't merge without its engine.

#### Scenario: Icon set that doesn't compile
- **WHEN** a pull request changes the app icon set so that it no longer compiles, and every logo still has its place in the source
- **THEN** the patch check passes, and the pull request's engine build fails at the icon, so its engine is never published and it can't merge

#### Scenario: Toolchain download that doesn't match
- **WHEN** a pull request changes a macOS toolchain download so that its hash no longer matches
- **THEN** the patch check passes, and the pull request's engine build fails at that download, so its engine is never published and it can't merge
