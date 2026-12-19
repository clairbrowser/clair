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
