## MODIFIED Requirements

### Requirement: Clair mark as the application icon
The application icon SHALL be the Clair twilight sun: a round disc in twilight colours, indigo at the top through lavender to peach at the bottom, whose bottom third is cut into two horizontal bands, the lower one thinner, and a yellow sun in the middle of the disc, half the disc's diameter, cut by the same bands as it sets. The disc and the sun SHALL be flat, without Liquid Glass. Surfaces that show the application icon MUST NOT show Chromium's logo.

#### Scenario: Dock and Finder show the Clair mark
- **WHEN** Clair is installed and launched
- **THEN** its Dock tile, its Finder icon, its Get Info window and the Cmd+Tab app switcher all show the twilight sun, and none of them shows Chromium's logo

#### Scenario: Mark colours
- **WHEN** the icon is viewed in its default light or dark appearance
- **THEN** the disc runs from indigo at the top to peach at the bottom, the sun is yellow, and both sit on the system's default icon background

## ADDED Requirements

### Requirement: C-shaped disc
The disc's sky SHALL be cut away on the right, from the sun to the disc's edge, from a quarter of the disc's radius above its centre down to a thin sliver of sky above the horizon, so that the disc reads as the letter C with the sun in its counter and the sliver as its lower arm. The sliver SHALL be as thick as the gap below the horizon. The opening SHALL NOT cut the sun or the bands. Every form of the mark, in colour and in one colour, SHALL show it.

#### Scenario: The disc reads as a C
- **WHEN** the icon, the colour logo or the one-colour silhouette is viewed at 64 px or larger
- **THEN** the disc's right side is open from above the sun's centre down to a sliver of sky above the horizon, so the disc reads as a C around the sun, and the two bands below are whole

#### Scenario: The C at 32 px
- **WHEN** the icon is viewed at 32 px
- **THEN** the disc's right side is still visibly open, so the disc reads as a C, even where the sliver merges with the first band

#### Scenario: Sun in the counter
- **WHEN** the icon is viewed in any appearance
- **THEN** the sun fills the C's counter, and no sky shows between the sun and the opening
