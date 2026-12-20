# Tasks

## 1. The tooltip's chip and place

- [x] 1.1 Add `Tooltip.chip` and show it in `TooltipContentView` between the text and the keys (design D2); verify with a tooltip test that the view holds the chip's text between its title and its keys, and none for a tooltip without one, and with `expectSoundLayout` at the tooltip's fitting size
- [x] 1.2 Add `Tooltip.placement` and place the capsule above a rectangle in `TooltipWindow.show` (design D1); verify with a test that the capsule is centred over the rectangle with its bottom edge above it, that a rectangle at the screen's edge keeps the capsule on the screen, and that the pointer's placement is as before
- [x] 1.3 Add `Tooltip.group` and pass a showing tooltip's window on to the next owner of its group, with the grace after the pointer leaves (design D1a); verify with tooltip tests that a second control of the group shows its tooltip with no delay once the first's shows, that it waits for the delay when none shows yet, that a control of no group or another group still waits, that the tooltip hides once the grace has passed, and that a click hides it at once, each waiting on the centre's state and not for a fixed time
- [x] 1.4 Describe the chip, the placement and the groups in `docs/native-window.md` where it describes the tooltip; verify the section reads true against the code

## 2. The switcher's tooltip

- [x] 2.1 Give `SpacesLogic.SwitcherItem` its profile's name, nil with one profile, and its shortcut's keys, empty from the tenth Space on (design D2); verify with a `SpacesLogic` test of two profiles, one profile and ten Spaces
- [x] 2.2 Read the profiles in `SidebarFooterView.update()` and show each item's tooltip through `TooltipCenter`, above its own frame and in the switcher's group, in place of `toolTip` (design D1, D1a); verify with a `SidebarFooterTests` test that each item's tooltip has that item's frame on the screen, also after the item widens in a compact strip, and an observation test that renaming a profile changes an item's tooltip after a layout pass

## 3. The compact strip

- [x] 3.1 Make an item 34 × 32 pt with no overlap, its fill and focus ring 6 pt round, and its narrowest 7 pt (design D3, D3a); verify by moving `eachSpaceHasAnItemBetweenTheButtons`, `theNewSpaceDotKeepsItsWidth` and `expectEvenlySpaced` to the new sizes, with a test that the hovered item's fill layer has the item's bounds at 34 pt and at 27 pt
- [x] 3.2 Turn compact below 22 pt with a 22.5 pt wide item (design D3); verify by moving `nineSpacesTurnCompactInANarrowSidebar`, `compactnessComesFromTheRoom` and `anotherSpaceShownInACompactStripTakesTheWideItem` to the new widths, with a case at exactly 22 pt, and that `nineSpacesFitBetweenTheButtons` and `theLayoutIsSoundAtEachSidebarWidth` still pass
- [x] 3.3 Make the hovered item the wide one in a compact strip, with no fill, and the current one a small dot (design D4); verify with a `SidebarFooterTests` test that hovering the fourth of nine Spaces gives it 22.5 pt and the current one the others' width, that the strip keeps its width, that leaving puts it back, and that a whole strip's frames don't change under the pointer
- [x] 3.4 Keep the wide item during a press and a reorder drag (design D4); verify the reorder suite passes with a compact strip in `aDropMovesTheSpace`

## 4. Motion

- [x] 4.1 Draw an item as its grey icon, its full-colour icon and its dot, each a layer (design D5), with the looks of D4's table; verify with a test of each row of the table that reads the layers' opacities and the dot's size, in a whole and in a compact strip
- [x] 4.2 Animate the colours, the dot, the fill and the strip's layout over `SpaceSwitcherView.motion`, and not at all with Reduce Motion on, on a resize or on first show (design D5); verify with a test that a hover in a compact strip adds animations to the item's layers, and none with `reducesMotion` answering true
- [x] 4.3 Describe the wide item and the motion in `docs/native-window.md` where it describes the switcher; verify the section reads true against the code

## 5. More Spaces than fit

- [x] 5.1 Hold the strip in a horizontal scroll view without scrollers and make the footer's row end at the footer's edge (design D6); verify by replacing `moreThanFitPushThePlusOut` with a `SidebarFooterTests` test that fourteen Spaces at 164 pt leave the plus where two Spaces do, with the strip's document wider than its clip view, and that nine Spaces don't scroll; add the fourteen-Space case to `theLayoutIsSoundAtEachSidebarWidth`
- [x] 5.2 Scroll the current Space's item into view when it changes, and on a resize (design D6); verify with a test that showing the fourteenth Space brings its item's frame inside the clip view's, and that the New Space form's dot is in view when the form opens
- [x] 5.3 Describe the scrolling strip in `docs/native-window.md` and correct `SidebarFooterView`'s and `SpaceSwitcherView`'s header comments; verify they read true against the code

## 6. Checks

- [ ] 6.1 Add states to `tests/probe/compare.sh` for the switcher under the pointer in a whole strip, in a compact strip, with its tooltip, and with more Spaces than fit, scrolled to its start and to its end, and list them in `tests/probe/README.md`; verify `compare.sh --list` shows them in their group
- [ ] 6.2 Run `tests/probe/compare.sh` with those states and the existing switcher states in light, dark and narrow; verify they match `arc-reference/README.md`, the fill's 34 × 32 pt among them, and put the pixel report in the pull request
- [ ] 6.3 Record a keyboard switch and a hover in a compact strip with `tests/probe/record.sh`; verify the durations against `arc-reference/README.md` frame by frame
- [ ] 6.4 Run `tests/probe/resize-walk.sh --states` with the states that show the switcher; verify it reports no layout fault
- [ ] 6.5 Run `scripts/check-localization.sh` and add the Changie fragment; verify the check passes and `changie` lists the fragment

## Workflow follow-up

- Sync the delta spec into `openspec/specs/sidebar/spec.md` and archive the change in the same pull request, with `arc-reference/`.
