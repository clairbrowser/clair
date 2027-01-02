# peek Specification

## Purpose
Peek opens a link in a card over the current tab's page, as Arc does, so the user can read it and then dismiss it or keep it as a tab, without leaving the page they were on.

## Requirements

### Requirement: Shift+click opens a Peek
While the Peek preference is on, Shift+clicking a link in a page in a native browser window SHALL open the link in a Peek attached to that page's tab instead of a new window, whatever the link's target. A tab SHALL have at most one Peek. Opening a link in a new window from the page's context menu SHALL still open a new window.

#### Scenario: Shift+click on a link
- **WHEN** the user Shift+clicks a link to another site in the active tab
- **THEN** the link opens in a Peek over that tab's page, and no window or sidebar row is added

#### Scenario: Link with a target
- **WHEN** the user Shift+clicks a link with `target="_blank"`
- **THEN** it opens in a Peek

#### Scenario: Context menu
- **WHEN** the user chooses Open Link in New Window from a link's context menu
- **THEN** the link opens in a new window

### Requirement: Peek layout
The Peek SHALL be a card with rounded corners centred over the page card, about 80% of the page card's width and its full height less about 2 points at the top and bottom. Behind it, the parent page SHALL shrink by about 9 points on each side and be washed out toward the window's background colour, in Light and Dark Mode. In a split, the Peek SHALL be centred over the whole page area, measured as one card, and only its parent's pane SHALL shrink and wash out behind it, as in Arc.

#### Scenario: Peek open
- **WHEN** a Peek is open in a window whose page card is 1723 by 1030 points
- **THEN** the Peek is about 1386 by 1026 points, centred on the card, over a smaller, washed-out parent page

#### Scenario: Resizing the window
- **WHEN** the user resizes the window with a Peek open
- **THEN** the Peek and the parent page keep their proportions to the card

#### Scenario: A Peek in a split
- **WHEN** the window shows a split and a Peek opens from the trailing pane
- **THEN** the Peek is centred on the page area, about 80% of its width, the trailing pane shrinks and washes out behind it, and the leading pane keeps its size and colour

### Requirement: Peek buttons
A column of round buttons SHALL sit outside the Peek's top-trailing corner, beside the card: Close (×), then Expand, then Open in Split View (`split-view`), which SHALL NOT show while the Peek's parent is in a split. Each SHALL have a VoiceOver label naming its action, and a tooltip: "Close" with ⌘W, "Expand" with ⌘O, and "Open in Split View".

#### Scenario: Buttons shown
- **WHEN** a Peek is open on a tab that isn't in a split
- **THEN** Close, Expand and Open in Split View show in a column beside its top-trailing corner, outside the card

#### Scenario: A Peek in a split
- **WHEN** a Peek is open on a tab in a split
- **THEN** only Close and Expand show

### Requirement: How Peek buttons look
The buttons beside a Peek SHALL be white in Light Mode, and dark grey in Dark Mode, without the accent colour, which only their symbols take. Under the pointer a button SHALL rise by a point and its shadow deepen, and while pressed it SHALL shrink a little, both on a short spring, or at once with Reduce Motion on. Its fill SHALL stay the same.

#### Scenario: Under the pointer
- **WHEN** the pointer moves onto Expand
- **THEN** the button rises by a point with a deeper shadow, and keeps its fill

#### Scenario: Pressed
- **WHEN** the user presses Expand
- **THEN** the button shrinks to 95% until the press ends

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

### Requirement: A Peek belongs to its tab
A Peek SHALL stay with its parent tab until it's closed or expanded. Selecting another tab, from the sidebar or with a shortcut, SHALL hide the Peek with its parent and leave it open, and selecting the parent tab again SHALL show the parent with its Peek as they were.

#### Scenario: Switching tabs and back
- **WHEN** a Peek is open on one tab, and the user selects another tab in the sidebar and then the first tab again
- **THEN** the other tab shows normally, and then the first tab shows with its Peek, at the same page and scroll position

#### Scenario: The parent comes back another way
- **WHEN** a Peek is open on one tab, another tab is selected, and the first tab becomes active another way, as when the tab next to it closes or an extension selects it
- **THEN** the first tab shows with its Peek, and Esc closes the Peek

### Requirement: The window acts on the Peek
While a Peek shows, the URL field, back, forward, reload and stop, Copy URL, find in page, DevTools, site controls and page info SHALL act on the Peek's page, as they act on the active tab's page otherwise. Back and forward SHALL move through the Peek's own history.

#### Scenario: URL field
- **WHEN** a Peek of `example.com` is open over a page from another site
- **THEN** the URL field shows `example.com`

#### Scenario: Back in a Peek
- **WHEN** the user follows a link inside a Peek and then chooses back
- **THEN** the Peek goes back to its first page, and the parent page doesn't change

