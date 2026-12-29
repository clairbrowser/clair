# Spec Delta

## ADDED Requirements

### Requirement: The content blocking hooks
Clair's hooks MAY also hand web pages' requests, responses and WebSocket connections, their navigations, the windows they open, and the frames a renderer creates, to Clair's content blocking (`content-blocking`). Those hooks SHALL only pass what they're given to Clair's code and act on its answer, as "What Clair's Chromium hooks may do" requires of every hook. Which requests are blocked and what a frame hides SHALL be decided in Clair's files.

#### Scenario: Reviewing a content blocking hook
- **WHEN** a hunk of a patch that hooks requests or frames for content blocking is read
- **THEN** it calls into Clair's overlay files and decides nothing itself

#### Scenario: Nothing on
- **WHEN** no content blocking list is on and a page loads
- **THEN** the hooks let every request through, and the page makes the same requests and renders as in the same ungoogled-chromium release

### Requirement: Rust crates Clair adds to the engine
Clair MAY build Rust crates into the engine that Chromium's tree doesn't carry, for `content-blocking` only. Each SHALL be named with its exact version and checksum among the engine's inputs, fetched from crates.io by the engine build and never at run time, and listed with its licence in `chrome://credits`.

#### Scenario: Reviewing the engine's crates
- **WHEN** the engine's inputs are read
- **THEN** each crate Clair adds has a pinned version and a checksum, and the engine build fails if a download doesn't match

#### Scenario: Credits
- **WHEN** a user opens `chrome://credits`
- **THEN** it lists adblock-rust and each crate Clair added, with their licences

### Requirement: Build files of Chromium's own crates
Clair's patches MAY also change the build file of a crate Chromium's tree has, only so that the crates above can use it: to let it be linked outside tests, or to turn on one of its features. It SHALL change none of the crate's code. Such a change counts as a build fix for "Changes to Chromium limited to hooks and identity".

#### Scenario: Reviewing a crate's build file
- **WHEN** a hunk that changes the build file of one of Chromium's crates is read
- **THEN** it lifts a restriction on who can use the crate or turns on a feature of it, and changes none of its code
