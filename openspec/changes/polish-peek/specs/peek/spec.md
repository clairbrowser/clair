## MODIFIED Requirements

### Requirement: Peek buttons
A column of round buttons SHALL sit outside the Peek's top-trailing corner, beside the card: Close (×), then Expand, then Open in Split View (`split-view`), which SHALL NOT show while the Peek's parent is in a split. Each SHALL have a VoiceOver label naming its action, and a tooltip: "Close" with ⌘W, "Expand" with ⌘O, and "Open in Split View".

#### Scenario: Buttons shown
- **WHEN** a Peek is open on a tab that isn't in a split
- **THEN** Close, Expand and Open in Split View show in a column beside its top-trailing corner, outside the card

#### Scenario: A Peek in a split
- **WHEN** a Peek is open on a tab in a split
- **THEN** only Close and Expand show

### Requirement: Peek animation
Opening a Peek SHALL grow the card from the point the user clicked to its full size in about 190 ms, fast at first and then settling, while the parent page shrinks and washes out and the buttons move with the card's corner. Closing it SHALL reverse this toward the same point, the card shrinking with its page and toolbar as they were. With Reduce Motion on, the Peek SHALL fade in and out instead.

#### Scenario: Opening
- **WHEN** the user Shift+clicks a link near the top-leading corner of the page
- **THEN** the Peek grows from that point to full size in about 190 ms, most of the way in the first 50 ms

#### Scenario: Closing
- **WHEN** the user closes the Peek
- **THEN** it shrinks back toward the point it grew from, with its page and toolbar on it, and the parent page returns to full size and colour

#### Scenario: A page that closes itself
- **WHEN** the Peek's page closes itself, or can't be copied within a moment as the Peek closes
- **THEN** a blank card shrinks in its place

### Requirement: Links inside a Peek
A link followed with a plain click inside a Peek SHALL navigate the Peek. A link Shift+clicked inside a Peek SHALL open as a normal new active tab, directly below the Peek's parent tab, as a link opened in a new foreground tab from that tab (`sidebar`'s "Links opened in a new foreground tab"). Option+click SHALL act as `split-view`'s "Option+click in a Peek" says. Other ways of opening a link in a new tab SHALL open as from any page.

#### Scenario: Plain click
- **WHEN** the user clicks a link inside a Peek
- **THEN** the Peek shows the linked page

#### Scenario: Shift+click inside a Peek
- **WHEN** the user Shift+clicks a link inside a Peek
- **THEN** the link opens in a new active tab directly below the Peek's parent tab, and the Peek stays open on its tab

### Requirement: Esc the page keeps
The Peek's page SHALL have an Esc first, and the Peek SHALL stay open when the page uses it, by preventing its default action or because a text field takes it. Half a second after an Esc the page hasn't handed back, the Close button SHALL show Confirm for about one second. Pressing Esc again before Confirm shows or while it does, or clicking it, SHALL close the Peek without the page receiving that Esc. Holding Esc down SHALL count as one press.

#### Scenario: Page closes its own dialog
- **WHEN** a page in a Peek closes its own dialog on Esc and prevents the key's default action
- **THEN** the dialog closes, the Peek stays open, and half a second after the press the Close button shows "Confirm" for about one second before returning to ×

#### Scenario: Esc twice, quickly
- **WHEN** a page in a Peek keeps an Esc and the user presses Esc again within half a second
- **THEN** the Peek closes, the page doesn't receive the second Esc, and "Confirm" never shows

#### Scenario: Esc again
- **WHEN** the Close button shows "Confirm" and the user presses Esc
- **THEN** the Peek closes

#### Scenario: Confirm times out
- **WHEN** the Close button shows "Confirm" and the user waits two seconds and then presses Esc
- **THEN** the page receives the Esc as before, and the Peek closes only if the page doesn't use it

## ADDED Requirements

### Requirement: How Peek buttons look
The buttons beside a Peek SHALL be white in Light Mode, and black with a little of the accent colour in Dark Mode. Under the pointer a button SHALL rise by a point and its shadow deepen, and while pressed it SHALL shrink a little, both on a short spring, or at once with Reduce Motion on. Its fill SHALL stay the same.

#### Scenario: Under the pointer
- **WHEN** the pointer moves onto Expand
- **THEN** the button rises by a point with a deeper shadow, and keeps its fill

#### Scenario: Pressed
- **WHEN** the user presses Expand
- **THEN** the button shrinks to 95% until the press ends

### Requirement: The Confirm button
To show Confirm, the Peek's Close button SHALL itself widen into a red pill reading "Confirm" after its ×, the word sliding out from behind the ×, and narrow back the same way, on a short spring, or at once with Reduce Motion on. It SHALL widen away from the Peek, or over it where the window has no room beside it. It SHALL keep Close's tooltip.

#### Scenario: Confirm comes
- **WHEN** the page keeps an Esc in a window with room beside the Peek's buttons
- **THEN** the Close button widens and reddens with its × in place, and "Confirm" slides out after it

#### Scenario: The pointer on Confirm
- **WHEN** the pointer rests on the pill
- **THEN** its tooltip reads "Close" with ⌘W

### Requirement: Expanding swells the card
As a Peek expands, its page SHALL take the page card's full size at once, and the card SHALL then swell slightly and settle in about a quarter of a second. With Reduce Motion on, it SHALL NOT swell.

#### Scenario: Expand
- **WHEN** the user clicks Expand
- **THEN** the page fills the card at once, and the card swells by about 1.4% and settles

### Requirement: Links that ask for a new tab from pinned tabs and favorites
While the preference for links to other sites is on (`settings-window`), a link the user clicks in a pinned tab's or favorite's page that asks for a new tab, with `target="_blank"` or through `window.open()`, SHALL open in a Peek of that tab, whatever its site. With the preference off, it SHALL open in a new tab. A pop-up window that `window.open()` asks for by its features SHALL open as from any page.

#### Scenario: A link with a target
- **WHEN** the favorite "Mail" shows `https://mail.example.com/` and the user clicks a link to `https://mail.example.com/inbox/2` with `target="_blank"`
- **THEN** it opens in a Peek over "Mail", and no tab is added

#### Scenario: Preference off
- **WHEN** the preference is off and the user clicks that link
- **THEN** it opens in a new tab

#### Scenario: A sign-in window
- **WHEN** the user clicks a button whose script calls `window.open()` with a width and a height
- **THEN** the page opens in a pop-up window, not a Peek
