# Spec Delta

## ADDED Requirements

### Requirement: Music notes on a favorite's tile
While a favorite's page plays media on a music site (`media-player`, `Music sites`), its tile SHALL show the music notes (`media-player`, `Music notes on a music site's card`) rising from above its icon, whether or not the favorite is selected, as in Arc. The icon SHALL keep its place. The notes SHALL stop when the media pauses, and SHALL NOT show with Reduce Motion on.

#### Scenario: A favorite that plays, not selected
- **WHEN** a favorite on `music.youtube.com` plays while another tab is selected
- **THEN** notes rise above the icon on its tile, and its icon doesn't move

#### Scenario: Selected
- **WHEN** the user selects that favorite while it plays
- **THEN** its tile still shows the notes

#### Scenario: Paused
- **WHEN** the favorite's media pauses
- **THEN** its tile shows no notes

#### Scenario: A favorite on another site
- **WHEN** a favorite on a site that isn't a music site plays audio
- **THEN** its tile shows no notes

#### Scenario: A favorite that left its site
- **WHEN** a favorite pinned to a music site has navigated to a site that isn't one and plays there
- **THEN** its tile shows no notes
