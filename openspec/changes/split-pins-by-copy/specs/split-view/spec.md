# Spec Delta

## MODIFIED Requirements

### Requirement: A split with a pinned tab or favorite
A pinned tab's or favorite's page SHALL never be a pane of a Today split, as in Arc. Whatever makes a split with a pinned tab or favorite SHALL put a copy of its page in the split instead: a new Today tab, made as Duplicate makes one (`pinned-tabs`), or opened at the pinned URL while its page isn't open, which SHALL then stay not open. A pinned or favorited split ("Pinning a split") SHALL keep its two pages as its own.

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

### Requirement: Option+click opens a split
In a native window, Option+clicking a link SHALL open it in a new tab beside the page it was clicked in, as the trailing pane of a split, focused, instead of downloading it. Opening a link from a pinned tab or favorite this way SHALL make a split, not a Peek, with a copy of its page as the leading pane ("A split with a pinned tab or favorite"). Option+click inside a Peek SHALL act as a plain click.

#### Scenario: A page that isn't split
- **WHEN** the window shows "News" alone and the user Option+clicks a link to `https://example.com/`
- **THEN** a split shows "News" leading and a new tab at `https://example.com/` trailing and focused, and nothing is downloaded

#### Scenario: A favorite
- **WHEN** the window shows the favorite "Mail" and the user Option+clicks a link to another site
- **THEN** the link opens in a Today split with a copy of "Mail", no Peek opens, and "Mail" keeps its page

### Requirement: No Split with Tab for a tab already in a split
A Today tab's Split with Tab › SHALL be disabled, New Tab included, while that tab is already in a split. A pinned tab's or favorite's SHALL stay enabled whatever splits hold copies of its page.

#### Scenario: A Today tab in a split
- **WHEN** the Today tab "News" is in a split with "Docs" and the user opens the Tabs menu with the split shown
- **THEN** Split with Tab is disabled

#### Scenario: A favorite in a Today split
- **WHEN** a Today split holds a copy of the favorite "Mail" and the user right-clicks "Mail"'s tile
- **THEN** Split with Tab is enabled

### Requirement: Closing a pane
Each pane's × in its header, Close This Tab in its split menu, Cmd+W and View › Close Split Pane (⌃⇧−) on the focused pane SHALL close that pane's tab only, with its leave-page confirmation. The other tab SHALL then show alone, active, in the split's place in the sidebar. A pane of a pinned or favorited split SHALL close as "Closing a pane of a pinned split" says.

#### Scenario: × on a pane
- **WHEN** a split shows "News" and "Docs" and the user clicks × in the "Docs" pane's header
- **THEN** "Docs" closes, and "News" shows alone, active, in the split's place in the list

#### Scenario: A page that asks before it's left
- **WHEN** the pane's page asks before it's left and the user chooses to stay
- **THEN** the split stays as it was

### Requirement: Splits after a relaunch
Splits SHALL come back after a relaunch, when the last window is reopened after it closed (`spaces`, "Closing a window keeps its tabs") and after a crash, as splits of the same tabs, in the same order and place, with their ratio and focused pane. When the last window closed, only Today splits SHALL come back open: a pinned or favorite split SHALL come back not open. A Today split saved with a pinned tab's or favorite's own page, as earlier versions made, SHALL come back separated.

#### Scenario: Relaunch
- **WHEN** the user quits with a split of "News" and "Docs" at a 2:1 ratio and relaunches
- **THEN** the sidebar shows the split's row in its place, and selecting it shows "News" and "Docs" at a 2:1 ratio

#### Scenario: Reopening the last window
- **WHEN** the last window closes with a Today split of "News" and "Docs" at a 2:1 ratio, and the user reopens it
- **THEN** the sidebar shows the split's row in its place, once, and selecting it shows "News" and "Docs" at a 2:1 ratio

#### Scenario: A split with a favorite
- **WHEN** an earlier version quit with a Today split of "News" and the favorite "Mail"'s own page, and this version launches
- **THEN** "News" is a Today row in the split's place, not a split, and "Mail"'s page is open with its tile

#### Scenario: A pinned split
- **WHEN** the last window closes with a pinned split open, and the user reopens it
- **THEN** the pinned split's row is listed, not open, and selecting it opens both its pages

