# Spec Delta

## MODIFIED Requirements

### Requirement: Duplicating a split
Duplicate in the split's menu SHALL open a copy of each page as a new Today split, in the same pane order and with the same ratio, with the split's name and each page's custom name and icon, and show it. It SHALL be the row directly below a Today split, and the first row of Today for a pinned or favorited split, which SHALL stay as it was.

#### Scenario: A Today split
- **WHEN** the user chooses Duplicate on a Today split of "News" and "Docs" at a 2:1 ratio
- **THEN** a second split of "News" and "Docs" at a 2:1 ratio is the row below it, and the window shows it

#### Scenario: A pinned split
- **WHEN** the user chooses Duplicate on a pinned split of "Mail" and "Calendar"
- **THEN** a Today split of copies of "Mail" and "Calendar" is the first row of Today, and the pinned split stays pinned

#### Scenario: A named split
- **WHEN** the user chooses Duplicate on a split named "Morning" whose first page has the icon 🗞️
- **THEN** the new split is named "Morning" too, and its first page has the icon 🗞️

#### Scenario: Renaming the copy
- **WHEN** the user then renames the new split "Evening"
- **THEN** the first split is still named "Morning"

## ADDED Requirements

### Requirement: The name and icon of a copy in a split
The copy of a pinned tab's or favorite's page that a split takes ("A split with a pinned tab or favorite") SHALL have its custom name and icon (`tab-names`, `tab-icons`), whether or not that page is open.

#### Scenario: A favorite with a name and an icon
- **WHEN** the window shows "News" and the user drops the favorite named "Mail", with the icon 📬, on the page's trailing half
- **THEN** the split row's trailing chip shows 📬 and "Mail", and the favorite keeps its own

#### Scenario: A pinned tab whose page isn't open
- **WHEN** the user drops the pinned tab named "Docs", whose page isn't open, on the page's trailing half
- **THEN** the trailing chip reads "Docs", and the pinned tab stays not open
