# Spec Delta

## MODIFIED Requirements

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

## ADDED Requirements

### Requirement: Engine publishing credentials
An engine SHALL be published by a GitHub-hosted job, with a credential that can write only to `clairbrowser/engine`. No job on the self-hosted Mac SHALL hold a credential that can write to `clairbrowser/engine`, or to `clairbrowser/clair`'s contents or releases. The engine build SHALL need no write access to `clairbrowser/clair`'s contents.

#### Scenario: Engine built and published
- **WHEN** the self-hosted Mac finishes building an engine
- **THEN** a GitHub-hosted job checks the engine against its SHA-256 and publishes it, and the published assets match the ones the Mac packaged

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
After each engine is published, `clairbrowser/engine` SHALL delete old engines with their tags. It SHALL keep the 5 newest, and any older engine whose key `main`'s key computation gives the head of `clairbrowser/clair`'s `main` or of one of its open pull requests. Pruning SHALL treat a pull request's commit as data: it MUST NOT run code from a pull request. A deleted engine SHALL be recoverable by building its branch again.

#### Scenario: More than five engines
- **WHEN** a sixth engine is published, and neither `main` nor an open pull request needs the oldest
- **THEN** the oldest engine and its tag are deleted, and five remain

#### Scenario: Old engine still needed
- **WHEN** five engines are newer than the one `main`'s head needs
- **THEN** `main`'s engine is kept, and the quality checks on `main` still find it

#### Scenario: Pull request changes how the key is computed
- **WHEN** an open pull request, from a fork or not, changes how `scripts/engine-key.sh` computes the key
- **THEN** nothing from the pull request is executed, the key that `main`'s copy of the script gives its commit is the one protected, and an engine built under the pull request's own key is kept only while it is among the 5 newest
