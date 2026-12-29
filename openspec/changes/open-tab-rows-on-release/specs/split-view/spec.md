## MODIFIED Requirements

### Requirement: Dropping on a split page
While the page is split, the pane under a dragged tab SHALL take the focused pane's ring, and its glow in Dark Mode, for as long as the tab is over it, with no drop zone. Dropping SHALL put the dropped tab in that pane, focused, and the tab it replaces SHALL leave the split with its page and become its own row directly below the split's row. Dropping a tab on the page where it already shows SHALL do nothing.

#### Scenario: Replacing a pane
- **WHEN** the window shows a split of "News" and "Docs" and the user drops the Today tab "Mail" on the trailing pane
- **THEN** the split shows "News" and "Mail", "Mail" focused, and "Docs" is its own row below the split's row

#### Scenario: The pane that would be replaced
- **WHEN** the window shows a split of "News", focused, and "Docs", and the user drags the favorite "Mail" over "Docs" and then back over the sidebar
- **THEN** the ring moves from "News" to "Docs", and then back to "News"

#### Scenario: A tab from the list
- **WHEN** the window shows a split of "News" and "Docs" and the user drags the row of the Today tab "Mail" over the pane of "Docs"
- **THEN** the split stays on the page through the press and the drag, the ring is on the pane of "Docs", and a drop there puts "Mail" in its place

#### Scenario: A tab already in the split
- **WHEN** the user drags the tab of the split's own row over the page
- **THEN** the focused pane keeps its ring, and a drop does nothing
