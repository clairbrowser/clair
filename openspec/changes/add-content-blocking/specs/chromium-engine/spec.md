# Spec Delta

## MODIFIED Requirements

### Requirement: Browser behavior as in ungoogled-chromium outside Clair's interface
Apart from what Clair's own capabilities specify (`app-identity`, `native-layer`, `software-updates`, `browser-window`, `sidebar`, `command-bar`, `spaces`, `profiles`, `link-rules`, `extensions`, `browser-import`, `search-engine`, `content-blocking`) and the password and autofill features it turns off, Clair SHALL behave as its ungoogled-chromium release: page rendering, settings, `chrome://` pages, profiles' data, history, extensions' APIs, and the menus and shortcuts the native window keeps.

#### Scenario: Stock browser UI
- **WHEN** a user opens a window in a bare engine build
- **THEN** it shows Chromium's standard tab strip, toolbar and menus, as the same ungoogled-chromium release does on macOS

#### Scenario: Settings unchanged
- **WHEN** a user opens `chrome://settings` in the native window
- **THEN** it shows the same settings and defaults as the same ungoogled-chromium release, apart from Clair's identity and versions, the search defaults `search-engine` specifies, and the absent "Autofill and passwords" and "On startup" sections

#### Scenario: Links from other apps without rules
- **WHEN** Clair has no link rules and a link arrives from another app
- **THEN** it opens where the same ungoogled-chromium release would open it

#### Scenario: Pages with content blocking off
- **WHEN** no content blocking list is on and a page loads
- **THEN** it makes the same requests and renders as in the same ungoogled-chromium release

### Requirement: Changes to Chromium limited to hooks and identity
Clair's patches to existing Chromium source files SHALL be limited to macOS build fixes, identity and branding, versioning, hooks, the Google services "Google services Clair turns back on" allows (restoring their code, routing their requests through it and limiting what they send), the search defaults `search-engine` specifies, and crates' build files ("Rust crates Clair adds to the engine"). Other behaviour Clair adds SHALL live in the native layer or in new source files in the Chromium tree.

#### Scenario: Reviewing Clair's patch series
- **WHEN** the patches in `engine/patches/clair/` and `engine/patches/helium/` are listed
- **THEN** each one is a build fix, an identity or branding change, a versioning change, a hook, the store and update restoration, the default search engine and its suggestions, or a crate's build file, and none implements the updater, the update menu or the native window

#### Scenario: Reviewing the store restoration
- **WHEN** a patch that restores a Google service is read
- **THEN** the service is on "Google services Clair turns back on"'s list, and each hunk puts back code that ungoogled-chromium's patches removed for it, routes its requests through that code, or removes data from what it sends, and adds no other behavior

## ADDED Requirements

### Requirement: The content blocking hooks
Clair's hooks MAY also hand web pages' requests, responses and WebSocket connections, their navigations, the windows they open, and the frames a renderer creates, to Clair's content blocking (`content-blocking`). Those hooks SHALL only pass what they're given to Clair's code and act on its answer, as "What Clair's Chromium hooks may do" requires of every hook. Which requests are blocked and what a frame hides SHALL be decided in Clair's files.

#### Scenario: Reviewing a content blocking hook
- **WHEN** a hunk of a patch that hooks requests or frames for content blocking is read
- **THEN** it calls into Clair's overlay files and decides nothing itself

#### Scenario: Nothing on
- **WHEN** no content blocking list is on and a page loads
- **THEN** the hooks let every request through, and Chromium behaves as it does without them

### Requirement: Rust crates Clair adds to the engine
Clair MAY build Rust crates into the engine that Chromium's tree doesn't carry, for `content-blocking` only. Each SHALL be named with its exact version and checksum among the engine's inputs, fetched from crates.io by the engine build and never at run time, and listed with its licence in `chrome://credits`. For a crate Chromium's tree has, a patch MAY change its build file only so that these crates can use it: to let it be linked outside tests, or to turn on one of its features.

#### Scenario: Reviewing the engine's crates
- **WHEN** the engine's inputs are read
- **THEN** each crate Clair adds has a pinned version and a checksum, and the engine build fails if a download doesn't match

#### Scenario: Reviewing a crate's build file
- **WHEN** a hunk that changes the build file of one of Chromium's crates is read
- **THEN** it lifts a restriction on who can use the crate or turns on a feature of it, and changes none of its code

#### Scenario: Credits
- **WHEN** a user opens `chrome://credits`
- **THEN** it lists adblock-rust and each crate Clair added, with their licences
