# Proposal

## Why

#456 (`keep-open-pins-on-close`) made the button on a pinned tab's row follow whether its page is open. Arc's follows the selection: − only on the selected tab, × on every other one, its page open or not (probed in Arc 1.177.0 on 2026-12-15 and confirmed by the author). The author chose to match Arc. No release has shipped #456.

## What Changes

- **The button follows the selection again.** The selected pinned tab shows −, "Close and Keep Pinned", with Cmd+W. Every other one shows ×, "Remove Pin", which also closes its page if it's open.
- **Pinned splits** follow the same rule.
- **Close Tab** in a pinned tab's menu still closes the page of one that isn't selected and keeps its row.

**Out of scope:** `add-folder-hover-list`, whose popover shows the same buttons. Its plan is revised in #459.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `pinned-tabs`: "Closing a pinned tab keeps it pinned" shows − on the selected pinned tab only, and "Removing a pin" covers every other one.
- `split-view`: "The pinned split row" shows − while the split is selected and × otherwise.

## Impact

`ClairUI` only, by reverting #456's code. No engine change. #456's unreleased Changie fragment goes, and no new one is needed: nothing changes from the last release.
