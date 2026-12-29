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
