## MODIFIED Requirements

### Requirement: Page-top strip below the toolbar
While the toolbar shows, the strip at the top of the page that moves the window (`browser-window`) SHALL start at the page's top edge below the toolbar and end 60 points below the card's top, so it's 28 points tall under a 32-point toolbar. It SHALL NOT reach into the toolbar.

#### Scenario: Below the toolbar
- **WHEN** the toolbar is shown, the window dragging preference is on, and the user drags from empty space 20 points below the toolbar's line
- **THEN** the window moves with the pointer

#### Scenario: Below the strip
- **WHEN** the toolbar is shown and the user drags from empty space 35 points below the toolbar's line
- **THEN** the drag reaches the page and the window stays in place
