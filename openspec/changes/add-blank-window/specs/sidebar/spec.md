# Spec Delta

## MODIFIED Requirements

### Requirement: Sidebar footer
The sidebar SHALL end in a footer, as in Arc, however short the tab list is: the downloads button leading, the Space switcher in the middle and a plus button trailing. The switcher SHALL show one item per Space, the current one darker, and SHALL be absent with one Space and in incognito, guest and blank windows. The plus button SHALL open the plus menu, and SHALL show no tooltip, as Arc's.

#### Scenario: Plus menu
- **WHEN** the user clicks the footer's plus button
- **THEN** a popover shows New Space, New Folder, New Split with ⌃⇧= and New Tab with ⌘T, and choosing New Tab opens the command bar for a new tab

#### Scenario: No tooltip on the plus button
- **WHEN** the pointer rests on the footer's plus button
- **THEN** no tooltip shows

#### Scenario: Line above the footer
- **WHEN** the window has more tabs than the list can show, and the list is at its start
- **THEN** a line shows between the list and the footer, and it goes once tabs are closed until the rest fit

#### Scenario: Switcher with two Spaces
- **WHEN** there are two Spaces and the window shows the first
- **THEN** the footer shows two items between the downloads button and the plus, the first darker

#### Scenario: One Space
- **WHEN** there is one Space
- **THEN** the footer shows no switcher

### Requirement: Plus menu
The footer's plus menu SHALL be a popover of Clair's own, as Arc's, never a system menu. It SHALL offer New Space, New Folder (`tab-folders`), a line, New Split (⌃⇧=, `split-view`) and New Tab (⌘T), which opens the command bar as Cmd+T does: Arc's rows but Easel and Boost. Each row SHALL show an icon before its title, and its shortcut, if any, at its trailing end. Incognito, guest and blank windows SHALL offer New Tab only.

#### Scenario: The items
- **WHEN** the user clicks the footer's plus button
- **THEN** the popover shows New Space, New Folder, a line, New Split with ⌃⇧= and New Tab with ⌘T, each with its icon

#### Scenario: Incognito
- **WHEN** the user clicks the plus button of an incognito window
- **THEN** the popover shows New Tab only

#### Scenario: New Space
- **WHEN** the user chooses New Space in the popover
- **THEN** the popover closes and the New Space form shows

#### Scenario: New Folder
- **WHEN** the user chooses New Folder in the popover
- **THEN** the popover closes and a new folder shows among the pinned tabs with its name field open

#### Scenario: New Split
- **WHEN** the window shows "News" alone and the user chooses New Split in the popover
- **THEN** the popover closes, and a split shows "News" and a new tab page, the new tab trailing and focused, with the command bar centred on it

#### Scenario: New Split while split
- **WHEN** the page is split and the user chooses New Split in the popover
- **THEN** the popover closes, the toast "Cannot Add New Pane" shows, and the split doesn't change

### Requirement: The sidebar's own menu
Right-clicking the sidebar between the Space header and the footer where there is no row or control, or right-clicking the "New Tab" row, SHALL open the Space header's menu (`spaces`) at the pointer, as in Arc. The "New Tab" row SHALL show its hover pill while the menu is open. Incognito, guest and blank windows SHALL open no menu there.

#### Scenario: Below the tabs
- **WHEN** the user right-clicks the empty sidebar below the last Today tab
- **THEN** the Space header's menu opens, offering New Folder

#### Scenario: The "New Tab" row
- **WHEN** the user right-clicks the "New Tab" row
- **THEN** the Space header's menu opens, and the row shows its hover pill

#### Scenario: Incognito
- **WHEN** the user right-clicks the empty sidebar of an incognito window
- **THEN** no menu opens
