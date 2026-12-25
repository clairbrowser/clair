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
