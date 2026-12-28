# Design

- **Two places in `SwitcherState`.** The highlighted card and the card the keys last selected are kept apart: the pointer moves only the first, and a key sets both.
- **A resting pointer.** The panel remembers where the pointer was as it appeared, or as a card closed, and hears none of its moves until it leaves that place: AppKit reports an entry for a view that comes under a pointer that didn't move.
- **Closing.** The switcher closes the row through the calls the sidebar uses and reads the window's recent tabs again at once. A page can take a while to go, so the tabs closed in this opening are left out until it ends. A page that asks first takes the keyboard from the window, which already cancels the switcher.
- **The shown tab.** Choosing it changes nothing. It isn't always the first card any more, as when the Space's last tab was closed from the switcher, so the window says which row it shows.
- **The slide** is an additive animation on each card's layers but its highlight's, so a second close during one adds to it. The panel's window cuts it off.
- **Favicons.** `PageIconView` gets one switch for both the corners and the ink, off by default, so other places can take it later.