### Requirement: Links inside a Peek
A link followed with a plain click inside a Peek SHALL navigate the Peek. A link Shift+clicked inside a Peek SHALL open as a normal new active tab, directly below the Peek's parent tab, as a link opened in a new foreground tab from that tab (`sidebar`'s "Links opened in a new foreground tab"). Option+click SHALL act as `split-view`'s "Option+click in a Peek" says. Other ways of opening a link in a new tab SHALL open as from any page.

#### Scenario: Plain click
- **WHEN** the user clicks a link inside a Peek
- **THEN** the Peek shows the linked page

#### Scenario: Shift+click inside a Peek
- **WHEN** the user Shift+clicks a link inside a Peek
- **THEN** the link opens in a new active tab directly below the Peek's parent tab, and the Peek stays open on its tab

### Requirement: Closing a Peek
Clicking the Close button, pressing Cmd+W, clicking the parent page outside the card, or pressing Esc when the page doesn't use it SHALL close the Peek and show its parent tab's page as it was. Cmd+W SHALL close only the Peek, not the parent tab. Taking a pinned tab or favorite back to its pinned URL (`pinned-tabs`, `favorites`) SHALL close its Peek too, whether or not the Peek shows, as Arc does for a favorite.

#### Scenario: Close button
- **WHEN** the user clicks the Peek's Close button
- **THEN** the Peek closes and the parent tab shows its page as before

#### Scenario: Cmd+W
- **WHEN** a Peek is open and the user presses Cmd+W
- **THEN** the Peek closes and its parent tab stays open

#### Scenario: Clicking outside
- **WHEN** the user clicks the washed-out parent page beside the Peek
- **THEN** the Peek closes, and the click doesn't reach the parent page

#### Scenario: Esc
- **WHEN** focus is in a Peek's page that doesn't use Esc and the user presses Esc
- **THEN** the Peek closes

#### Scenario: Going back to the pinned URL
- **WHEN** a Peek is open over a pinned tab that is away from its pinned URL, and the user clicks Back to Pinned URL on its row
- **THEN** the pinned tab loads its pinned URL, and its Peek closes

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

### Requirement: The Confirm button
To show Confirm, the Peek's Close button SHALL itself widen into a red pill reading "Confirm" after its ×, the word sliding out from behind the ×, and narrow back the same way, on a short spring, or at once with Reduce Motion on. It SHALL widen away from the Peek, or over it where the window has no room beside it. It SHALL keep Close's tooltip.

#### Scenario: Confirm comes
- **WHEN** the page keeps an Esc in a window with room beside the Peek's buttons
- **THEN** the Close button widens and reddens with its × in place, and "Confirm" slides out after it

#### Scenario: The pointer on Confirm
- **WHEN** the pointer rests on the pill
- **THEN** its tooltip reads "Close" with ⌘W

### Requirement: Expanding a Peek
Clicking Expand, or pressing Cmd+O while the Peek shows, SHALL turn the Peek into a normal, active tab directly below its parent in the tab list, keeping its page, scroll position and history. The parent tab SHALL then have no Peek. Cmd+O SHALL open a file, as in Chromium, only while no Peek shows.

#### Scenario: Expand
- **WHEN** a Peek is open on the second of three tabs and the user clicks Expand
- **THEN** the Peek's page becomes the third of four tabs, is active and shows full size, and back returns through its Peek history

#### Scenario: Cmd+O
- **WHEN** a Peek shows and the user presses Cmd+O
- **THEN** the Peek expands into a tab, as with the Expand button

### Requirement: Expanding swells the card
As a Peek expands, its page SHALL take the page card's full size at once, and the card SHALL then swell slightly and settle in about a quarter of a second. With Reduce Motion on, it SHALL NOT swell.

#### Scenario: Expand
- **WHEN** the user clicks Expand
- **THEN** the page fills the card at once, and the card swells by about 1.4% and settles

### Requirement: Closing the parent closes its Peek
Closing a tab that has a Peek SHALL close its Peek with it. A leave-page confirmation from either page SHALL work as it does for a tab, and cancelling it SHALL keep both open.

#### Scenario: Closing the parent row
- **WHEN** a tab with a Peek is closed from its row's close button
- **THEN** the tab and its Peek close, and no Peek is left in the window

### Requirement: Peeks end with the session
Peeks SHALL NOT outlive the session. Session restore, after a quit or a crash, and reopening the last window after it closed (`spaces`, "Closing a window keeps its tabs") SHALL restore a Peek's parent tab without its Peek. A close or quit that a page's leave-page confirmation cancels SHALL leave the Peeks open. An expanded Peek is a normal tab and SHALL be restored as one.

#### Scenario: Quit with a Peek open
- **WHEN** a tab has a Peek open, and the user quits and relaunches Clair with session restore on
- **THEN** the tab is restored without its Peek, and no tab for the Peek's page is restored

#### Scenario: Reopening a closed window
- **WHEN** the last window, with a Today tab that has a Peek open, is closed, and the user reopens it from the Dock, with Cmd+N or with Cmd+Shift+T
- **THEN** the tab comes back without its Peek, and no tab for the Peek's page comes back

