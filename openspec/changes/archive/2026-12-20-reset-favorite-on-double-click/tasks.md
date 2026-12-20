# Tasks

## 1. The double-click

- [x] 1.1 Add `FavoriteTileView.Content.goBack` and call it on a release with a `clickCount` of 2, inside the tile and with no drag (design D1); give a favorite's tile a `goBack` that checks `PinsLogic.isNavigatedAway` on the pin as it is then and calls `actions.returnToPinnedURL(_:)`, and a favorited split's none (design D2)
- [x] 1.2 Verify with a `FavoritesViewTests` test that a double-click on the tile of a favorite navigated away sends `returnToPinnedURL` once, that one on a favorite at its pinned URL sends none, and that one on a favorited split navigated away sends none

## 2. Checks

- [x] 2.1 Run `FavoritesViewTests`; verify it passes
- [x] 2.2 Add the Changie fragment; verify `changie` lists it
- [x] 2.3 Run `openspec validate --all --strict`; verify it passes

## Workflow follow-up

- Sync the delta spec into `openspec/specs/favorites/spec.md` and archive the change in the same pull request.
