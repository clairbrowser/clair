# Spec Delta

## MODIFIED Requirements

### Requirement: Space switcher follows the sidebar's width
As in Arc, the footer's Space switcher SHALL follow the sidebar's width. Its items SHALL narrow evenly when the room between the buttons runs out. Once they would be narrower than 22 points, the strip SHALL be compact: every Space's item but the current one's SHALL be a small dot, icons too, while the current one's SHALL keep 22.5 points and show its icon or its dot. The strip SHALL turn compact, and whole again, without an animation.

#### Scenario: Switcher in a narrow sidebar
- **WHEN** there are nine Spaces, the second with an icon, the window shows the first, and the user narrows the sidebar from 400 to 228 points
- **THEN** the switcher's items narrow, and at 228 points the second Space's item and the seven without an icon are small dots, and the first's is a larger, darker dot

#### Scenario: Switcher in a wide sidebar
- **WHEN** there are three Spaces, or nine in a sidebar of 300 points or wider
- **THEN** each item shows its Space's icon, or a dot for a Space without one

#### Scenario: Items of exactly 22 points
- **WHEN** the sidebar is narrowed until the switcher's items are exactly 22 points wide, then by one more point
- **THEN** every item shows its icon or its dot at 22 points, and the strip is compact one point narrower

## ADDED Requirements

### Requirement: Space switcher with room to spare
Where the footer has more room than the switcher's items need, as in Arc, the items SHALL be 34 points apart and no further, however wide the sidebar, and the strip SHALL be centred between the footer's buttons.

#### Scenario: Switcher with room to spare
- **WHEN** there are seven Spaces in a sidebar of 400 points, and the user widens it to 500
- **THEN** at both widths the items are 34 points apart, and the strip is as far from the downloads button as from the plus button

### Requirement: Space switcher tooltip
Resting the pointer on a switcher item SHALL show Clair's tooltip after its usual delay, as Arc's: the Space's name, then a chip with the name of the Space's profile, then the keys of the Space's shortcut, in one line. The chip SHALL show only while there is more than one profile, and the keys only for the first nine Spaces. The tooltip SHALL sit above the switcher, centred over the item the pointer is on, and moved sideways only as far as keeps it on the screen.

#### Scenario: Second Space of two profiles
- **WHEN** there are two profiles, the second Space is "Work" and uses the profile "Office", and the pointer rests on its item
- **THEN** a tooltip above the switcher shows "Work", a chip with "Office", and the keys ⌃ and 2

#### Scenario: One profile
- **WHEN** there is one profile and the pointer rests on the first Space's item
- **THEN** the tooltip shows the Space's name and the keys ⌃ and 1, and no chip

#### Scenario: Tenth Space
- **WHEN** there are ten Spaces and the pointer rests on the tenth's item
- **THEN** the tooltip shows no keys

#### Scenario: Centred over its item
- **WHEN** the window is away from the screen's edges and the pointer rests on the first Space's item, then on the last's
- **THEN** each tooltip is centred over its own item, and both have the same bottom edge, above the switcher

#### Scenario: Window at the screen's edge
- **WHEN** the window's leading edge is the screen's and the pointer rests on the first Space's item, whose tooltip is wider than the room before the item's middle
- **THEN** the tooltip starts at the screen's edge, whole, and is no longer centred over the item

### Requirement: Space switcher tooltip follows the pointer
While a switcher item's tooltip shows, moving the pointer onto another item SHALL show that item's tooltip at once, as Arc's, in its own place and without hiding in between or waiting for the delay. Moving the pointer off the switcher SHALL hide the tooltip within 0.1 seconds, and coming back once it has hidden SHALL wait for the delay again. A click SHALL hide it until the pointer leaves the item, as for Clair's other tooltips.

#### Scenario: From one item to the next
- **WHEN** the first Space's tooltip shows and the pointer moves onto the second Space's item
- **THEN** the tooltip shows the second Space's name, profile and keys at once, centred over the second item

#### Scenario: Before the tooltip shows
- **WHEN** the pointer crosses the first item and comes to rest on the second before any tooltip has shown
- **THEN** the second Space's tooltip shows after the usual delay

#### Scenario: Leaving and coming back
- **WHEN** a tooltip shows, the pointer moves up onto the tab list, and then back onto an item
- **THEN** the tooltip hides within 0.1 seconds of the pointer leaving, and, once hidden, shows again only after the delay

