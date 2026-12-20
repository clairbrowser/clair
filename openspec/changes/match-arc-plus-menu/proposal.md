# Proposal

## Why

The footer's plus button opens a plain system menu, where Arc opens a popover of its own: wide rows with an icon each, an arrow that points at the button, and a plus that turns into a × while it's open. It is one of the few places left in the sidebar where Clair shows a system control in place of Arc's, and it's the first thing a new user clicks to make a Space or a folder.

The author also found the name of a folder sitting about 1 pt closer to its icon than in Arc. That fix rides along in the same pull request.

## What Changes

- **A popover in place of the menu.** A press on the footer's plus opens Clair's own popover above the footer, 210 pt wide at every sidebar width, in Light and Dark Mode. Its arrow points at the plus button, and its trailing edge lines up with the button's (`arc-reference/`).
- **Rows as Arc's.** Each row has an icon, a semibold title and, for New Tab, ⌘T at its trailing end. New Space and New Folder come first, then a thin line, then New Tab. The icons are the SF Symbols `plus.rectangle.portrait`, `folder` and `plus.rectangle`.
- **"New Space" loses its ellipsis** here, as in Arc. The Spaces menu keeps "New Space…".
- **New Tab is highlighted as the popover opens.** The pointer and Up and Down move the highlight, which goes when the pointer leaves the rows, and Return or a click chooses. Pressing the button, moving onto a row and releasing chooses it too.
- **The plus turns into a ×** while the popover is open, by rotating, and back as it closes. The button shows no hover fill meanwhile.
- **No tooltip on the plus button,** as in Arc, open or not. VoiceOver still reads it as "New".
- **Closing.** Esc, a click outside, a click on the ×, a choice, or the window losing the keyboard to another window or app. A click that closes it does nothing else, as in Arc.
- **It fades** in and out, as Arc's. With Reduce Motion, it shows and goes at once, and the glyph changes without rotating.
- **Incognito and guest windows** still offer New Tab alone, in the same popover.
- **A revealed sidebar stays** while the popover is open.
- **The folder's icon** moves 1 pt away from its name, to Arc's gap; the name stays lined up with the tabs' titles. No requirement changes: the `tab-folders` spec already says the row is "as in Arc".

**Out of scope:**
- Arc's New Easel, New Boost and New Split rows. Clair has none of the three (New Split is in its own menus).
- Arc's tint from the Space's colour. Clair has no Space colours, and tints with the Mac's accent colour, as its folder icons do.
- Turning Clair's other menus into popovers of this kind.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sidebar`: "Tooltips in Arc's wording" leaves out the plus button, which "Sidebar footer" says shows none; "Sidebar footer" and "Plus menu" describe the popover in place of the menu; "A revealed sidebar waits for its popovers" counts it. Adds "The plus menu's place and look", "Opening the plus menu", "Choosing in the plus menu", "Keys in the plus menu", "Closing the plus menu" and "The plus button while its menu is open".

## Impact

- **`ClairUI` only.** No `ClairHost.h` or engine change, so the engine key stays. The rows call the `WindowActions` the menu calls today.
- **New and changed:** a child panel with the rows and the arrow, and what shows and closes it; `SidebarFooterView`'s plus button, which stops being a pull-down; `BrowserWindowModel.isSidebarPopoverOpen`; `Metrics`; and `FolderCell`'s gap.
- **Text:** "New Space" joins the catalog, and the plus menu's "New Space…" leaves it where only the plus menu used it.
- **Tests:** unit tests for the rows, the place, the keys and the button; the runtime suite's three helpers that choose from the plus menu; `compare.sh`'s `menu-new` state.
- **Release notes:** two Changie fragments, one Changed (the plus menu) and one Fixed (the folder's gap).
