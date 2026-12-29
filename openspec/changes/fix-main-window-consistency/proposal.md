# Consistency fixes in the main window

## Why

The same kind of thing looks or behaves differently in different places of the main window: a favorited split focuses the half clicked while a split's row restores the pane focused last, Mute is enabled by three rules, only some titles have a tooltip, only some buttons look held while their menu is open. A few rules decided last also turned out wrong in use. This makes each kind of thing follow one rule, sharing its code.

## What Changes

- **Selection:** the active tab's row can't be taken out of a selection.
- **Rows:** a row let go in its own place acts as its click.
- **Splits:** a click anywhere on a split, its row, its favorite's tile or its row in a folder's popover, restores the pane focused last. A shared page's chip has the ring of a shared tab's row. A split of two Today tabs takes the place of the row the tab was dropped on.
- **History:** Cmd+click on back or forward opens a background tab, as on a history entry; Shift opens it in front.
- **Tooltips:** every title in the sidebar has one, by one rule.
- **Menus:** Mute is enabled only while the tab makes sound or is muted. A menu opens on the press, chooses the row under the release, and its button looks held while it's open.
- **Command bar:** a click takes the modifier keys Return takes. A black site's pill is light grey in Dark Mode.
- **Smaller:** a media card goes with its page; the whole link address keeps the same margin at both ends; an open favorite rests while the command bar opens a new tab; a folder's popover and a pinned split's chips show the current page's icon, and the popover the faint square for none.

## Capabilities

### Modified Capabilities

`browser-window`, `command-bar`, `favorites`, `media-player`, `sidebar`, `split-view`, `tab-folders`, `tab-names`, `tab-selection`.

## Impact

`ClairUI`, and one engine change, in where a split's row goes. Nothing stored changes.
