# Proposal

## Why

When a download starts in Clair, the only sign is the ring on the sidebar's downloads button, far from where the user is looking, so a click on a file's link can seem to do nothing. Arc tosses a download glyph from the pointer into its sidebar button, which says both that the download started and where to find it.

## What Changes

- **A glyph flies to the downloads button.** When a download starts, a download glyph appears just above the pointer and flies along a curved path into the downloads button in the sidebar's footer, shrinking as it lands, as Arc's does (`arc-reference/`). The flight takes about 0.8 s.
- **The button catches it.** As the glyph lands, the downloads button's glyph dips a little and comes back up, as if catching it. Arc's button doesn't move; this is Clair's own.
- **It starts when the download does.** With downloads saved to a folder, that is as soon as the download starts. With "ask where to save each file", it is once the user confirms the save dialog; cancelling the dialog shows nothing.
- **It starts at the pointer, wherever it is.** The glyph starts just above where the pointer is at that moment, as Arc's does: on the link, on the dialog's Save button, or elsewhere after a save confirmed with Return. It is drawn inside the window only, so with the pointer outside the window it comes into view at the window's edge.
- **Sidebar hidden.** With the downloads button not on screen, the glyph flies to the window's leading edge at the button's height, and the sidebar stays hidden.
- **Only in the window the download came from.** Other windows of the profile show no flight, and a download that no tab started shows none.
- **Reduce Motion.** No flight. The downloads button shows its progress as it does today.

**Out of scope:**
- Arc's floating tile for a hidden sidebar (`arc-reference/README.md`), and revealing the sidebar for the flight.
- Drawing the glyph outside the window.
- Sound.
- Any change to the downloads list, the button's progress or the unseen dot.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sidebar`: adds "Download start animation", "Where the download animation starts and lands" and "When no download animation shows".

## Impact

- **Host contract.** `native/ClairHost.h` gains one `ClairWindow` callback for a download starting in this window, so the engine key changes and the branch needs an engine build. No Chromium patch: `ClairDownloads` in `engine/overlay/` already observes each download.
- **Engine overlay.** `clair_downloads.mm` reports a download once, when its save path is first decided, to the window that holds the tab it came from.
- **`ClairUI`.** A flight view in `WindowOverlaysView`, the downloads button's catch, the path and the glyph's sizes as pure functions with their `Metrics`, and where the downloads button is, from the sidebar's footer.
- **Tests:** unit tests for the path, the target, Reduce Motion and the flight view's life; the contract's Objective-C++ test and `FakeHost`; probe recordings for both download settings.
- **Arc references:** probed on 2026-12-12 in Arc 1.177.0, in `arc-reference/`.
- **Release notes:** a Changie fragment (New).
