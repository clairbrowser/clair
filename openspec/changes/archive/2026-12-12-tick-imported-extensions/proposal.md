# Proposal

## Why

The import's extensions step, in the import dialog and in onboarding, lists every store extension unticked, so someone who clicks Import, as most do, comes over without any of the extensions they used. They chose to import from that browser and its profiles: their extensions should come too unless they say otherwise.

## What Changes

- **Extensions start ticked.** Each extension the extensions step lists starts ticked, as the second step's profiles do. The user unticks the ones they don't want.
- **Back keeps the user's choices.** An extension unticked before going Back stays unticked when the step shows again; one newly offered, because another profile was ticked, starts ticked.

**Out of scope:**
- Which extensions are offered, and how they install.

## Capabilities

### Modified Capabilities

- `browser-import`: "Choosing extensions" lists each extension ticked, where it said unticked.
