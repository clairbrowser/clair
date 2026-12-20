# Tasks

## 1. The tooltip's chip and place

- [ ] 1.1 Add `Tooltip.chip` and show it in `TooltipContentView` between the text and the keys (design D2); verify with a tooltip test that the view holds the chip's text between its title and its keys, and none for a tooltip without one, and with `expectSoundLayout` at the tooltip's fitting size
- [ ] 1.2 Add `Tooltip.placement` and place the capsule above a rectangle in `TooltipWindow.show` (design D1); verify with a test that the capsule's leading edge and bottom edge follow the rectangle, and that the pointer's placement is as before
- [ ] 1.3 Describe the chip and the placement in `docs/native-window.md` where it describes the tooltip; verify the section reads true against the code

## 2. The switcher's tooltip

- [ ] 2.1 Give `SpacesLogic.SwitcherItem` its profile's name, nil with one profile, and its shortcut's keys, empty from the tenth Space on (design D2); verify with a `SpacesLogic` test of two profiles, one profile and ten Spaces
- [ ] 2.2 Read the profiles in `SidebarFooterView.update()` and show each item's tooltip through `TooltipCenter`, above the switcher at the footer's inset, in place of `toolTip` (design D1); verify with a `SidebarFooterTests` test that the first and the last item give tooltips with the same rectangle, and an observation test that renaming a profile changes an item's tooltip after a layout pass

## 3. The compact strip

- [ ] 3.1 Turn compact below 22 pt with a 22.5 pt wide item (design D3); verify by moving `nineSpacesTurnCompactInANarrowSidebar`, `compactnessComesFromTheRoom` and `anotherSpaceShownInACompactStripTakesTheWideItem` to the new widths, with a case at exactly 22 pt, and that `nineSpacesFitBetweenTheButtons` and `theLayoutIsSoundAtEachSidebarWidth` still pass
- [ ] 3.2 Make the hovered item the wide one in a compact strip, with no fill, and the current one a small dot (design D4); verify with a `SidebarFooterTests` test that hovering the fourth of nine Spaces gives it 22.5 pt and the current one the others' width, that the strip keeps its width, that leaving puts it back, and that a whole strip's frames don't change under the pointer
- [ ] 3.3 Keep the wide item during a press and a reorder drag (design D4); verify the reorder suite passes with a compact strip in `aDropMovesTheSpace`

## 4. Motion

- [ ] 4.1 Draw an item as its grey icon, its full-colour icon and its dot, each a layer (design D5), with the looks of D4's table; verify with a test of each row of the table that reads the layers' opacities and the dot's size, in a whole and in a compact strip
- [ ] 4.2 Animate the colours, the dot, the fill and the strip's layout over `SpaceSwitcherView.motion`, and not at all with Reduce Motion on, on a resize or on first show (design D5); verify with a test that a hover in a compact strip adds animations to the item's layers, and none with `reducesMotion` answering true
- [ ] 4.3 Describe the wide item and the motion in `docs/native-window.md` where it describes the switcher; verify the section reads true against the code

## 5. Checks

- [ ] 5.1 Add states to `tests/probe/compare.sh` for the switcher under the pointer in a whole strip, in a compact strip, and with its tooltip, and list them in `tests/probe/README.md`; verify `compare.sh --list` shows them in their group
- [ ] 5.2 Run `tests/probe/compare.sh` with those states and the existing switcher states in light, dark and narrow; verify they match `arc-reference/README.md`, settle design.md's open question on the fill's size, and put the pixel report in the pull request
- [ ] 5.3 Record a keyboard switch and a hover in a compact strip with `tests/probe/record.sh`; verify the durations against `arc-reference/README.md` frame by frame
- [ ] 5.4 Run `tests/probe/resize-walk.sh --states` with the states that show the switcher; verify it reports no layout fault
- [ ] 5.5 Run `scripts/check-localization.sh` and add the Changie fragment; verify the check passes and `changie` lists the fragment

## Workflow follow-up

- Sync the delta spec into `openspec/specs/sidebar/spec.md` and archive the change in the same pull request, with `arc-reference/`.
