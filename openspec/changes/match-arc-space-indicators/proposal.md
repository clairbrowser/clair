# Proposal

## Why

The owner recorded Arc's Space switcher, the indicators at the bottom of the sidebar, in nine clips: its tooltip, its change with the sidebar's width, the pointer over it at four widths, and switching Spaces from the keyboard at two. Measured frame by frame (`arc-reference/README.md`), they show six things Clair does differently, and the owner described a seventh:

- Arc's items have a tooltip, with the Space's name, its profile and its shortcut. Clair's have none: the switcher sets AppKit's tooltip, which never shows in Chromium's window.
- Arc's strip turns compact once its items would be narrower than 22 points, and the wide item keeps 22.5; Clair's turns at 24 and keeps 24.
- In Arc's compact strip, the item under the pointer becomes the wide one and shows its icon, while the current Space's becomes a small dot; nothing fills behind it. Clair fills behind the hovered dot and shows nothing more.
- In Arc's whole strip, the hover fill fades in and out, and the hovered Space's icon takes its full colour. Clair's fill appears at once and the icon stays grey. Arc's fill is as wide as its item and 32 points high, with the items touching, 34 points wide at their widest; Clair's items are 36 × 34 points and overlap by 2, so its fill is larger and two fills would overlap.
- When the current Space changes, Arc fades the icons' colours and, in a compact strip, grows and shrinks the dots and slides the items between them. Clair changes at once.
- With more Spaces than its room holds, Arc's strip is clipped at its ends and scrolls sideways, without a scroller. Clair's pushes the plus button out past the sidebar's edge, where the last Spaces can't be reached. No recording shows this: the owner described it.

## What Changes

- A switcher item shows Clair's tooltip after the usual delay: the Space's name, a chip with its profile's name while there is more than one profile, and the keys of its shortcut, ⌃1 to ⌃9, for the first nine Spaces. It shows above the switcher, centred over the item the pointer is on and kept on the screen, as Arc's. While it shows, moving the pointer to another item shows that item's tooltip at once, without the delay.
- Clair's tooltip gains a chip between its text and its keys, a place of its own that a control can give it in place of the pointer's, and groups: from one control to another of the same group, a showing tooltip changes at once. The switcher's items are the first group; other controls can form theirs later.
- The strip turns compact once its items would be narrower than 22 points, where it was 24 or narrower, and its wide item is 22.5 points, where it was 24.
- In a compact strip, the item under the pointer is the wide one: its Space's icon in full colour, or the large dot, while the current Space's item is a small dot. No fill shows behind it. When the pointer leaves the strip, the current Space's item is the wide one again.
- An item is 34 × 32 points at its widest, and the items touch, where they were 36 × 34 and overlapped by 2 points: the same 34 points from one to the next. The hover fill is the item's size, with the corners of the footer's buttons. At their narrowest the items are 7 points wide, where they were 10, so that nine Spaces still fit the narrowest sidebar.
- In a whole strip, the hover fill fades in and out, and the item under the pointer shows its icon in full colour, or its dot darker.
- A change of the current Space, or of the wide item, is animated in under 0.2 s: the icons' colours fade, the dots grow and shrink, and the items slide. With Reduce Motion on, and when the strip turns compact or whole as the sidebar is resized, it changes at once.
- With more Spaces than fit at the items' narrowest, the strip keeps its room between the buttons, is clipped at its ends and scrolls sideways without a scroller; the plus button keeps its place. A change of the current Space scrolls its item into view.

Not in this change: choosing the shortcut's keys, which Arc's settings offer and Clair's don't; the reorder drag, which doesn't scroll the strip.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sidebar`: "Space switcher follows the sidebar's width" turns compact below 22 points and keeps 22.5 for the wide item; new requirements for the switcher's tooltip, for the item under the pointer in a whole and in a compact strip, for the switcher's motion, and for a strip with more Spaces than fit.

## Impact

- `native/ClairUI`: `SpaceSwitcherView` and `SpaceSwitcherItemView` (`SpaceSwitcher.swift`), `SpacesLogic.SwitcherItem`, `SidebarFooterView`, `Tooltip`, `TooltipCenter`, `TooltipWindow` and `TooltipContentView` (`Tooltip.swift`).
- `native/ClairUITests`: `SidebarFooterTests`, where `moreThanFitPushThePlusOut` gives way to the scrolling strip's tests, the tooltip's tests in `ControlsTests` or `OverlaysTests`.
- `tests/probe`: states in `compare.sh` for the switcher under the pointer, whole and compact, for its tooltip, and for more Spaces than fit.
- `docs/native-window.md`, where it describes the tooltip and the switcher.
- No change to `native/ClairHost.h` or `engine/`, so the engine key stays the same.
- A Changie fragment, since the change is user-facing.
