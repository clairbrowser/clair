## MODIFIED Requirements

### Requirement: Closing when its button goes away
The Site Control Center SHALL close when the site-controls button it's attached to stops showing: the toolbar or the sidebar's URL field being hidden, the page going full screen, the button's pane losing the focus, or the button's Peek closing, expanding or being hidden with its tab. It SHALL NOT move to another site-controls button. Once it has closed, any site-controls button that shows SHALL open it again with one click.

#### Scenario: Hiding the toolbar
- **WHEN** the Site Control Center is open from the toolbar's site-controls button and the user chooses View › Hide Toolbar
- **THEN** it closes, and one click on the sidebar's site-controls button opens it there

#### Scenario: The other pane takes the focus
- **WHEN** the Site Control Center is open from the focused pane's header and the other pane becomes the focused one
- **THEN** it closes and doesn't open beside the other pane's button

#### Scenario: The Peek closes
- **WHEN** the Site Control Center is open from the Peek's toolbar and the Peek closes
- **THEN** it closes and doesn't open beside the tab's toolbar's button
