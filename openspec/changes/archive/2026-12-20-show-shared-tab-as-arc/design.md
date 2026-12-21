# Design

## Context

See `proposal.md` for why, and `arc-reference/README.md` for Arc's measurements. What shapes the approach:

- `TabSharingUIViews` adds an infobar to every tab as sharing starts, and its `OnInfoBarRemoved` calls `StopSharing` when the shared tab's goes. `ClairSpaceTabs::OnInfoBarAdded` dismissed each infobar that isn't a confirm infobar, this one included, so the share was cancelled before its first frame, and the page's `getDisplayMedia()` never answered.
- Sharing a window or the screen shows Chromium's own floating bar, which doesn't depend on the browser window, so it worked.
- `MediaStreamCaptureIndicator::IsBeingMirrored` says a tab is being captured, by another page or an extension. The engine reported it as screen capture, the same bit as the tab that captures.
- Chromium's `TabAlertController` follows it, so a background tab's change reaches `ClairSpaceTabs` as the camera's does.

## Decisions

### D1. Chromium's infobar stays, unseen

`OnInfoBarAdded` returns early for `TAB_SHARING_INFOBAR_DELEGATE`. The infobar stays in its tab's manager, which is all Chromium needs, and `ClairChromiumTab` lists only confirm infobars, so ClairUI never hears of it.

*Alternative:* show it. Chromium can build it as a confirm infobar behind a feature, which with a small patch for its message showed it in Clair's bar with Stop sharing and Share this tab instead. It worked in the test copy, but the owner chose Arc's design.

*Alternative:* patch `TabSharingUIViews` to add no infobars. Rejected: a patch for no gain.

### D2. A bit of its own, and the same dot

`ClairTabIndicatorsShared` is set from `IsBeingMirrored`, which no longer sets the screen capture bit, so the shared tab has no screen-sharing indicator. `TabIndicators.isRecording` includes it, so every place that shows the dot does for a shared tab. The dot's `isShared` picks its label: a tab that's shared and uses the camera says that it's shared, the one of the two that macOS's menu bar doesn't show.

`PlaysOrRecords`, which keeps a closed folder's row listed, includes it too, so the dot stays in view.

### D3. `SharedTabBorderView`: a shape layer over the card

A view as big as the card, over its masked container, whose `CAShapeLayer` strokes the card's own rounded rectangle: the line is centred on the edge, so half falls outside it, as Arc's. A repeating, autoreversing linear `CABasicAnimation` of `lineWidth`, 2 to 5 pt, 1 s each way, runs while the view shows in a window. It takes no clicks and isn't an accessibility element, since the dot says the same.

It's made the first time its card shows a shared tab. In `PageCardView` it lies in the view that shrinks behind a Peek, so it shrinks with the card. `PeekView` has its own, with the Peek's corners.

With Reduce Motion on, it stays 2 pt wide. In page full screen the card has no corners, shadow or focus ring, and no border either.

*Alternative:* `borderWidth` on the container, as the focus ring. Rejected: it's drawn inside the edge and clipped there.

### D4. The model keeps the shared tabs' IDs

`BrowserWindowModel.sharedTabIDs` is stored and set only when it changes, as `shownSplit` is, so a pane's layout doesn't follow every change of every tab. `PaneViewController.viewWillLayout()` compares it with the pane's tab and its Peek.

## Risks / Trade-offs

- [Clair's window has no way to stop a share.] → The owner's choice, as in Arc. The sharing page stops it, and closing either tab does.
- [A tab in the background that's shared shows only its dot.] → As in Arc.
- [An extension that captures a tab shows the dot and the border.] → It's what happens to the tab, and Chromium's own bar would say so too.