#### Scenario: Staying on a page that asks
- **WHEN** a window has a tab with a Peek and a page that asks before it's left, and the user closes the window and chooses to stay
- **THEN** the window stays open with the Peek

### Requirement: Tab shortcuts treat a tab and its Peek as one
Ctrl+Tab and Ctrl+Shift+Tab (`tab-switcher`), Opt+Cmd+Down and Up, and Cmd+1 to Cmd+9 SHALL count a tab and its Peek as one stop. Selecting a tab that has a Peek SHALL show the Peek.

#### Scenario: Ctrl+Tab across a Peek
- **WHEN** the window showed "Docs", then "Mail" with its Peek open, and the user presses Ctrl+Tab
- **THEN** the switcher has one card for "Mail" and its Peek, and releasing Ctrl shows "Docs" while the Peek of "Mail" stays open

#### Scenario: Back to a Peek
- **WHEN** the user then presses Ctrl+Tab again
- **THEN** the window shows "Mail" with its Peek

#### Scenario: Next Tab across a Peek
- **WHEN** the first of three tabs has a Peek open and shows it, and the user presses Opt+Cmd+Down
- **THEN** the second tab becomes active, and the first tab's Peek stays open

#### Scenario: Cmd+number
- **WHEN** the second tab has a Peek and the user presses Cmd+2
- **THEN** the second tab shows with its Peek

### Requirement: Links to other sites from pinned tabs and favorites
While the preference for links to other sites is on (`settings-window`), a link the user clicks in a pinned tab's or favorite's page that leads to another site than the page's SHALL open in a Peek of that tab instead of navigating it, as Shift+click does. A link to the same site SHALL navigate the tab. A site here is a scheme and host, as in Arc: another subdomain, `www.` included, is another site, and another port on the same host is the same site.

#### Scenario: Another site
- **WHEN** the favorite "Mail" shows `https://mail.example.com/` and the user clicks a link to `https://news.example.org/`
- **THEN** the link opens in a Peek over "Mail", which keeps its page

#### Scenario: Another subdomain
- **WHEN** the user clicks a link to `https://docs.example.com/` there instead
- **THEN** it opens in a Peek over "Mail" too

#### Scenario: The same site
- **WHEN** the user clicks a link to `https://mail.example.com/inbox/2` there instead
- **THEN** "Mail" navigates to it, and its row or tile shows it navigated away from its pinned URL

#### Scenario: A Today tab
- **WHEN** the user clicks a link to another site in a Today tab
- **THEN** the tab navigates, and no Peek opens

#### Scenario: Preference off
- **WHEN** the preference is off and the user clicks a link to another site in a pinned tab
- **THEN** the pinned tab navigates to it

#### Scenario: Links that open a new tab
- **WHEN** the user Cmd-clicks a link to another site in a pinned tab
- **THEN** it opens as a new tab, as from any page, and no Peek opens

#### Scenario: Pages that navigate themselves
- **WHEN** a pinned tab's page changes its location by script without the user clicking a link
- **THEN** the tab navigates, and no Peek opens

### Requirement: Links that ask for a new tab from pinned tabs and favorites
While the preference for links to other sites is on (`settings-window`), a link the user clicks in a pinned tab's or favorite's page that asks for a new tab, with `target="_blank"` or through `window.open()`, SHALL open in a Peek of that tab, whatever its site. With the preference off, or while the tab has a Peek already, it SHALL open in a new tab. A pop-up window that `window.open()` asks for by its features, and a tab the user asks for with Cmd+Shift held, SHALL open as from any page.

#### Scenario: A link with a target
- **WHEN** the favorite "Mail" shows `https://mail.example.com/` and the user clicks a link to `https://mail.example.com/inbox/2` with `target="_blank"`
- **THEN** it opens in a Peek over "Mail", and no tab is added

#### Scenario: Preference off
- **WHEN** the preference is off and the user clicks that link
- **THEN** it opens in a new tab

#### Scenario: Cmd+Shift-click
- **WHEN** the user Cmd+Shift-clicks a button whose script calls `window.open()`
- **THEN** the page opens in a new, active tab, not a Peek

#### Scenario: A sign-in window
- **WHEN** the user clicks a button whose script calls `window.open()` with a width and a height
- **THEN** the page opens in a pop-up window, not a Peek

### Requirement: The link status names the Peek
While the Peek preference is on, Shift is held and the pointer rests on a link in a page, the link status (`browser-window`) SHALL read "Open <URL> in Peek", where Shift+click opens it in a Peek. Pressing or releasing Shift while the status shows SHALL update it at once. Inside a Peek, where Shift+click opens a new tab, it SHALL show the URL alone.

#### Scenario: Holding Shift over a link
- **WHEN** the pointer rests on a link to `https://example.com/` and the user holds Shift
- **THEN** the link status reads "Open https://example.com/ in Peek"

#### Scenario: Peek preference off
- **WHEN** the Peek preference is off and the user holds Shift over the link
- **THEN** the link status reads `https://example.com/`
