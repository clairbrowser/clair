# Design

## Context

`PinsLogic.rowButton(isSelected:)` chose a pinned row's button, and `SplitRows.pinned` a pinned split's, both by selection. The actions behind − already work on a tab that isn't selected: Close Tab in a pinned tab's menu calls the same `closeKeepingPin`, and `ClairBrowserWindow::CloseSplit` closes a split that isn't the active row, in whichever window holds it, without changing the shown tab.

## Decisions

### D1. The button follows whether the page is open

`PinsLogic.rowButton(isOpen:)` takes whether the pin has a bound tab (`tabID` isn't `ClairTabIDNone`), and `SplitRows.pinned` whether either of the split's pins has one. A selected pinned tab always has a bound tab, so it keeps its −. A page open in another window counts as open, since the pin is bound to it, and − closes it there, as Close Tab in the menu does. No engine change.

*Alternative:* show both − and × on an open pinned tab that isn't selected. Rejected: two small targets on one row, one of which discards the pin.

### D2. Cmd+W only on the selected row

The tooltip's shortcut depends on the selection as well: `shortcut(isSelected:)`. Cmd+W closes the selected tab, so beside a button on another row it would be wrong.

## Risks / Trade-offs

- [After −, the button under the pointer becomes ×, so a second click removes the pin] → as it already did on the selected pinned tab; Restore Last Closed Tab brings the pin back in place.
- [This differs from Arc, whose × archives an open pinned tab that isn't selected] → the author's decision.
