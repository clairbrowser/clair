## Context

The list is an `NSTableView` whose coordinator applies each change of its rows and animates the row views' layers once they're laid out. The places of a drag, the press and the selection are pure functions.

## Goals / Non-Goals

**Goals:** each behavior in the specs, decided in a function a test can call, with no change to the engine.

**Non-Goals:** animated reorders; splits of two pinned tabs.

## Decisions

- **A closing row is a picture.** The table's own removal can't be composed with a second one, so the rows go at once, their pictures fade, and the rows that stay move by additive layer animations, which add up when tabs close one after another.
- **What to scroll to is a comparison** of the active tab, the tab opened last (`tabDidOpen`) and the folder being named, before and after an update. By the tab and not its row: a tab that is pinned gets another row.
- **The pill is the box's sibling,** so the row's content fades and is drawn for a drag without it.
- **The rest is timed by the drag's own updates,** which AppKit sends periodically while the pointer is still.
- **A pinned split is made with the calls there are:** unpin, split, pin at the same place, in one turn, as several rows dropped together are. An engine call was rejected: the engine's lists change within the turn, so the result is the same. The pinned tab gets a new ID, and its pinned URL is set again if the page had left it.

## Risks / Trade-offs

- [A pinned split's page that was away from its pinned URL keeps the title and icon it has now until it's back there] → they correct themselves once the pinned URL loads.
