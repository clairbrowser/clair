# Tasks

## 1. Probing

- [x] 1.1 Record Arc's folder popover over `pages/colour.html` as it shows and goes, with real pointer moves, and Clair's the same way; keep the frames and measurements in `arc-reference/`. Verify that each number in `design.md` comes from them.

## 2. The popover

- [x] 2.1 Add `FolderPopoverAnimation` (D1) and show and hide the popover with it, not under Reduce Motion. Verify with a unit test in CI that it shows transparent and small, whole once its animation ends, and stays on the screen until its shrinking ends.
- [x] 2.2 Take the keyboard after the growing in, give it back after the shrinking, and pass keys on meanwhile (D2). Verify with the probe that letters typed as it grows in reach the field and Esc then closes it, and with the runtime test `testAClosedFoldersPopover` in `quality.yml`.
- [x] 2.3 Ready a panel during the rest and keep closed ones (D3), with `tools/windows` reporting a transparent window as such. Verify with unit tests in CI that a rest readies the panel, passing over gives it up and an open folder's rest doesn't ready one, and that the readied panel is the one that shows; and with the probe that the popover's first frame comes about 0.45 s after the hover, growing.
- [x] 2.4 Set the rest to 400 ms (D4) and the grace to 100 ms (D5), tint the surface (D6) and pad the list's bottom (D7). Verify with the unit tests of the popover's height and layout in CI, and with `compare.sh --states panel-folder-popover,panel-folder-popover-search,folder-tab-hover --modes light,dark`, whose report goes in the pull request.
- [x] 2.5 Update `docs/native-window.md` and `tests/probe/README.md`. Verify that what they name exists.
- [x] 2.6 Keep the folder's row lit while its popover shows (D8). Verify with a unit test in CI that the row is lit after a layout pass once the model says its popover shows, and not for another folder's.
- [x] 2.7 Keep the popover while the pointer is between the row and the popover (D9). Verify with unit tests in CI that the room between keeps it past the grace and that it goes a grace after the pointer leaves that room, and of the room's frame.

## 3. Integration

- [x] 3.1 Run `openspec validate --all --strict` and the merge gate. Verify that CI passes on the last commit.
