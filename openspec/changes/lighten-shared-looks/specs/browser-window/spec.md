## MODIFIED Requirements

### Requirement: Window layout
The native window SHALL have no title bar. The sidebar SHALL sit at its leading edge with the window controls in it, and the page SHALL sit in a card with rounded corners and a soft shadow, inset from the window's other edges. The sidebar and the window's background SHALL be one continuous translucent material.

#### Scenario: Default layout
- **WHEN** a native window opens with the sidebar shown
- **THEN** the close, minimize and zoom buttons sit at the top of the sidebar, and the page card is inset by about 10 points at the top, trailing and bottom edges, with no inset on the sidebar side

#### Scenario: Window not focused
- **WHEN** another window becomes key
- **THEN** the native window shows as inactive: the sidebar's glyphs and the window controls dim, as other macOS windows do, and the active tab's highlight stays as it was
