## MODIFIED Requirements

### Requirement: Links inside a Peek
A link followed with a plain click inside a Peek SHALL navigate the Peek. A link Shift+clicked inside a Peek SHALL open as a normal new active tab, directly below the Peek's parent tab, as a link opened in a new foreground tab from that tab (`sidebar`'s "Links opened in a new foreground tab"). Other ways of opening a link in a new tab SHALL open as from any page.

#### Scenario: Plain click
- **WHEN** the user clicks a link inside a Peek
- **THEN** the Peek shows the linked page

#### Scenario: Shift+click inside a Peek
- **WHEN** the user Shift+clicks a link inside a Peek
- **THEN** the link opens in a new active tab directly below the Peek's parent tab, and the Peek stays open on its tab
