# Spec Delta

## MODIFIED Requirements

### Requirement: The split row's menu
Right-clicking a split's row SHALL open one menu for the whole split, as in Arc, the same wherever the row is clicked. A Today split's SHALL offer, with a divider between each group: Separate Tabs, Pin Tab and Rename…, which names the split ("Naming a split"); the heading "Tabs" and a submenu per page; Duplicate and Move to › (`spaces`); Close Split View and Close Tabs Below. Items a tab's menu leaves out in incognito, guest and blank windows (`sidebar`, "Today tab menu") SHALL be left out here too.

#### Scenario: Copy Link
- **WHEN** the user chooses "Docs" › Copy Link from that menu
- **THEN** the URL of "Docs" is copied

#### Scenario: Rename…
- **WHEN** the user chooses Rename… from that menu
- **THEN** the split's row turns into a field naming the split, and "Docs" keeps its title

#### Scenario: The same menu on either chip
- **WHEN** the user right-clicks the "News" chip instead
- **THEN** the menu is the same

#### Scenario: A Today split's menu
- **WHEN** the user right-clicks the "Docs" chip of a Today split of "News" and "Docs"
- **THEN** the menu offers Separate Tabs, Pin Tab, Rename…, a divider, the heading "Tabs", "News" ›, "Docs" ›, a divider, Duplicate, Move to, a divider, Close Split View and Close Tabs Below

#### Scenario: In an incognito window
- **WHEN** the user right-clicks a split's row in an incognito window
- **THEN** the menu offers Separate Tabs, a divider, the heading "Tabs", a submenu per page, a divider, Duplicate, a divider, Close Split View and Close Tabs Below

### Requirement: Splits in private windows
Incognito, guest and blank windows SHALL support splits as other windows do, without the pin and favorite items.

#### Scenario: Incognito
- **WHEN** the user Option+clicks a link in an incognito window
- **THEN** the link opens as the trailing pane of a split in that window
