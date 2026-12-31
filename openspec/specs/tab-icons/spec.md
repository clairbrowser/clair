# tab-icons Specification

## Purpose

Users can give a tab, pinned tab or favorite an emoji as its icon, as in Arc, which Clair shows in place of the page's icon for as long as the tab lasts.

## Requirements

### Requirement: Changing a tab's icon
Change Icon… in the menu of a Today tab, a pinned tab or a favorite SHALL open macOS's emoji picker at the row's or tile's icon, and the emoji the user chooses SHALL become its icon. It SHALL work whether or not the page is open, and SHALL NOT select the tab. Choosing SHALL show no text field: typing SHALL NOT change the icon, and only one emoji SHALL be kept.

#### Scenario: A Today tab
- **WHEN** the user chooses Change Icon… on the Today tab "Example Domain" and picks 🍎
- **THEN** its row shows 🍎 before "Example Domain", in place of the page's icon

#### Scenario: A favorite whose page isn't open
- **WHEN** the user chooses Change Icon… on the favorite "Mail", whose page isn't open, and picks 📬
- **THEN** its tile shows 📬, and its page stays not open

#### Scenario: Typing
- **WHEN** the emoji picker is closed with Esc while the icon is being chosen, and the user types "a"
- **THEN** the icon stays as it was

### Requirement: The place of an icon being chosen
While the user chooses an icon, a dashed square SHALL show around the icon's place on the row or tile, as on the Space header, and a hidden sidebar that was revealed SHALL stay out. Return, Esc once the picker is closed, or a click elsewhere SHALL end the choosing, and the keyboard SHALL go back to the page.

#### Scenario: Choosing
- **WHEN** the user chooses Change Icon… on a pinned tab
- **THEN** a dashed square shows around its icon until the choosing ends

#### Scenario: The keyboard afterwards
- **WHEN** the user picks an emoji and presses Return
- **THEN** the dashed square goes, the row shows the emoji, and typing goes to the page

### Requirement: Removing a custom icon
The menu of a tab, pinned tab or favorite with a custom icon SHALL offer Remove Icon after Change Icon…, which brings back the icon it would show without one. Delete while choosing an icon SHALL do the same. Without a custom icon the menu SHALL NOT offer Remove Icon.

#### Scenario: Remove Icon
- **WHEN** the favorite "Mail" has the icon 📬 and the user chooses Remove Icon
- **THEN** its tile shows the page's icon again, and its menu no longer offers Remove Icon

#### Scenario: The page's icon changed meanwhile
- **WHEN** a pinned tab with a custom icon loads its pinned URL, whose favicon has changed, and the user chooses Remove Icon
- **THEN** its row shows the new favicon

### Requirement: Where a custom icon shows
A custom icon SHALL show in place of the page's icon wherever Clair shows the tab: its row, tile, chip or segment of a split, a closed folder's popover, a drag, the tab switcher, a media card, and the menus that list tabs. It SHALL show while the page loads, with no spinner. History, bookmarks and the command bar SHALL keep the page's own icon, as they show pages, not tabs.

#### Scenario: The tab switcher
- **WHEN** the tab "Example Domain" has the icon 🍎 and the user opens the tab switcher
- **THEN** its card shows 🍎 beside the title

#### Scenario: In a split
- **WHEN** the tabs "News", with the icon 🗞️, and "Docs", without one, are a split
- **THEN** the split's row shows 🗞️ in the chip of "News" and the page's icon in the chip of "Docs"

#### Scenario: A page that loads without a favicon
- **WHEN** a tab with the icon 🍎 loads a page that has no favicon
- **THEN** its row shows 🍎 throughout, with no spinner

#### Scenario: The command bar
- **WHEN** the tab with the icon 🍎 isn't active, and the user types part of its address in the command bar
- **THEN** its "Switch to Tab" row shows the page's favicon

### Requirement: How a custom icon is drawn
A custom icon SHALL be drawn whole, in the emoji's own colours in Light and Dark Mode, at the size of the page's icon it replaces: its corners SHALL NOT be rounded off, and a black or white emoji SHALL NOT change colour. The ring and the fill of the favorite the window shows SHALL take the emoji's main colour, as they take a favicon's (`favorites`).

#### Scenario: A black emoji in Dark Mode
- **WHEN** the system is in Dark Mode and a tab's icon is ⚫️
- **THEN** its row shows a black circle, not a white one

#### Scenario: The shown favorite's ring
- **WHEN** the favorite "Mail" has the icon 🍏 and the user selects it
- **THEN** its tile has a pale green ring, whatever the colour of the page's favicon

### Requirement: An icon lasts as long as the tab
A custom icon SHALL stay through navigation, to any site, a change of the pinned URL, pinning and unpinning, Move to ›, Restore Last Closed Tab and relaunches that restore the tab, until the user removes it. The page's own icon SHALL NOT change.

#### Scenario: Navigating
- **WHEN** the tab with the icon 🍎 follows a link to another site
- **THEN** its row still shows 🍎

#### Scenario: Pinning and unpinning
- **WHEN** the Today tab with the icon 🍎 is pinned, made a favorite, and moved back to Today
- **THEN** its row or tile shows 🍎 each time

#### Scenario: Another profile's Space
- **WHEN** the tab with the icon 🍎 moves to a Space of another profile, where its page reopens
- **THEN** its row there shows 🍎

#### Scenario: Relaunch
- **WHEN** the user quits with a Today tab and a pinned tab that have custom icons, and relaunches with tabs restored
- **THEN** both rows show their custom icons

### Requirement: A copy keeps the icon
Every copy Clair makes of a tab, pinned tab or favorite SHALL have its custom icon, whether or not its page is open: Duplicate, a duplicated split's pages (`split-view`), a duplicated folder's tabs (`tab-folders`), and a pinned tab's or favorite's copy in a split. The copy's icon SHALL then be its own: changing or removing it SHALL leave the original's.

#### Scenario: Duplicate
- **WHEN** the user chooses Duplicate on the Today tab with the icon 🍎
- **THEN** the new tab's row shows 🍎 too

#### Scenario: Changing the copy's
- **WHEN** the user then changes the copy's icon to 🍐
- **THEN** the copy shows 🍐, and the original still shows 🍎

#### Scenario: A pinned tab whose page isn't open
- **WHEN** the user chooses Duplicate on the pinned tab "Docs", which has the icon 📚 and isn't open
- **THEN** a new Today tab at its pinned URL shows 📚, and "Docs" stays not open

### Requirement: No custom icons in private and blank windows
The menus of tabs in incognito, guest and blank windows SHALL NOT offer Change Icon… or Remove Icon, as they don't offer Rename….

#### Scenario: Incognito
- **WHEN** the user right-clicks a tab's row in an incognito window
- **THEN** the menu offers neither Change Icon… nor Remove Icon
