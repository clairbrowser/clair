# Tasks

## 1. The engine

- [ ] 1.1 Keep a hidden page's preview at 3:4 in `clair_tab_preview`, and correct its comments. Verify with 3.2 that a hidden narrow pane's thumbnail shows its page's full width.
- [ ] 1.2 Scale a page wider than the shape asked for to cover its height in `RequestPreview`. Verify with 3.2 that a split's thumbnails are as sharp as a single tab's preview.
- [ ] 1.3 Push the branch and start `engine.yml` for it. Verify that the run succeeds and the engine for the branch's key is published.

## 2. The cards

- [ ] 2.1 Lay a split's two thumbnails out as equal halves in the frame, with their corners and the frame's colour, and ask for each preview at its thumbnail's size. Verify with `aSplitsCardShowsItsTwoPagesAndFavicons`, updated, and `itsLayoutIsSound`, and remove `thePagesShareTheCard` with `pageFrames`.
- [ ] 2.2 Fill each page's bounds from its top, centred across. Verify with a unit test of a page wider and one narrower than its thumbnail.
- [ ] 2.3 Put each favicon of a split under its thumbnail's leading edge. Verify with `aSplitsCardShowsItsTwoPagesAndFavicons`, and that `theLabelStartsAtThePreviewsEdgeAndALongTitleIsCutShort` still passes.
- [ ] 2.4 Give every preview its new corners and shadow. Verify with the captures of 3.2.
- [ ] 2.5 Add Arc's split card and preview style to `docs/reference/arc-tab-switcher.md`, and the equal halves and the favicons' place to "Where Clair differs from Arc on purpose" in `docs/product.md`. Verify that nothing else in either contradicts them.

## 3. Integration

- [ ] 3.1 Add a Changie fragment. Verify that it's in `.changes/unreleased/`.
- [ ] 3.2 Run the tab switcher's unit suites, then `compare.sh` with the switcher's states in Light and Dark Mode, a split's card among them, on the new engine. Verify that the suites pass and the captures match the spec.

## Workflow follow-up

- Sync the delta spec into `openspec/specs/tab-switcher/spec.md` and delete this change's folder in the same pull request.
