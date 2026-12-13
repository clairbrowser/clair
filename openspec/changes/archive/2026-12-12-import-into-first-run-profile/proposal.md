# Proposal

## Why

Chromium's first run makes the default profile, and the Space store its first Space, "Home", before onboarding shows. An import in onboarding then adds the source's profiles and Spaces beside them, so a new user who imports from Arc presses Get Started and finds an empty "Home" in a profile they never made, ahead of everything they imported. Someone who imports has told Clair what their profiles and Spaces are: only those should be there.

## What Changes

- **The first run's profile and Space are placeholders while onboarding is unfinished.** They become the user's at Get Started, or once an import uses the default profile.
- **An import in onboarding takes them over.** The first profile it would create is the default profile, renamed, and the first Space it brings into that profile is the first Space, renamed and given its icon. So after Get Started only what was imported is left, in the source's order.
- **Without an import, nothing changes.** Skip, or an import that brings no profile of its own, such as Safari's into Clair's only profile, leaves the default profile and "Home" as they were.

**Out of scope:**
- Deleting the default profile: Chromium has it loaded from start-up, and renaming it gives the same result without a profile deletion.
- Imports outside onboarding, which still add to what Clair has.

## Capabilities

### Modified Capabilities

- `browser-import`: "Where profiles go" names the exception for an import in onboarding.
- `onboarding`: a new requirement, "An import in onboarding replaces the first run's profile and Space".
