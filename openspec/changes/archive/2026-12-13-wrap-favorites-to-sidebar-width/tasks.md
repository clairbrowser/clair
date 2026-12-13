# Tasks

## 1. The rule

- [x] 1.1 Give `FavoritesLayout` the least tile width: at most four across, fewer if a tile would be under 47 points, then as few rows as that allows and as few columns as those rows allow (design D1). Verify with `PinsTests`: the existing default-width table still passes, and new cases from Arc's measurements (design, "Arc, measured") pass: four favorites at 228, 220 and 164 points, three at 173, 172 and 164, five at 500, 228, 180, 172 and 164, nine at 164, and one at every width filling the row.

## 2. The grid follows the width

- [x] 2.1 Build `FavoritesView`'s rows in `layout()` from the count for its width, again only when the count, the tiles or the drag's slot change, with `updateConstraints()` still reading the model (design D2, D3). Verify with new `FavoritesViewTests`: four favorites show one row at 228 points and two rows of two at 220, and back, after a layout pass with nothing else telling the view; a width change that keeps the count builds no rows; a drag over four favorites at 164 points opens its slot on the row it would take; and `ClairUI`'s unit tests pass.
- [x] 2.2 Check the layout: `expectSoundLayout(of:sizes:)` for the favorites at the sidebar's least and widest widths with 1, 3, 4, 5 and 9 favorites, and `SidebarRootTests.theSidebarLaysOutSoundly`. Then run `tests/probe/resize-walk.sh` and `tests/probe/compare.sh --modes light,narrow --states favorites-1,favorites-4,favorites-5,favorites-9,favorites-split,drop-favorites-5,drop-favorites-9`, with `favorites-4` added to `compare.sh` for four favorites, which wrap in its narrow 180-point sidebar where five and nine don't change, and keep its pixel report for the pull request. Verify that both pass and the narrow `favorites-4` capture shows the favorites wrapped.
- [x] 2.3 Update `docs/native-window.md`, where it says the favorites' grid columns follow the number of tiles, to say they follow the width as the pinned extensions' do. Verify that `grep -n "follow the number of tiles" docs/native-window.md` finds nothing.
- [x] 2.4 Add a Changie fragment for the favorites wrapping to the sidebar's width. Verify that `.changes/unreleased/` holds it.

## Workflow follow-up

- Sync the delta into `openspec/specs/favorites/spec.md` and archive the change in the same pull request, then run `openspec validate --all --strict`.
