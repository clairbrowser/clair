# Documentation

Where do I find...

## Working on Clair

- **[Contributing](CONTRIBUTING.md).** How a change gets to `main`: the worktree, when it needs an OpenSpec change, commits and release notes, review and the merge queue.
- **[Building](building.md).** The engine and the app, and how each is built: in GitHub Actions, locally, the native layer, packaging, running a checkout, editing patches, updating the engine.
- **[The native window](native-window.md).** `ClairUI`'s architecture and its contract with Chromium, the rules and traps of AppKit layout and observation, localization, and how to add a hook.
- **[Content blocking](content-blocking.md).** How requests, pop-ups and pages are filtered, how tracking parameters come off addresses, the filter lists and where they come from, refreshing the app's copies, and updating adblock-rust.
- **[Testing](testing.md).** Every check, where it runs and how long it may take; which kind of test a behavior belongs to; when to add one and how to keep it cheap.
- **[The probe](../tests/probe/README.md).** Driving Clair or Dia from scripts: recordings, measurements, and comparing two builds.
- **[Scripts](../scripts/README.md)** and **[CI scripts](../.github/scripts/README.md).** What each script is for and where a new one goes.

## Running the project

- **[Setting up the project's services](setup.md).** What Clair depends on outside the repository (the GitHub organization, its Apps, the secrets, Crowdin, Cloudflare) and what to get right when setting it up again.
- **[Releasing](releasing.md).** Starting a release, the manual checklist, what to do when publishing fails, the release's secrets, rolling back.
- **[Updates](updates.md).** How Clair updates itself with Sparkle, the signing keys, and testing against a local appcast.
- **[The self-hosted runner](runner.md).** Setting up and looking after the Mac that builds the engine, and the rules for third-party hosted runners.
- **[The nightly Worker](../infra/nightly-quality/README.md).** The Cloudflare Worker that starts the nightly quality checks.
- **[Release notes](../.changes/README.md).** Writing Changie fragments.

## Why it is the way it is

- **[Product decisions](product.md).** What Clair is meant to be, what it leaves out, and where it differs from Arc on purpose.
- **[Reference notes](reference/README.md).** What was measured in Arc and Dia for the parts of Clair that copy them: sizes, colours, timings, wording. Arc's can't be measured again.
- **[Architecture decision records](adrs/README.md).** The decisions that are hard to change, each with its context and the options weighed.
- **[Specs](../openspec/specs/).** What Clair must do, one folder for each capability. Changes being worked on are in [`openspec/changes/`](../openspec/changes/); a finished one is deleted.

## Where should I put...

- **How to do something, or how something works across files:** here, in the document for its area. Add a document only for a new area, and add it to this list.
- **What one folder holds:** that folder's `README.md`.
- **What Clair must do:** a spec, through an OpenSpec change ([Contributing](CONTRIBUTING.md#planning-openspec)).
- **Why a hard-to-change decision was made:** an ADR.
- **What Arc or Dia does, as measured:** the [reference note](reference/README.md) for its area.
- **Why one line of code is the way it is:** a comment beside it. A comment says what the code can't; it doesn't repeat these documents.
- **A rule every agent session needs:** `CLAUDE.md`, kept short. A rule for one area goes in that area's `CLAUDE.md` (`native/`, `tests/`) or its document here.
