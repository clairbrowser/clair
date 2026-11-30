## MODIFIED Requirements

### Requirement: Clair mark as the application icon
The application icon SHALL be the Clair twilight sun: a round disc in twilight colours, indigo at the top through lavender to peach at the bottom, cut by two horizontal lines of equal thickness below the sun, and a whole yellow sun in the middle of the disc, half the disc's diameter. The disc and the sun SHALL be flat, without Liquid Glass. Surfaces that show the application icon MUST NOT show Chromium's logo.

#### Scenario: Dock and Finder show the Clair mark
- **WHEN** Clair is installed and launched
- **THEN** its Dock tile, its Finder icon, its Get Info window and the Cmd+Tab app switcher all show the twilight sun, and none of them shows Chromium's logo

#### Scenario: Mark colours
- **WHEN** the icon is viewed in its default light or dark appearance
- **THEN** the disc runs from indigo at the top to peach at the bottom, the sun is yellow, and both sit on the system's default icon background

### Requirement: Small-size legibility
At 32 px, the C and the sun SHALL stay recognisable on every supported macOS version; the two lines are allowed to merge into one light strip below the sun. At 16 px, the sun SHALL stay distinct from the disc, and the mark MUST NOT turn into a blur.

#### Scenario: Finder list view on macOS 26
- **WHEN** Clair is shown in a Finder list view or in the Finder sidebar at 16 px on macOS 26
- **THEN** the sun is distinct from the disc, in every icon appearance

#### Scenario: Finder list view on macOS 15
- **WHEN** Clair is shown in a Finder list view at 16 px on macOS 15.6
- **THEN** the sun is distinct from the disc, in every icon appearance

## ADDED Requirements

### Requirement: C-shaped disc
The disc's sky SHALL be cut away on the right, from the sun to the disc's edge, between the same distance above and below the disc's centre, so that the disc reads as the letter C, mirrored about the sun's centre, with the sun in its counter and the sky below the opening as its lower arm. The opening SHALL NOT cut the sun or the lines. Every form of the mark, in colour and in one colour, SHALL show it.

#### Scenario: The disc reads as a C
- **WHEN** the icon, the colour logo or the one-colour silhouette is viewed at 32 px or larger
- **THEN** the disc's right side is open across the sun's middle, the arms above and below the opening meet it at mirrored heights, and the disc reads as a C around the sun

#### Scenario: Sun in the counter
- **WHEN** the icon is viewed in any appearance
- **THEN** the sun fills the C's counter, whole, and no sky shows between the sun and the opening

### Requirement: Lines clear of the sun
The first line SHALL lie below the sun, with sky between them at least as tall as the line, so that no line touches the sun or looks as if it cut it off.

#### Scenario: Sky under the sun
- **WHEN** the icon is rendered at 1024 px
- **THEN** a strip of sky at least as tall as a line runs between the bottom of the sun and the first line, and the sun is a whole circle

### Requirement: Fewer lines on small in-app logos
Forms of the mark drawn inside the app SHALL have two lines when shown at 48 px or larger, one wider line at 20 to 32 px, and no line at 16 px or smaller, counting a high-resolution image at its standard-resolution size. The application icon SHALL keep two lines at every size.

#### Scenario: Small logos
- **WHEN** the 16 px, 24 px and 32 px product logos and vector icons are rendered
- **THEN** the 16 px forms show the C and the sun with no line, and the 24 px and 32 px forms show one line below the sun

#### Scenario: Large logos
- **WHEN** the 48 px and larger product logos are rendered, or the About settings page shows the scalable logo
- **THEN** they show the two lines, as the application icon does
