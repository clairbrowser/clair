## MODIFIED Requirements

### Requirement: Selecting the split row
Clicking anywhere on a split's row, named or not, SHALL show the split with the pane focused last focused, after a relaunch too. A pinned or favorited split SHALL keep that pane once its pages have closed, and through Move Left and Move Right. A split with no pane focused last SHALL show with its leading pane focused. A chip SHALL NOT be selected on its own. A favorited split's tile and a split's row in a folder's popover (`tab-folders`) SHALL do the same.

#### Scenario: Clicking a chip
- **WHEN** a split of "News" and "Docs" was last focused on "Docs", another tab is shown, and the user clicks the "News" chip
- **THEN** the window shows the split with "Docs" focused

#### Scenario: A pinned split that isn't open
- **WHEN** the pinned split of "News" and "Docs" was focused on "Docs" as its pages closed, and the user clicks the "News" chip, after a relaunch or not
- **THEN** both pages open, with "Docs" focused

#### Scenario: A pinned split never opened
- **WHEN** an imported pinned split of "News" and "Docs" hasn't been opened, and the user clicks the "Docs" chip
- **THEN** both pages open, with "News" focused

#### Scenario: Its panes swapped
- **WHEN** a pinned split of "News" and "Docs" is focused on "Docs", the user chooses Move Left on "Docs", closes both pages with Cmd+W and clicks the split's row
- **THEN** both pages open, with "Docs", now leading, focused

#### Scenario: After a relaunch
- **WHEN** the split was last focused on "Docs", and the user quits, relaunches and clicks its row
- **THEN** the window shows the split with "Docs" focused

### Requirement: Clicking the favorite split tile
A click on either half of a favorited split's tile SHALL show the split as a click on a split's row does ("Selecting the split row"). A double-click SHALL also take the page of the half clicked back to its pinned URL when it's away from it, and leave the other page as it is.

#### Scenario: Either half
- **WHEN** a favorited split of "Verge" and "Ars" was last focused on "Ars", another tab is shown, and the user clicks the leading half of its tile, "Verge"'s
- **THEN** the split shows with "Ars" focused

#### Scenario: A favorited split that isn't open
- **WHEN** it was focused on "Ars" as its pages closed, and the user clicks the leading half
- **THEN** both pages open, with "Ars" focused

#### Scenario: Double-clicking a half
- **WHEN** both pages have followed a link to another page of their site and the user double-clicks the leading half
- **THEN** "Verge" loads its pinned URL, "Ars" keeps its page, and the focus is where it was last
