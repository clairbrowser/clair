## ADDED Requirements

### Requirement: Middle-clicking a pinned tab
A middle-click on a pinned tab's row SHALL do what the row's button does: on the selected pinned tab, close its page and keep the row, and on any other, its page open or not, remove the pin and close its page.

#### Scenario: The selected one
- **WHEN** the window shows the pinned tab "Mail" and the user middle-clicks its row
- **THEN** its page closes, and "Mail" stays pinned

#### Scenario: Another one
- **WHEN** the window shows "News" and the user middle-clicks the row of the pinned tab "Docs"
- **THEN** "Docs" leaves the pinned section, and Restore Last Closed Tab brings it back

## MODIFIED Requirements

### Requirement: Navigated away from the pinned URL
While a pinned tab's page is at another URL than its pinned URL, its row SHALL show the current page's icon, a grey "/" and the current page's title, or its custom name. Hovering the icon SHALL turn it into a button with the pinned page's icon and show "Back to Pinned URL" under the title. Clicking it SHALL load the pinned URL as a new navigation. As in Arc, another query or fragment, or a redirect from the pinned URL, is still at it.

#### Scenario: Following a link
- **WHEN** the pinned tab "Docs" at `https://docs.example.com/` follows a link to `https://docs.example.com/guide` titled "Guide"
- **THEN** its row reads "/ Guide" after the icon of "Guide"

#### Scenario: Another site's page
- **WHEN** the pinned tab "Docs" shows a page of another site, and the pointer comes over its icon and leaves it
- **THEN** the icon turns from that page's into that of "Docs", and back

#### Scenario: Back to Pinned URL
- **WHEN** the user then clicks the row's icon
- **THEN** the tab loads `https://docs.example.com/`, the row shows its plain title again, and Back returns to "Guide"

#### Scenario: Another query
- **WHEN** the pinned tab at `https://docs.example.com/search?q=a` follows a link to `https://docs.example.com/search?q=b`
- **THEN** its row shows its plain title, with no "/"

#### Scenario: At the pinned URL
- **WHEN** the pinned tab is at its pinned URL and the user hovers its icon
- **THEN** the icon isn't a button and no "Back to Pinned URL" shows
