## ADDED Requirements

### Requirement: Full URL in the toolbar
While the full URL preference (`settings-window`, "Full URL toggle") and the toolbar preference are both on, the toolbar, a split's pane headers and the Peek's toolbar SHALL show a web page's full URL in place of its host, from its scheme to its fragment, without a user name or password. The host SHALL keep its colour and the rest SHALL be dimmed. The sidebar's URL field SHALL keep showing the host.

#### Scenario: Full URL
- **WHEN** the preference is on and the toolbar is shown on `https://www.example.com/docs?page=2`
- **THEN** the toolbar shows `https://www.example.com/docs?page=2`, centred on the card, with `https://www.` and `/docs?page=2` dimmed

#### Scenario: User name and password
- **WHEN** the preference is on and the page's URL is `https://user:secret@example.com/`
- **THEN** the toolbar shows `https://example.com/`

#### Scenario: Toolbar off
- **WHEN** the full URL preference is on, the toolbar is off, and the window shows a split
- **THEN** each pane's header shows its page's host

#### Scenario: New tab page
- **WHEN** the preference is on and the active tab shows the new tab page
- **THEN** the toolbar shows "Search or Enter URL…"

### Requirement: A long URL in the toolbar
A full URL too long for the room between the toolbar's controls SHALL be cut at its end with an ellipsis. The toolbar SHALL leave a control out only when the URL's part up to the end of the host would come too close to it, in the order of "Toolbar in a narrow window".

#### Scenario: Long URL
- **WHEN** the preference is on, two extensions are pinned, and a page whose URL is longer than the toolbar shows in a wide window
- **THEN** the toolbar shows every control, and the URL with its end cut, centred on the card

#### Scenario: Narrow window
- **WHEN** that window is narrowed until the controls would touch the URL's host, and then widened again
- **THEN** the toolbar leaves controls out as it does for a host, with the host whole, and takes each back once there is room for it beside the host
