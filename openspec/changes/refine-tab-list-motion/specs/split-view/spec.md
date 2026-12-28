## ADDED Requirements

### Requirement: Dropping a tab on a pinned tab's row
A Today tab dropped on the middle of a pinned tab's row, once the drag has rested there, SHALL make a pinned split of the two ("The pinned split row") in the pinned tab's place, in the section or in a folder, with the dropped tab focused, on the pointer's side. The pinned tab SHALL keep its pinned URL, its name and its page, which opens if it's closed. When either page can't be pinned, the drop SHALL make a Today split with a copy of the pinned tab's page instead.

#### Scenario: A closed pinned tab
- **WHEN** the pinned section lists "News", "Mail", whose page is closed, and "Wiki", and the user drops the Today tab "Docs" on the middle of the row of "Mail", in the trailing half of the sidebar
- **THEN** the section lists "News", a pinned split of "Mail" and "Docs", and "Wiki", the window shows the split with "Docs" trailing and focused, and Today no longer lists "Docs"

#### Scenario: In a folder
- **WHEN** the user drops "Docs" on the middle of the row of "Spec", second in the open folder "Work"
- **THEN** the pinned split of the two is second in "Work"

#### Scenario: Away from its pinned URL
- **WHEN** the page of "Mail" is away from its pinned URL, and the user drops "Docs" on the middle of its row
- **THEN** the split shows that page, and Close and Keep Pinned and a click on its row load the pinned URL again

#### Scenario: A page that can't be pinned
- **WHEN** the user drops a tab at `about:blank` on the middle of the row of "Mail"
- **THEN** a Today split of the tab and a copy of "Mail" shows, and "Mail" keeps its row

### Requirement: Resting on a tab's row
A drag SHALL make a split, and show it, only once it has rested on the middle of one row for 0.2 seconds. Until then, and again after it leaves the middle, the middle SHALL be the nearer place between rows, with the insertion line.

#### Scenario: Passing over rows
- **WHEN** the user drags a tab down the list without stopping and drops it on the lower half of the row of "News"
- **THEN** no row showed a split, and the tab is just below "News"

#### Scenario: Resting
- **WHEN** the user holds the drag on the middle of the row of "News" for 0.2 seconds
- **THEN** the insertion line goes and the row shows the split

## MODIFIED Requirements

### Requirement: A split with a pinned tab or favorite
A pinned tab's or favorite's page SHALL never be a pane of a Today split, as in Arc. Whatever makes a split with a pinned tab or favorite, except a drop on a pinned tab's row ("Dropping a tab on a pinned tab's row"), SHALL put a copy of its page there instead: a new Today tab, made as Duplicate makes one (`pinned-tabs`), or opened at the pinned URL of a page that isn't open, which SHALL stay so. A pinned or favorited split ("Pinning a split") SHALL keep its two pages as its own.

#### Scenario: Dragging a favorite onto the page
- **WHEN** the window shows the Today tab "News" and the user drops the favorite "Mail", whose page is open, on the page's trailing half
- **THEN** a split row of "News" and a copy of "Mail" shows in "News"'s place in Today, and "Mail"'s tile stays in the grid with its page open, not selected

#### Scenario: Option+clicking a link in a pinned tab
- **WHEN** the window shows the pinned tab "Mail" and the user Option+clicks a link in it
- **THEN** the window shows a split of a copy of "Mail" and the link's page, as the first row of Today, highlighted, and "Mail"'s row in the pinned section isn't highlighted

#### Scenario: Separating
- **WHEN** the user chooses Separate Tabs on a split of "News" and a copy of the favorite "Mail"
- **THEN** "News" and the copy are two Today rows, and "Mail"'s tile keeps its page

#### Scenario: A pinned tab whose page isn't open
- **WHEN** the user drops the pinned tab "Docs", whose page isn't open, on the page's trailing half
- **THEN** the trailing pane shows a new Today tab at "Docs"'s pinned URL, and "Docs" stays not open

### Requirement: Dropping a tab on a tab's row
A Today tab, pinned tab or favorite dropped on the middle of another Today tab's row, once the drag has rested there ("Resting on a tab's row"), SHALL make a split of the two, shown in the window with the dropped tab focused. The dropped tab SHALL be the leading pane when the pointer is in the leading half of the sidebar, and the trailing pane otherwise. A drop near the row's top or bottom edge SHALL reorder as before.

#### Scenario: On the trailing half
- **WHEN** the user drops the Today tab "Docs" on the middle of the row of the Today tab "News", in the trailing half of the sidebar
- **THEN** the window shows a split of "News" leading and "Docs" trailing and focused, and Today lists one split row for both, where "News" was

#### Scenario: On the leading half
- **WHEN** the user drops "Docs" on the middle of the row of "News", in the leading half of the sidebar
- **THEN** the window shows a split of "Docs" leading and focused and "News" trailing

#### Scenario: The row's edge
- **WHEN** the user drops "Docs" on the top edge of the row of "News"
- **THEN** "Docs" is listed just above "News", and no split is made

### Requirement: The split preview while dragging
While a drag would make a split, the row SHALL show the split it would become: on the pointer's side a slot in the text's colour at 35 %, and on the other the row's tab, faint, 4 pt apart. The slot SHALL fade in and the row's tab slide from the leading half to its own, in 0.15 seconds. Moving the pointer across the sidebar's middle SHALL slide the two into each other's places, as fast. With Reduce Motion on, both SHALL change at once. No insertion line or band SHALL show.

#### Scenario: Over the leading half
- **WHEN** the user drags the Today tab "Docs" over the middle of the row of "News", in the leading half of the sidebar
- **THEN** once it has rested there, the row shows a slot leading and a faint "News" chip trailing

#### Scenario: Moving across
- **WHEN** the user then moves the pointer to the trailing half of the sidebar
- **THEN** the slot slides to the trailing half and the "News" chip to the leading one

#### Scenario: Leaving the middle
- **WHEN** the user moves the pointer to the row's top edge
- **THEN** the row is as it was, and the insertion line shows above it

### Requirement: Ways of splitting a pinned tab or favorite
Each of these SHALL make a split with a copy of a pinned tab's or favorite's page ("A split with a pinned tab or favorite") outside a split: Option+click or Open Link in Split View in its page, Split with Tab › and Add Split View, dragging it onto the page or a pane, a drop of it on a Today tab's row, Option+click on a favorite's tile, and its Peek's Open in Split View. The split's row SHALL take the place of the Today tab it was made with, or else be Today's first.

#### Scenario: Open Link in Split View
- **WHEN** the window shows the favorite "Mail" and the user chooses Open Link in Split View on a link in it
- **THEN** a split of a copy of "Mail" and the link's page is the first row of Today

#### Scenario: Onto a pane
- **WHEN** the window shows a split of "News" and "Docs" and the user drops the pinned tab "Mail" on the trailing pane
- **THEN** the split shows "News" and a copy of "Mail", "Docs" is its own row below, and "Mail" stays pinned with its page
