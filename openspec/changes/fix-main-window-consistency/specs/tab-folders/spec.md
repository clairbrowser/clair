## ADDED Requirements

### Requirement: Icons in the popover
A row's icon in the popover SHALL be the one the tab's row in the sidebar shows (`pinned-tabs`): away from its pinned URL, the current page's. A tab without a favicon SHALL show the faint square of "A row without a favicon" (`sidebar`), or a spinner while its page loads.

#### Scenario: Away from the pinned URL
- **WHEN** "Spec", in the closed folder "Docs", shows a page of another site
- **THEN** its row in the popover shows that page's icon and title

#### Scenario: A tab without a favicon
- **WHEN** "Docs" holds "Spec", whose page has no favicon and isn't loading
- **THEN** the row of "Spec" in the popover shows a faint square before its name

## MODIFIED Requirements

### Requirement: The popover's tabs
The popover SHALL list every pinned tab in the folder, at any depth, in the sidebar's order, as one flat list without rows for the folders in it, and each pinned split as one row. A row SHALL show the tab's icon and its name, or else its title, as its row in the sidebar does. A split's SHALL show an icon for each page, 20 points apart, and its name, or else both titles with a line between, the longer cut first where they don't fit.

#### Scenario: The order
- **WHEN** "Docs" holds "Spec" and then "Plan", and "Plan" was shown last
- **THEN** the popover lists "Spec" and then "Plan"

#### Scenario: Nested folders
- **WHEN** "Docs" holds "Spec", then the folder "Drafts", which holds "Plan", then "Notes"
- **THEN** the popover lists "Spec", "Plan" and "Notes", and not "Drafts"

#### Scenario: A split
- **WHEN** "Docs" holds a pinned split of "News" and "Plan"
- **THEN** the popover lists them in one row, with both icons and then "News", a line and "Plan"

#### Scenario: A named split
- **WHEN** the user has named that split "Reading"
- **THEN** its row shows both icons and "Reading"

### Requirement: Choosing a tab in the popover
The first row SHALL be highlighted as the popover shows and after each change of the text. Down and Up SHALL move the highlight and go round at the ends. Return, or a click on a row, SHALL show that tab, loading its page if it isn't open, and close the popover; a split's row SHALL show the split. The folder SHALL stay closed and list the tab. The row under the pointer SHALL be highlighted too. A row's menu SHALL hold Copy Link, or a split's Copy Links, and rows SHALL NOT be draggable.

#### Scenario: A click
- **WHEN** the popover of the closed folder "Docs" shows "Spec", whose page isn't open, and the user clicks it
- **THEN** the window shows the page of "Spec", the popover closes, and "Docs" stays closed and lists "Spec"

#### Scenario: Return
- **WHEN** the user types "ki" in the popover, which then lists "Kiwi" first, and presses Return
- **THEN** the window shows "Kiwi", and the popover closes

#### Scenario: Down and Up
- **WHEN** the popover lists three tabs with the first highlighted, and the user presses Down once and then Up twice
- **THEN** the third is highlighted

#### Scenario: A page of a split
- **WHEN** the user clicks the row of an open split whose trailing page had the keyboard last
- **THEN** the window shows the split, with the keyboard in that page

#### Scenario: A split that isn't open
- **WHEN** the user clicks the row of a split of "News" and "Plan" whose pages aren't open
- **THEN** both load as a split, with the keyboard in the page of "Plan", as from its row in the sidebar

#### Scenario: Return with no match
- **WHEN** the popover shows "No tabs matching that search", and the user presses Return
- **THEN** nothing happens

#### Scenario: A row's menu
- **WHEN** the user right-clicks "Spec" in the popover and chooses Copy Link
- **THEN** the clipboard holds the link of "Spec", as Copy Link in the sidebar copies it

#### Scenario: A split's menu
- **WHEN** the user right-clicks a split's row in the popover and chooses Copy Links
- **THEN** the clipboard holds both pages' links, a line each
