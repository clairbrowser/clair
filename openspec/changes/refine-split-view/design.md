# Design

## Context

`PanesViewController` is an `NSSplitView` of two panes, each a `PageCardView`. The cards stay where they are: when the panes swap, each takes the other's page.

## Decisions

- **The panes' least width is a constraint on the leading pane,** at the width the shown ratio gives, just above the split view's holding priority and set before the panes are laid out. The split view's own resizing keeps the panes' proportions, so it can neither hold a least width nor give the ratio back as the window widens. Moving the divider after the layout, the alternative, would give each page two sizes for each of the window's, and Chromium draws a page at both. The split's stored ratio doesn't change.
- **A swap moves layers.** Each card slides from where its page was in the other pane, and its container's width goes with it, while the page has its final size from the start. A page resized on each frame would lay out a dozen times in 0.2 seconds.
- **The glow is a shadow layer under the card,** and the focused pane is drawn under the other, so that the glow falls on the window and not on the other page. During a swap the focused pane is on top.
- **The ring is the drop's mark over a split.** `PaneViewController` reads the drop zone from the model, as the drop zone's view did. It shows behind a Peek too, where the focused pane's ring doesn't.
- **The band beside the sidebar ends a stand-in,** as leaving the page does: the tab the page showed in the dragged one's place goes as the drag comes into it.

## Risks

- The leading pane's constraint competes with the split view's own while a drag or VoiceOver moves the divider. It takes each position the delegate gives before the split view does.
