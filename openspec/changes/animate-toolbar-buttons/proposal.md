## Why

The buttons at the top of the sidebar and in the page toolbar answer a press only by dimming or shrinking, their history is found only with a right click, and copying the address gives no sign where it was clicked. The URL field cuts a long address with "…", jumps when a page replaces an empty tab, and hides its buttons in a revealed sidebar until the pointer reaches it.

## What Changes

- A pressed back or forward arrow moves the way it points, and a pressed reload arrow turns a quarter clockwise; both spring back.
- A press held on back or forward for 0.75 seconds opens the tab's history. Cmd+click opens the page it would go to in a new tab in front.
- A click on the link icon turns it into a checkmark for about a second, as well as showing "Copied Current URL".
- In the toolbar, the sidebar button, the link icon and the site-controls button shrink whole when pressed, as in the sidebar.
- The URL field fades a long address out at its end, slides its text when a page's address takes the placeholder's place or gives way to it, and shows its buttons for as long as a hidden sidebar is out.
- The toolbar's host has a tooltip with the page's whole URL, which goes along with the pointer.
- An extension without an icon shows the system's extension symbol.

## Capabilities

### Modified Capabilities
- `sidebar`: a pressed icon button, the glyphs that move, the history menu, the URL field, its buttons and its copy button.
- `page-toolbar`: the host's tooltip and the link icon.

## Impact

`ClairUI` only: `NavigationButtons.swift`, a new `CopyURLButton.swift`, `URLFieldView.swift`, `PageHeaderView.swift`, `Tooltip.swift`. No engine input changes: Cmd+click uses the history menu's session.
