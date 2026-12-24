## Context

Shift+Cmd+C is the key equivalent of Edit > Copy URL, which ClairUI adds. The window's command dispatcher fires View > Hide Sidebar, a Space's number and Chromium's reserved commands before the page, and hands the other menu items to the main menu only once the page has declined the key.

## Decisions

- **A tag of its own.** The engine finds Copy URL by a tag in `ClairHost.h`, as it does Hide Sidebar and the Spaces' items, never by its title or action.
- **The Spaces' path.** Copy URL is matched in the same place as a Space's number: after the keyboard-lock check, and by asking the item's target whether it's enabled, since an item's own state is only as fresh as the last time AppKit validated its menu. Copy URL has no target of its own, so the responder chain gives it.
- **Not an event monitor in ClairUI:** it would run under the keyboard lock.

## Risks / Trade-offs

- DevTools docked in the window uses Shift+Cmd+C to pick an element, and no longer gets it. Opt+Cmd+C still does that.
