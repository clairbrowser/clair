## Context

The list was an `NSPopover`; the engine sent snapshots with a file's name and no path.

## Decisions

- **The engine keeps the bookmarks,** in the profile's prefs, not `ClairUI` in `UserDefaults`: they are then the profile's, follow `--user-data-dir`, are never written for an off-the-record profile, and go when Chromium drops the download from its history, which `ClairUI` can't tell from a profile being unloaded.
- **`ClairUI` asks for a file as it needs it** (`-fileOfDownload:`). A path in each snapshot would mean a look at the disk many times a second.
- **The list is a view in the sidebar,** not a child panel: what's behind it has to fade with it. A gradient masks the tab list; `HoverTracker` learns of views that cover others.
- **What starts a download is its page transition:** a link, a form or a frame's is thrown from the pointer.
- **The tip's "shown once" is a preference.** TipKit's own store would be a folder a data reset leaves behind.

## Risks

- The list needs a pointer: VoiceOver gets an action on the button.
