## ADDED Requirements

### Requirement: Chromium bubbles over a Peek
While a Peek shows its own toolbar (`page-toolbar`), Chromium's bubbles SHALL attach below their control in that toolbar, not in the tab's toolbar behind the Peek.

#### Scenario: Permission prompt from a Peek
- **WHEN** a Peek shows its toolbar and its page asks for the user's location
- **THEN** Chromium's permission prompt opens below the site-controls button in the Peek's toolbar, and choosing Allow grants the permission to the Peek's page
