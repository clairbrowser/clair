# Spec Delta

## ADDED Requirements

### Requirement: What Move to lists
Move to › in the menu of a Today tab, a pinned tab, a split of either or a selection of them SHALL list Favorites first, beside a star, which makes them favorites (`favorites`), then, with more than one Space, a divider and every other Space. Incognito and guest windows SHALL offer no Move to ›.

#### Scenario: Several Spaces
- **WHEN** a window shows "Home", there are also "Work" and "Research", and the user opens Move to in a tab's menu
- **THEN** it lists Favorites beside a star, a divider, "Work" and "Research"

#### Scenario: One Space
- **WHEN** there is one Space and the user opens Move to in a tab's menu
- **THEN** it lists Favorites alone, with no divider

## MODIFIED Requirements

### Requirement: Moving a tab to another Space
Choosing a Space in Move to › in a tab row's context menu SHALL put a Today tab at the top of that Space's list and a pinned tab at the end of its pinned section. Moving the active tab SHALL switch the window to that Space, showing the tab; moving another tab SHALL leave the window as it is and show "Tab was moved to" and the Space's name, in the popup Copy URL uses. Within a profile the tab SHALL keep its page; across profiles, `profiles` applies.

#### Scenario: Moving the active tab
- **WHEN** a window shows "Home" on a tab, and the user moves that tab to "Research"
- **THEN** the window shows "Research" with the tab first in its list and active, and "Home" no longer lists it

#### Scenario: Moving a tab
- **WHEN** a window shows "Home" on the tab "Docs", and the user moves the tab "Maps", which has a half-filled form, to "Research", which uses the same profile
- **THEN** the window keeps showing "Docs" in "Home", "Maps" is first in "Research" with the form as it was, and a notice says "Tab was moved to Research"

#### Scenario: One Space
- **WHEN** there is one Space
- **THEN** Move to lists no Space, only Favorites

#### Scenario: Moving a pinned tab
- **WHEN** "Research" has two pinned tabs, and the user moves the pinned tab "Mail" from "Home" to "Research"
- **THEN** "Mail" is the third pinned tab of "Research", with its pinned URL and name, and "Home" no longer lists it
