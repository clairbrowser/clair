# Spec Delta

## ADDED Requirements

### Requirement: Recording dot on a pinned tab away from its pinned URL
A pinned tab away from its pinned URL SHALL show the recording dot as any row does, before its favicon and its "/", as in Arc, and its Back to Pinned URL button SHALL leave the dot uncovered.

#### Scenario: Away and in a call
- **WHEN** a pinned tab that has left its pinned URL uses the camera
- **THEN** its row shows, from the leading edge, the dot, the favicon, the "/" and the title

#### Scenario: Clicking the dot
- **WHEN** the user clicks that row's dot
- **THEN** the tab is selected, and stays away from its pinned URL

### Requirement: A hovered row's title
While a tab's or a pinned tab's row shows its close button, its title SHALL run up to the button's frame, 7 points before its glyph, as in Arc, and no shorter. The − of "Close and Keep Pinned" SHALL be 13 points across, as Arc's.

#### Scenario: A long title under the pointer
- **WHEN** the pointer comes over a Today tab whose title is longer than its row
- **THEN** the title is cut short with an ellipsis that ends within a letter's width of the ×, 7 points before it at the nearest