### Requirement: Open in Split View from a Peek
A Peek's Open in Split View button SHALL turn the Peek into a normal tab in a split with its parent, trailing and focused, keeping its page and history. While the parent is a pinned tab's or favorite's page, the leading pane SHALL be a copy of it ("A split with a pinned tab or favorite"), and the parent SHALL stay with its pinned tab or favorite, without the Peek. While the parent is already in a split, the button SHALL NOT show, since a split holds two tabs.

#### Scenario: From a single page
- **WHEN** a Peek is open on "News", which isn't split, and the user clicks Open in Split View
- **THEN** a split shows "News" leading and the Peek's page trailing and focused

#### Scenario: From a favorite's Peek
- **WHEN** a Peek is open on the favorite "Mail" and the user clicks Open in Split View
- **THEN** a Today split shows a copy of "Mail" leading and the Peek's page trailing and focused, and "Mail" keeps its page, with no Peek

#### Scenario: From a split
- **WHEN** a Peek is open on the leading pane "News" of a split with "Docs"
- **THEN** the Peek shows Close and Expand only

### Requirement: Dropping a tab on a tab's row
A Today tab dropped on the middle of another Today tab's or a pinned tab's row, or a pinned tab or favorite dropped on the middle of a Today tab's row, SHALL make a split of the two, as in Arc, shown in the window with the dropped tab focused. The dropped tab SHALL be the leading pane when the pointer is in the leading half of the sidebar, and the trailing pane otherwise. A drop near the row's top or bottom edge SHALL reorder as before.

#### Scenario: On the trailing half
- **WHEN** the user drops the Today tab "Docs" on the middle of the row of the Today tab "News", in the trailing half of the sidebar
- **THEN** the window shows a split of "News" leading and "Docs" trailing and focused, and Today lists one split row for both, where "News" was

#### Scenario: On the leading half
- **WHEN** the user drops "Docs" on the middle of the row of "News", in the leading half of the sidebar
- **THEN** the window shows a split of "Docs" leading and focused and "News" trailing

#### Scenario: A Today tab on a pinned tab
- **WHEN** the user drops the Today tab "Docs" on the middle of the row of the pinned tab "Mail", whose page is closed
- **THEN** "Docs" shows in a split with a new Today tab at "Mail"'s pinned URL, as a split row where "Docs" was, and the row of "Mail" stays in its place, not open

#### Scenario: The row's edge
- **WHEN** the user drops "Docs" on the top edge of the row of "News"
- **THEN** "Docs" is listed just above "News", and no split is made

## ADDED Requirements

### Requirement: Ways of splitting a pinned tab or favorite
Each of these SHALL make a split with a copy of a pinned tab's or favorite's page ("A split with a pinned tab or favorite"): Option+click or Open Link in Split View in its page, Split with Tab › and Add Split View, dragging it onto the page or onto a pane, a drop on its row or of it on a Today tab's row, and its Peek's Open in Split View. The split's row SHALL take the place of the Today tab it was made with, or be the first row of Today when it was made with a new tab.

#### Scenario: Open Link in Split View
- **WHEN** the window shows the favorite "Mail" and the user chooses Open Link in Split View on a link in it
- **THEN** a split of a copy of "Mail" and the link's page is the first row of Today

#### Scenario: Onto a pane
- **WHEN** the window shows a split of "News" and "Docs" and the user drops the pinned tab "Mail" on the trailing pane
- **THEN** the split shows "News" and a copy of "Mail", "Docs" is its own row below, and "Mail" stays pinned with its page

### Requirement: The pinned tab or favorite after a split
After a split is made with a copy of its page, the pinned tab's row or favorite's tile SHALL stay in its place with its own page, not selected, and selecting it SHALL show that page alone. Closing a pane of the split, closing the split or separating it SHALL leave the pinned tab or favorite as it was.

#### Scenario: Selecting the pinned tab again
- **WHEN** a split shows a copy of the pinned tab "Mail" and a link's page, and the user clicks "Mail"'s row in the pinned section
- **THEN** the window shows "Mail"'s page alone, its row is highlighted, and the split's row isn't

#### Scenario: Closing the split
- **WHEN** the user closes both tabs of a split made with a copy of the favorite "Mail"
- **THEN** "Mail"'s page stays open with its tile
