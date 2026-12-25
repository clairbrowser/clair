# Spec Delta

## MODIFIED Requirements

### Requirement: The tab a new-tab split splits
New Tab in a tab's Split with Tab › context menu SHALL split that tab, whichever tab the window shows. View › Add Split View, New Split in the plus menu, New Tab in Tabs › Split with Tab › and New Tab in the split button's menu SHALL split the shown tab. In a window with no tab (`spaces`, "A window with no tab"), which has none to split, they SHALL be disabled.

#### Scenario: From another tab's menu
- **WHEN** the window shows "Mail" and the user chooses New Tab from the Split with Tab › menu of the Today tab "News"
- **THEN** the window shows a split of "News" and a new tab page, the new tab trailing and focused, and "Mail" isn't in a split

#### Scenario: From the menu bar
- **WHEN** the window shows "Mail" and the user chooses Tabs › Split with Tab › New Tab
- **THEN** the window shows a split of "Mail" and a new tab page

#### Scenario: No tab
- **WHEN** a window shows no tab
- **THEN** View › Add Split View and the plus menu's New Split are disabled, and ⌃⇧= makes no tab and no split

### Requirement: Splitting with a new tab
New Tab in a Split with Tab menu, View › Add Split View (⌃⇧=) and the plus menu's New Split SHALL make a split of its target tab (see "The tab a new-tab split splits") and a new tab on the new tab page, trailing and focused, and open the command bar centred on the new pane, as in Arc. While the page is split, Add Split View and New Split SHALL show the toast "Cannot Add New Pane".

#### Scenario: Add Split View
- **WHEN** the window shows "News" alone and the user presses ⌃⇧=
- **THEN** a split shows "News" and a new tab page, the new tab trailing and focused, with the command bar centred on it

#### Scenario: Choosing a page
- **WHEN** the user presses ⌃⇧=, types `example.com` and presses Return
- **THEN** the trailing pane loads `example.com`, and its back button is disabled

#### Scenario: Esc
- **WHEN** the user presses ⌃⇧= and then Esc
- **THEN** the command bar closes, the new pane closes with it, and "News" shows alone, with no new tab listed

#### Scenario: Already split
- **WHEN** the page is split and the user presses ⌃⇧=
- **THEN** the toast "Cannot Add New Pane" shows, and the split doesn't change

## ADDED Requirements

### Requirement: A new pane goes with its command bar
The page chosen in the command bar of a split's new pane ("Splitting with a new tab") SHALL load in the new tab in place of its new tab page, so Back from that page has nowhere to go. Closing the command bar without choosing a page, as with Esc, SHALL close the new pane and its tab, as in Arc, leaving the target tab alone.

#### Scenario: Back after choosing a page
- **WHEN** the user presses ⌃⇧=, chooses `example.com` in the command bar, and it has loaded
- **THEN** the pane's back button is disabled, and Cmd+[ keeps the page

#### Scenario: A click outside the command bar
- **WHEN** the user presses ⌃⇧= and clicks beside the command bar
- **THEN** the command bar and the new pane close, and the target tab shows alone

#### Scenario: Selecting another tab instead
- **WHEN** the user presses ⌃⇧= and clicks "Mail" in the sidebar
- **THEN** "Mail" shows, "News" isn't in a split, and no new tab is listed
