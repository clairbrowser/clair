## ADDED Requirements

### Requirement: Double-clicking a favorite goes back to its pinned URL
Double-clicking a favorite's tile while its page is open at another URL than its pinned URL SHALL load its pinned URL, as Back to Pinned URL does (`pinned-tabs`), as in Arc. The first click SHALL select the favorite, as a click does. A double-click SHALL NOT reload a favorite at its pinned URL, and SHALL only select a favorited split (`split-view`).

#### Scenario: A favorite navigated away
- **WHEN** the favorite "Mail", pinned at `https://mail.example.com/`, shows `https://mail.example.com/settings` and the user double-clicks its tile
- **THEN** "Mail" loads `https://mail.example.com/`, its tile is selected, and Back returns to `https://mail.example.com/settings`

#### Scenario: A favorite at its pinned URL
- **WHEN** "Mail" shows `https://mail.example.com/` and the user double-clicks its tile
- **THEN** "Mail" is selected and its page isn't reloaded

#### Scenario: A favorite that isn't open
- **WHEN** "Mail"'s page isn't open and the user double-clicks its tile
- **THEN** "Mail" opens at `https://mail.example.com/`, loaded once

#### Scenario: A favorited split navigated away
- **WHEN** a favorited split's "Mail" pane shows another page of its site and the user double-clicks the split's tile
- **THEN** the split is selected and neither pane navigates
