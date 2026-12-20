# Proposal

## Why

The owner recorded Arc's Space switcher, the indicators at the bottom of the sidebar, in nine clips: its tooltip, its change with the sidebar's width, the pointer over it at four widths, and switching Spaces from the keyboard at two. Measured frame by frame (`arc-reference/README.md`), they show five things Clair does differently:

- Arc's items have a tooltip, with the Space's name, its profile and its shortcut. Clair's have none: the switcher sets AppKit's tooltip, which never shows in Chromium's window.
- Arc's strip turns compact once its items would be narrower than 22 points, and the wide item keeps 22.5; Clair's turns at 24 and keeps 24.
- In Arc's compact strip, the item under the pointer becomes the wide one and shows its icon, while the current Space's becomes a small dot; nothing fills behind it. Clair fills behind the hovered dot and shows nothing more.
- In Arc's whole strip, the hover fill fades in and out, and the hovered Space's icon takes its full colour. Clair's fill appears at once and the icon stays grey.
- When the current Space changes, Arc fades the icons' colours and, in a compact strip, grows and shrinks the dots and slides the items between them. Clair changes at once.

## What Changes

- A switcher item shows Clair's tooltip after the usual delay: the Space's name, a chip with its profile's name while there is more than one profile, and the keys of its shortcut, ⌃1 to ⌃9, for the first nine Spaces. It shows above the switcher, in one place whichever item the pointer is on, as Arc's.
- Clair's tooltip gains a chip between its text and its keys, and a place of its own that a control can give it in place of the pointer's.
- The strip turns compact once its items would be narrower than 22 points, where it was 24 or narrower, and its wide item is 22.5 points, where it was 24.
- In a compact strip, the item under the pointer is the wide one: its Space's icon in full colour, or the large dot, while the current Space's item is a small dot. No fill shows behind it. When the pointer leaves the strip, the current Space's item is the wide one again.
- In a whole strip, the hover fill fades in and out, and the item under the pointer shows its icon in full colour, or its dot darker.
- A change of the current Space, or of the wide item, is animated in under 0.2 s: the icons' colours fade, the dots grow and shrink, and the items slide. With Reduce Motion on, and when the strip turns compact or whole as the sidebar is resized, it changes at once.

Not in this change: choosing the shortcut's keys, which Arc's settings offer and Clair's don't; the items' 36 × 34 points and their 2-point overlap, which the recordings can't measure better than the earlier probe did; the reorder drag.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sidebar`: "Space switcher follows the sidebar's width" turns compact below 22 points and keeps 22.5 for the wide item; new requirements for the switcher's tooltip, for the item under the pointer in a whole and in a compact strip, and for the switcher's motion.

## Impact

- `native/ClairUI`: `SpaceSwitcherView` and `SpaceSwitcherItemView` (`SpaceSwitcher.swift`), `SpacesLogic.SwitcherItem`, `SidebarFooterView`, `Tooltip`, `TooltipCenter`, `TooltipWindow` and `TooltipContentView` (`Tooltip.swift`).
- `native/ClairUITests`: `SidebarFooterTests`, the tooltip's tests in `ControlsTests` or `OverlaysTests`.
- `tests/probe`: states in `compare.sh` for the switcher under the pointer, whole and compact, and for its tooltip.
- `docs/native-window.md`, where it describes the tooltip and the switcher.
- No change to `native/ClairHost.h` or `engine/`, so the engine key stays the same.
- A Changie fragment, since the change is user-facing.
