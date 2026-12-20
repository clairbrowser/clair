# Tasks

## 1. The rows and the place

- [ ] 1.1 Give `SpacesLogic.PlusMenuItem` its symbol (`plus.rectangle.portrait`, `folder`, `plus.rectangle`), title and shortcut (D3), with "New Space" synced into the string catalog and the plus menu's "New Space…" removed from `SidebarFooterView`. Verify with `scripts/check-localization.sh`, and with a unit test that an incognito window's items are New Tab alone.
- [ ] 1.2 Add `Metrics.PlusMenu` and the place of D4, pure: the body's frame and the arrow's tip from the button's and the window's frames. Verify with unit tests: a 300 pt sidebar (trailing edges equal), the 164 pt sidebar (8 pt inside the window, the arrow on the button), and the heights for three rows and for one.
- [ ] 1.3 Add the highlight's moves, pure (D3): the last row first, Up and Down going round, one row staying put. Verify with unit tests for the scenarios "Up past the first row" and "One row" of `specs/sidebar/spec.md`.

## 2. The panel and the button

- [ ] 2.1 Add `PlusMenuPanel` and its content view (D1, D2, D3): the drawn surface with its arrow, the rows, the line and the highlight, with the accessibility roles and identifiers of D5. Verify with unit tests: `expectSoundLayout(of:sizes:)` with three rows and with one; an observation test that changes `showsSpaces` and finds the rows changed after a layout pass; and the rows' roles and identifiers.
- [ ] 2.2 Take the pointer, the keys and the clicks in the content view (D3): the highlight under the pointer, Up, Down, Return, Esc, and a click that chooses. Verify with unit tests with a recording `WindowActions`, for each scenario of "Choosing in the plus menu".
- [ ] 2.3 Add `PlusMenuPresenter` and `model.isPlusMenuOpen` (D6): show as a key child window, fade and grow, close with and without a choice, swallow the closing click, count in `isSidebarPopoverOpen`, and suppress the folder's popover. Verify with unit tests that `isSidebarPopoverOpen` and `isWindowKey` hold while it shows, that a choice closes before its action runs, and that Reduce Motion shows it without a fade.
- [ ] 2.4 Change the button (D5): `onClick` in place of `makeMenu`, the click that closes ignored, the × by a transform on the glyph's layer, no hover fill or tooltip while open, and the menu button's role and title stated. Verify with unit tests in `SidebarFooterTests`: the glyph's transform open and closed, with and without Reduce Motion; the button's role and title; and that a click while open closes and doesn't open again. Then check by hand with `tests/probe/` against `specs/` and `arc-reference/`, with recordings at 60 fps: the fade, the turn and their timing; the panel's first frame after the click (Risks); the window's look as the panel takes the keyboard; typing in a page before and after Esc; VoiceOver on the button and the rows; the sidebar revealed beside the window; full screen; and Arc's three unknowns with a real press. Record in `design.md` anything that differs.
- [ ] 2.5 Tune the surface, the tints and the shadow beside `arc-reference/` in Light and Dark Mode, with the accent colours Blue, Green and Graphite. Replace `compare.sh`'s `menu-new` state with one that captures the panel (`panel-menu-new`, in `[footer]`), and keep `guest-new`. Verify with `compare.sh --states` for it in modes L and D, whose pixel report goes in the pull request, and `resize-walk.sh --states` for the sidebar's states.
- [ ] 2.6 Update `docs/native-window.md` ("Where things are", the panel's frame set by hand, the key child window, and the glyph's transform) and `tests/probe/README.md` where it names the plus menu. Verify that every file and decision they name exists.

## 3. The folder's gap, and integration

- [ ] 3.1 Measure Clair's closed and open folder icons against Arc's (D7): 9.5 pt from the closed icon's ink to the name, 6.5 pt from the open one's, the name starting where a tab's title does. Move the icon, or the open drawing in `FolderIconView`, by the 1 pt that's missing, leaving the name in place, and record which in `design.md`. Verify with `compare.sh --states` for the states that show a folder's row, open and closed, both gaps measuring Arc's, and with the suite that tests `FolderCell`'s layout.
- [ ] 3.2 Add two Changie fragments: Changed (the sidebar's plus button opens a menu styled as Arc's, and turns into a × while it's open) and Fixed (a folder's name sits as far from its icon as in Arc). Verify that both are in the pull request.
- [ ] 3.3 Change the runtime suite's helpers in `SpacesTests`, `SharedTabsTests` and `FoldersTests` to click `clair.footerNew` and then the row by its identifier, and add tests to the class that covers the footer: New Tab from the popover with Return opens the command bar; Esc gives the keyboard back to a page's field; a click on a tab's row closes the popover without showing that tab. Verify that they pass in `quality.yml` on the branch, and compare the three groups' durations.
- [ ] 3.4 Run `scripts/check-localization.sh`, `openspec validate --all --strict` and the merge gate. Verify that CI passes on the last commit.

## Workflow follow-up

- Before the pull request is marked ready, tick the tasks, sync the delta spec into `openspec/specs/sidebar/spec.md` and archive the change with its `arc-reference/`, all in that pull request.
