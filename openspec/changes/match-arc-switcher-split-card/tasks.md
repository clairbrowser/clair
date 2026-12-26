# Tasks

## 1. The engine

- [x] 1.1 Keep a hidden pane's preview at its thumbnail's shape, from its share of the split, in `clair_tab_preview` and `KeepPreviews`, and correct the comments. Verify with 3.2 that a hidden narrow pane's thumbnail shows its page's full width.
- [x] 1.2 Cut a page wider than the shape asked for at its sides, and scale it to the size asked for, in `CutFromTop` and `RequestPreview`. Verify with 3.2 that a split's thumbnails are as sharp as a single tab's preview.
- [ ] 1.3 Pass a history entry's icon as nil until its favicon is valid. Verify by opening the back menu over a page without a favicon on the built engine.
- [x] 1.4 Push the branch and start `engine.yml` for it. Verify that the run succeeds and the engine for the branch's key is published.

## 2. The cards

- [x] 2.1 Add the leading pane's share to `SwitcherCard`, and lay a split's two thumbnails out by it in the frame, with their corners and the frame's colour. Ask for each preview at its thumbnail's size. Verify with a unit test of the widths for equal and unequal shares, `aSplitsCardShowsItsTwoPagesAndFavicons`, updated, and `itsLayoutIsSound`, and remove `thePagesShareTheCard` with `pageFrames`.
- [x] 2.2 Fill each page's bounds from its top, centred across. Verify with a unit test of a page wider and one narrower than its thumbnail.
- [x] 2.3 Centre each favicon of a split under its thumbnail. Verify with `aSplitsCardShowsItsTwoPagesAndFavicons`, and that `theLabelStartsAtThePreviewsEdgeAndALongTitleIsCutShort` still passes.
- [x] 2.4 Give every preview its new corners and shadow. Verify with the captures of 3.2.
- [x] 2.5 Add Arc's split card and preview style to `docs/reference/arc-tab-switcher.md`. Verify that nothing else in the note contradicts them.

## 3. Integration

- [x] 3.1 Add a Changie fragment. Verify that it's in `.changes/unreleased/`.
- [ ] 3.2 Run the tab switcher's unit suites, then `compare.sh` with the switcher's states in Light and Dark Mode, a split's card among them, on the new engine. Verify that the suites pass and the captures match the spec.

## Workflow follow-up

- Sync the delta spec into `openspec/specs/tab-switcher/spec.md` and delete this change's folder in the same pull request.
