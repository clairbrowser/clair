## ADDED Requirements

### Requirement: Loading indicator over the toolbar
In macOS full screen with the sidebar hidden, where the card fills the screen and the loading indicator lies over the toolbar, the indicator SHALL be black on a light toolbar and white on a dark one (`page-toolbar`, "Light and dark toolbars"). Elsewhere it SHALL be black in Light Mode and white in Dark Mode, as the inset it lies in.

#### Scenario: A dark page in full screen
- **WHEN** the window is in macOS full screen in Light Mode with the sidebar hidden, and a page with a black toolbar reloads
- **THEN** the loading indicator is white
