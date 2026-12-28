## MODIFIED Requirements

### Requirement: Option+click opens a split
In a native window, Option+clicking a link SHALL open it in a new tab beside the page it was clicked in, as the trailing pane of a split, focused, instead of downloading it. Opening a link from a pinned tab or favorite whose page isn't in a split this way SHALL make a split, not a Peek, with a copy of its page as the leading pane ("A split with a pinned tab or favorite").

#### Scenario: A page that isn't split
- **WHEN** the window shows "News" alone and the user Option+clicks a link to `https://example.com/`
- **THEN** a split shows "News" leading and a new tab at `https://example.com/` trailing and focused, and nothing is downloaded

#### Scenario: A favorite
- **WHEN** the window shows the favorite "Mail" and the user Option+clicks a link to another site
- **THEN** the link opens in a Today split with a copy of "Mail", no Peek opens, and "Mail" keeps its page

### Requirement: The link status names the split
While Option is held and the pointer rests on a link in a page, the link status (`browser-window`) SHALL read "Open <URL> in Split View", where Option+click opens it in a split. Pressing or releasing Option while the status shows SHALL update it at once.

#### Scenario: Holding Option over a link
- **WHEN** the pointer rests on a link to `https://example.com/` and the user holds Option
- **THEN** the link status reads "Open https://example.com/ in Split View"

#### Scenario: Releasing Option
- **WHEN** the user then releases Option
- **THEN** the link status reads `https://example.com/`

## ADDED Requirements

### Requirement: Option+click in a Peek
Option+clicking a link inside a Peek SHALL close the Peek and open the link as if it had been Option+clicked in the page of the Peek's parent tab: beside that page in a new split, or in the other pane of the split it's in.

#### Scenario: A Peek over a page that isn't split
- **WHEN** a Peek is open over "News" and the user Option+clicks a link to `https://example.com/` in the Peek
- **THEN** the Peek closes, and a split shows "News" leading and a new tab at `https://example.com/` trailing and focused

#### Scenario: A Peek over a split
- **WHEN** a Peek is open over the leading pane of a split and the user Option+clicks a link in the Peek
- **THEN** the Peek closes, and the link loads in the trailing pane, focused
