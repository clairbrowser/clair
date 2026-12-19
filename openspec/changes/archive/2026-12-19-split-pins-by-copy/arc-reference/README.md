# Arc's split row under the pointer: reference screenshots

The owner's own captures of Arc's sidebar, given on 2026-12-19, at 2 px per point, Light Mode. They show the buttons a split's row has while the pointer is over it, which "Closing a page from its row" and "The pinned split row" in the `split-view` spec follow (design D7). `add-split-view`'s `arc-reference/` has the earlier captures of the split row, with `today-split-hover.jpg` for the fourth state.

Keep these screenshots. They move with the change when it's archived.

| File | Shows |
|---|---|
| screenshots/pinned-split-selected-hover.png | A pinned split that is shown, under the pointer: the row is white, each chip is a grey pill with no × of its own, and − (Close and Keep Pinned) sits at the row's trailing end, the trailing chip narrowed to make room. |
| screenshots/today-split-selected-hover.png | A Today split that is shown, under the pointer: the row is white, each chip is a grey pill with its own × at its trailing end, the titles cut to "…", and the row's end has no button. |
| screenshots/pinned-split-unselected-hover.png | A pinned split that isn't shown, under the pointer: the row has the hover tint, the chips have no pill and a thin divider between them, and one × sits at the row's trailing end. |

A Today split that isn't shown looks, under the pointer, as the pinned one that isn't shown does, by the owner's account: one × at the row's trailing end, which closes both its tabs.

Arc's menu on a split's row is one menu for the whole split, wherever the row is right-clicked: Rename… names the split, and Close closes both its tabs. `add-split-view`'s `arc-reference/README.md` lists its items.
