# Spec Delta

## MODIFIED Requirements

### Requirement: Navigated away from the pinned URL
While a pinned tab's page is at another URL than its pinned URL, its row SHALL show the current page's icon, or its custom icon (`tab-icons`), a grey "/" and the current page's title, or its custom name. Hovering the icon SHALL turn it into a button with the pinned page's icon, or the custom one, and show "Back to Pinned URL" under the title. Clicking it SHALL load the pinned URL as a new navigation. As in Arc, another query or fragment, or a redirect from the pinned URL, is still at it.

#### Scenario: Following a link
- **WHEN** the pinned tab "Docs" at `https://docs.example.com/` follows a link to `https://docs.example.com/guide` titled "Guide"
- **THEN** its row reads "/ Guide" after the icon of "Guide"

#### Scenario: Another site's page
- **WHEN** the pinned tab "Docs" shows a page of another site, and the pointer comes over its icon and leaves it
- **THEN** the icon turns from that page's into that of "Docs", and back

#### Scenario: Back to Pinned URL
- **WHEN** the user then clicks the row's icon
- **THEN** the tab loads `https://docs.example.com/`, its Peek closes if it has one (`peek`, "Closing a Peek"), the row shows its plain title again, and Back returns to "Guide"

#### Scenario: Another query
- **WHEN** the pinned tab at `https://docs.example.com/search?q=a` follows a link to `https://docs.example.com/search?q=b`
- **THEN** its row shows its plain title, with no "/"

#### Scenario: At the pinned URL
- **WHEN** the pinned tab is at its pinned URL and the user hovers its icon
- **THEN** the icon isn't a button and no "Back to Pinned URL" shows

#### Scenario: With a custom icon
- **WHEN** the pinned tab "Docs", whose icon is 📚, shows a page of another site, and the pointer comes over its icon
- **THEN** the row shows 📚 before and after, and "Back to Pinned URL" shows under the title

### Requirement: Pinned tab menu
A pinned tab's context menu SHALL offer, with a divider between each group: Copy Link; Change Icon…, Remove Icon (`tab-icons`), Rename…, Mute or Unmute, and Edit Pinned Page ›; Split with Tab › (`split-view`), Duplicate and Move to › (`spaces`); Remove Pin. It SHALL offer no Unpin Tab, which Cmd+D and the Tabs menu keep, and no Close Tab. Copy Link SHALL copy the page's current URL, or the pinned URL while the page is closed. Duplicate SHALL open the same URL as a new Today tab at the top.

#### Scenario: Copy Link on a closed pinned tab
- **WHEN** the pinned tab "Mail" has no open page and the user chooses Copy Link
- **THEN** its pinned URL is copied

#### Scenario: Duplicate
- **WHEN** the user chooses Duplicate on the pinned tab "Docs"
- **THEN** a new Today tab at the top of the list shows the same URL, and "Docs" stays pinned

#### Scenario: Split with Tab
- **WHEN** the user right-clicks the pinned tab "Mail" and chooses Split with Tab › "News"
- **THEN** the window shows a split of a copy of "Mail" and "News", "News" focused, as a split row where "News" was in Today, and "Mail" stays pinned with its page, not selected

#### Scenario: The menu's items
- **WHEN** the user right-clicks the pinned tab "Mail", whose page is open
- **THEN** the menu offers Copy Link, a divider, Change Icon…, Rename…, Mute, Edit Pinned Page, a divider, Split with Tab, Duplicate, Move to, a divider and Remove Pin

#### Scenario: The menu's last items
- **WHEN** the user right-clicks a pinned tab, whether or not its page is open
- **THEN** the menu ends with Remove Pin, after a divider

#### Scenario: A closed pinned tab
- **WHEN** the user right-clicks a pinned tab whose page isn't open
- **THEN** the menu offers the same items, and Mute is disabled

#### Scenario: Duplicating a named pinned tab with an icon
- **WHEN** the user chooses Duplicate on a pinned tab named "Docs" with the icon 📚
- **THEN** the new Today tab's row shows 📚 and "Docs"

#### Scenario: A pinned tab with a custom icon
- **WHEN** the user right-clicks a pinned tab whose icon is 📚
- **THEN** the menu offers Remove Icon between Change Icon… and Rename…