### Requirement: Switcher item's size and fill
As in Arc, a switcher item SHALL be 34 points wide where the footer has room and 32 points high, and the items SHALL touch without overlapping. The fill an item shows under the pointer SHALL be the item's size, with rounded corners as the footer's buttons have. A press anywhere in an item's box SHALL be that item's.
#### Scenario: The fill's size
- **WHEN** the pointer is on an item in a sidebar wide enough for the items' widest, then in one where they have narrowed to 27 points
- **THEN** the fill is 34 points wide and 32 high in the first and 27 wide and 32 high in the second, and it covers no part of a neighbouring item

### Requirement: Switcher item under the pointer
In a whole strip, the item under the pointer SHALL show a fill, and its icon in full colour or its dot darker, with no item moving. In a compact strip, as in Arc, the item under the pointer SHALL be the wide one, showing its Space's icon in full colour or the large dot, while the current Space's item is a small dot like the others, and no fill SHALL show. The strip's width SHALL stay the same. When the pointer leaves the strip, the current Space's item SHALL be the wide one again.

#### Scenario: Hovering in a whole strip
- **WHEN** the strip is whole and the pointer is on the item of a Space that isn't current and has an icon
- **THEN** the item shows the hover fill and its icon in full colour, and every item keeps its frame

#### Scenario: Hovering another Space in a compact strip
- **WHEN** the strip is compact, the window shows the first Space, and the pointer is on the item of the fourth, which has an icon
- **THEN** the fourth's item is 22.5 points wide and shows its icon in full colour without a fill, the first's is a small dot, and the strip is as wide as before

#### Scenario: Leaving a compact strip
- **WHEN** the pointer then leaves the switcher
- **THEN** the first Space's item is the wide one again, and the fourth's is a small dot

#### Scenario: Hovering the current Space in a compact strip
- **WHEN** the strip is compact and the pointer is on the current Space's item
- **THEN** the strip looks as it does without the pointer

### Requirement: Space switcher motion
As in Arc, the switcher SHALL animate what changes in it in under 0.2 seconds: an icon's colour fades when its Space becomes or stops being current or hovered; a dot grows or shrinks between its sizes; the hover fill fades in and out; and in a compact strip the items slide as the wide item changes. With Reduce Motion on, each of these SHALL change at once.

#### Scenario: Switching Spaces in a whole strip
- **WHEN** the strip is whole, the window shows the third Space and the user presses Ctrl+4
- **THEN** the third Space's icon fades to grey as the fourth's takes its colour, and no item moves

#### Scenario: Switching Spaces in a compact strip
- **WHEN** the strip is compact, the window shows the fourth Space and the user presses Ctrl+1
- **THEN** the first Space's item widens as the fourth's narrows to a small dot, and the items between them slide to their new places

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on, the strip is compact and the pointer moves onto another Space's item
- **THEN** the items are in their new places and sizes at once

### Requirement: Space switcher scrolls when it doesn't fit
With more Spaces than the switcher's room holds at its items' narrowest, the strip SHALL keep its room between the footer's buttons, be clipped at its ends and scroll sideways, as Arc's, without a visible scroller. The downloads button and the plus button SHALL keep their places. When the current Space changes, the strip SHALL scroll just far enough to show that Space's item whole. Hovering an item and its tooltip SHALL work as in a strip that fits.

#### Scenario: More Spaces than fit
- **WHEN** there are fourteen Spaces in a sidebar of 164 points
- **THEN** the plus button is where it is with two Spaces, the strip ends before it, the last Spaces' items are out of sight, and no scroller shows

#### Scenario: Scrolling the strip
- **WHEN** the user then scrolls sideways over the switcher
- **THEN** the items move under the pointer until the last Space's item shows, and clicking it shows that Space

#### Scenario: Switching to a Space out of sight
- **WHEN** the strip shows its first items, the window shows the first Space, and the user chooses the fourteenth from the Spaces menu
- **THEN** the strip scrolls until the fourteenth Space's item shows whole, as the wide item

#### Scenario: Spaces that fit
- **WHEN** there are nine Spaces in a sidebar of 164 points
- **THEN** every item shows and the strip doesn't scroll
