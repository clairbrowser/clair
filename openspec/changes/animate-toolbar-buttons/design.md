## Context

`HistoryButtonView`, `ReloadButtonView` and `IconButton` are shared by the sidebar's top row, the toolbar, a split's pane headers and the Peek's toolbar, so what they do is the same in all of them.

## Goals / Non-Goals

**Goals:** the same press, hold and copy feedback wherever the controls show; nothing moves with Reduce Motion on.

**Non-Goals:** the crossfade between reload and stop, and the size of an extension's symbol, which stay.

## Decisions

- **A moving glyph is a view with its own spring** (`PressedGlyphView`), moved by its layer's `sublayerTransform` through frames worked out from `SpringValue`. A press let go halfway turns round at the speed it has, and a turn stays on the arrow's circle, which a blend between two matrices wouldn't.
- **The reload arrow turns about its circle**, not the symbol's middle: the arrowhead reaches above the circle, so the symbol would swing.
- **Back and forward follow the press themselves.** `NSButton` tracks a press until its release, and the menu that opens under a held press takes that release: the button would go on waiting for it. A menu also closes at the release of a press that has lasted, so it's handed a release as it opens, and the real one leaves it open.
- **Cmd+click uses a history session**, whose first entry is the page back or forward goes to. It clones the tab as the menu's own Cmd does, only in front.
- **The checkmark is only animations**, over layers that stay as they are at rest: a button that fades out or leaves its window meanwhile comes back with its link.
- **The text fades with a mask on its own room**, so its end is clear whatever is behind the field, and the slide moves the text inside the mask.
- **The magnifier's drawing is apart from its room in the row**, since it fades out after the room has gone.
- **A long URL wraps in its tooltip**, up to ten lines: a capsule as wide as the text would leave the screen.

## Risks / Trade-offs

- With Reduce Motion on, the checkmark still takes the link's place, at once and for the same time: it's the sign that the click worked, not decoration.
