# Proposal

## Why

A new user whose websites aren't in English gets weaker ad blocking until they find their region's filter list under "Customize…". And an import brings their old browser's ad blocker along, so two blockers work on every page, which slows pages and can break them.

## What Changes

- Onboarding's privacy screen turns on the regional filter lists for the Mac's locale: its region setting and its first language, never its physical location. The user can uncheck them under "Customize…".
- Turning "Block ads" on, anywhere, turns the locale's regional lists on with the Ad Blockers lists, where it left the regional lists as they were.
- The import's extensions step marks ad blocking extensions with a warning triangle and leaves them unticked.
- Ticking one asks first. "Don't Import", the default, leaves it unticked, and the next tick asks again. "Import Anyway" ticks it and asks no more during that import.

Out of scope: turning regional lists on for people who already finished onboarding, following a later change of the Mac's locale, matching extensions by name, and extensions already installed in Clair.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `content-blocking`: what "Block ads" turns on, and the lists on by default after onboarding.
- `onboarding`: the privacy screen turns the locale's regional lists on.
- `browser-import`: ad blocking extensions are marked, unticked, and asked about.
- `settings-window`: which rows of the lists dialog are checked for a new user.

## Impact

`ClairUI` only: `ContentBlockingLogic`, `ContentBlockingModel`, `OnboardingModel`, the import's flow, step views and dialog, `ClairDialog`, and the string catalog. No engine input changes, so no engine build.
