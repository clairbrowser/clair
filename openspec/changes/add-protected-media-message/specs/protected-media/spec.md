# Spec Delta

## ADDED Requirements

### Requirement: Message when another page tries to play protected media
On a page that matches no known service, Clair SHALL show the message when a frame of the page asks for the Widevine key system within 5 seconds of the user clicking or pressing a key in the page, and the tab plays no media during the 5 seconds after it asked. Clair SHALL show it at most once for a page, until the tab loads a page of another site.

#### Scenario: Pressing play on a protected video
- **WHEN** the user presses play on an unlisted page, the page asks for Widevine, and nothing has started playing 5 seconds later
- **THEN** the message shows

#### Scenario: A page that asks as it loads
- **WHEN** an unlisted page asks for Widevine while loading, before the user has clicked or pressed a key in it
- **THEN** no message shows

#### Scenario: A page that asks and plays anyway
- **WHEN** the user presses play, the page asks for Widevine, and unprotected media starts playing 2 seconds later
- **THEN** no message shows

#### Scenario: Asking again
- **WHEN** the message showed on a page and was closed, and the user presses play again
- **THEN** no message shows
