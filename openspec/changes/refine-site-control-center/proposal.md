## Why

The Site Control Center hides what it knows and answers fewer clicks than it seems to: its pill reads the same on a secure page and an insecure one, an extension's badge is missing from its tile, a setting's label does nothing, and past eight rows the extensions scroll inside the popover.

## What Changes

- The footer's pill says "Secure" or "Not Secure" beside a closed or open lock, in place of "Site Info". Its click still opens Chromium's page info.
- An extension's tile shows its action's badge text, and a filled puzzle piece when the extension has no icon.
- The grid never scrolls: the popover grows with it.
- A click on a setting's label turns its switch.
- The headings are 14 pt, the settings are 15 pt below the grid, and the footer's line has 13 pt above it and 12 pt below.

## Capabilities

### Modified Capabilities

- `site-control-center`: the grid's rows, badges and missing icons, the settings row's click and the pill.

## Impact

`ClairUI` only (`SiteControlCenter.swift`, `PinnedExtensions.swift` and the string catalog). No engine input changes.
