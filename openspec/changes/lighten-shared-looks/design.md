## Context

`SidebarFill`, `IconButton` and `TooltipCenter` hold the looks the sidebar, the toolbar, the find bar and the popovers share. A row's `PillView` draws the active row.

## Goals / Non-Goals

**Goals:** one constant for each look, followed by every view that uses it.

**Non-Goals:** the back and forward arrows' and reload's own movements; the looks of tiles, pills and badges, which keep dimming to three quarters while pressed.

## Decisions

- **The hover fill is a layer of its own** under the glyph, no longer the button's background, so it can shrink about its middle while the glyph stays.
- **The glyph's colour is animated as a number**, from its resting colour's opacity to 92 %, through the view's animator. A cross-fade would show a glyph twice while it moves, and would need the layer of AppKit's private image view.
- **A glyph's tint can change while it turns** (`RotatingGlyphView`), as a click on the chevron both releases the press and starts the turn: a new tint redraws the picture the turn is moving, without ending the turn.
- **The active row's shadow is a layer of its own, masked to what's outside the row**, since the row's fill is translucent.
- **Rows no longer hear whether the window is key**: nothing they draw depends on it.

## Risks / Trade-offs

- A press redraws a glyph for about nine frames. Each is a small symbol or a stroke.
