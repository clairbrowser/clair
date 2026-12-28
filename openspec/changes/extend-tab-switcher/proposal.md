# Proposal

## Why

Ctrl+Tab's switcher takes only Tab, Esc and a click on a card. Every other key is swallowed and does nothing, the pointer doesn't highlight what it's over, a click beside the panel leaves the panel up, and a window with one recent tab shows nothing at all. Some favicons can't be seen on the panel: a black glyph in Dark Mode is lost on it.

## What Changes

- **The pointer** highlights the card it moves onto, and releasing Ctrl opens it. The keys keep their own place.
- **More keys while Ctrl is held:** Left and Right Arrow, and ` and Shift+`, move the selection; Return and Enter choose it; Ctrl+W and Cmd+W close the highlighted card's tab, with the switcher staying open and the later cards sliding into place.
- **A click outside the panel** closes the switcher and goes through.
- **One recent tab** shows the panel with its only card.
- **A blank preview** no longer has the page's favicon in its middle.
- **Favicons on the cards** have rounded corners, and a glyph of one colour that would be lost on the panel is drawn in one that shows.
- **Sizes:** cards of 182 × 158 pt in a panel of 940 × 190 pt for five, with 16 pt above and below them.

**Out of scope:** which tabs the switcher lists, its delay, its colours, and favicons anywhere else.

## Capabilities

### Modified Capabilities

- `tab-switcher`: the behaviour above.

## Impact

`ClairUI` alone: `TabSwitcher.swift`, `TabSwitcherLogic.swift`, `BrowserWindowController+Switcher.swift` and `PageIconView.swift`. No engine change and no new text.
