# Spec Delta

## MODIFIED Requirements

### Requirement: Browser behavior as in ungoogled-chromium outside Clair's interface
Apart from what Clair's own capabilities specify (`app-identity`, `native-layer`, `software-updates`, `browser-window`, `sidebar`, `command-bar`, `spaces`, `profiles`, `link-rules`, `extensions`, `browser-import`, `content-blocking`) and the password and autofill features it turns off, Clair SHALL behave as its ungoogled-chromium release: page rendering, settings, `chrome://` pages, each profile's data, history, extensions' APIs, and the menus and shortcuts the native window keeps.

#### Scenario: Stock browser UI
- **WHEN** a user opens a window in a bare engine build
- **THEN** it shows Chromium's standard tab strip, toolbar and menus, as the same ungoogled-chromium release does on macOS

#### Scenario: Settings unchanged
- **WHEN** a user opens `chrome://settings` in the native window
- **THEN** it shows the same settings and defaults as the same ungoogled-chromium release, apart from Clair's identity and versions, and the absent "Autofill and passwords" and "On startup" sections

#### Scenario: Links from other apps without rules
- **WHEN** Clair has no link rules and a link arrives from another app
- **THEN** it opens where the same ungoogled-chromium release would open it

#### Scenario: Pages with content blocking off
- **WHEN** no content blocking list is on and a page loads
- **THEN** it makes the same requests and renders as in the same ungoogled-chromium release

## ADDED Requirements

### Requirement: The content blocking hooks
Clair's hooks MAY also hand web pages' requests, and the frames a renderer creates, to Clair's content blocking (`content-blocking`). Those hooks SHALL only pass the request or the frame to Clair's code and act on its answer, as "What Clair's Chromium hooks may do" requires of every hook. Which requests are blocked and what a frame hides SHALL be decided in Clair's files.

#### Scenario: Reviewing a content blocking hook
- **WHEN** a hunk of a patch that hooks requests or frames for content blocking is read
- **THEN** it calls into Clair's overlay files and decides nothing itself

#### Scenario: Nothing on
- **WHEN** no content blocking list is on and a page loads
- **THEN** the hooks let every request through, and Chromium behaves as it does without them

### Requirement: Rust crates Clair adds to the engine
Clair MAY build Rust crates into the engine that Chromium's tree doesn't carry, for `content-blocking` only. Each SHALL be named with its exact version and checksum among the engine's inputs, fetched from crates.io by the engine build and never at run time, and listed with its licence in `chrome://credits`.

#### Scenario: Reviewing the engine's crates
- **WHEN** the engine's inputs are read
- **THEN** each crate Clair adds has a pinned version and a checksum, and the engine build fails if a download doesn't match

#### Scenario: Credits
- **WHEN** a user opens `chrome://credits`
- **THEN** it lists adblock-rust and each crate Clair added, with their licences
