# Spec Delta

## MODIFIED Requirements

### Requirement: Duplicating a folder
Duplicate SHALL add a folder with the same name directly after the folder, holding a copy of everything in it, at every depth and in order, the tabs with their pinned URLs, names and custom icons (`tab-icons`), none of them open. The copy and every folder in it SHALL be closed, as in Arc.

#### Scenario: Duplicate
- **WHEN** the folder "Docs" holds "Spec", which is open, and the user chooses Duplicate
- **THEN** a second "Docs", closed, follows the first, holding "Spec" not open, and the first "Spec" stays as it was

#### Scenario: With a nested folder
- **WHEN** "Docs" holds the open folder "Drafts" with "Plan", and the user chooses Duplicate on "Docs"
- **THEN** the second "Docs" holds a closed folder "Drafts" with "Plan", not open

#### Scenario: A tab with a custom icon
- **WHEN** the folder "Docs" holds "Spec" with the icon 📐, and the user chooses Duplicate
- **THEN** "Spec" in the second "Docs" shows 📐 too

### Requirement: Icons in the popover
A row's icon in the popover SHALL be the one the tab's row in the sidebar shows (`pinned-tabs`): its custom icon (`tab-icons`), or else, away from its pinned URL, the current page's. A tab without a favicon SHALL show the faint square of "A row without a favicon" (`sidebar`), or a spinner while its page loads.

#### Scenario: Away from the pinned URL
- **WHEN** "Spec", in the closed folder "Docs", shows a page of another site
- **THEN** its row in the popover shows that page's icon and title

#### Scenario: A tab without a favicon
- **WHEN** "Docs" holds "Spec", whose page has no favicon and isn't loading
- **THEN** the row of "Spec" in the popover shows a faint square before its name

#### Scenario: A custom icon
- **WHEN** "Spec", in the closed folder "Docs", has the icon 📐
- **THEN** its row in the popover shows 📐
