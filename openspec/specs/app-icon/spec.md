# app-icon Specification

## Purpose
Defines how Clair's icon and product logo appear across macOS: the mark itself, its system appearances, its fallback on older macOS, its legibility at small sizes, and the logo shown inside the app.

## Requirements

### Requirement: Clair mark as the application icon
The application icon SHALL be the Clair twilight sun: a round disc in twilight colours, indigo at the top through lavender to peach at the bottom, whose bottom third is cut into three horizontal bands that get thinner toward the bottom, and a yellow sun in the middle of the disc, half the disc's diameter, cut by the same bands as it sets. The disc and the sun SHALL be flat, without Liquid Glass. Surfaces that show the application icon MUST NOT show Chromium's logo.

#### Scenario: Dock and Finder show the Clair mark
- **WHEN** Clair is installed and launched
- **THEN** its Dock tile, its Finder icon, its Get Info window and the Cmd+Tab app switcher all show the twilight sun, and none of them shows Chromium's logo

#### Scenario: Mark colours
- **WHEN** the icon is viewed in its default light or dark appearance
- **THEN** the disc runs from indigo at the top to peach at the bottom, the sun is yellow, and both sit on the system's default icon background

### Requirement: Mark proportions
The disc's diameter SHALL be 78% of the icon tile's width, with a tolerance of one percentage point, and the sun's diameter SHALL be half the disc's. The disc and the sun SHALL share one centre, at the centre of the tile.

#### Scenario: Disc size on the 1024 px canvas
- **WHEN** the default-appearance icon is rendered on a 1024 px canvas, whose tile is 824 px wide
- **THEN** the disc's diameter measures between 635 px and 651 px

#### Scenario: Centred mark
- **WHEN** the same rendering is measured
- **THEN** the disc's centre lies within 2 px of the canvas centre, horizontally and vertically

### Requirement: System icon appearances
On macOS 26 and later, the icon SHALL follow the user's icon appearance setting. It SHALL use the system's default icon background in each appearance rather than a custom background.

#### Scenario: Light and dark appearances
- **WHEN** the user sets icons to the light appearance, then to the dark appearance
- **THEN** the icon shows the twilight sun on the system's light background, then on the system's dark background, with the sun a little brighter in the dark appearance

#### Scenario: Tinted appearance
- **WHEN** the user sets icons to a tinted appearance with any tint color
- **THEN** the mark is drawn in that tint, and the disc, the sun and the bands are all still distinguishable

#### Scenario: Clear appearance
- **WHEN** the user sets icons to the clear appearance
- **THEN** the mark is drawn as clear glass, and the disc, the sun and the bands are still recognisable

### Requirement: Fallback on macOS 15
On macOS 15.6 through 15.x, the application SHALL show a rendition of the same mark in its light appearance, inside a standard macOS rounded-square tile.

#### Scenario: Icon on macOS 15.6
- **WHEN** Clair is installed on macOS 15.6
- **THEN** the Dock and Finder show the twilight sun on a light rounded-square tile, never a generic application icon or Chromium's logo

### Requirement: Small-size legibility
At 32 px, the sun and the bands SHALL stay recognisable on every supported macOS version. At 16 px, the sun SHALL stay distinct from the disc; the bands are allowed to blur together at that size, but they MUST NOT turn the mark into a blur.

#### Scenario: Finder list view on macOS 26
- **WHEN** Clair is shown in a Finder list view or in the Finder sidebar at 16 px on macOS 26
- **THEN** the sun is distinct from the disc, in every icon appearance

#### Scenario: Finder list view on macOS 15
- **WHEN** Clair is shown in a Finder list view at 16 px on macOS 15.6
- **THEN** the sun is distinct from the disc, in every icon appearance

### Requirement: Product logo inside the app
Every in-app surface that Chromium brands with its product logo SHALL show the Clair mark instead, without the icon's rounded-square background. Where Chromium shows a color logo, the mark SHALL be in its own colours. Chromium's logo MUST NOT appear on any of these surfaces. Clair's native About window is not one of them: it shows the app icon itself, on its tile, as the Dock does.

#### Scenario: About Clair window
- **WHEN** the user chooses "About Clair" from the application menu
- **THEN** the About window shows the app icon, the twilight sun on its tile, and Chromium's logo does not appear anywhere in the window

#### Scenario: About settings page
- **WHEN** the user opens `chrome://settings/help`
- **THEN** the product logo shown is the twilight sun in colour without the tile, and Chromium's logo does not appear anywhere on the page

### Requirement: Single-color product logo
Where Chromium draws its product logo in a single color, the application SHALL draw a single-color silhouette of the Clair mark in that color: the disc and its bands, with the sun set apart from the sky by a thin gap around it.

#### Scenario: Single-color logo surfaces
- **WHEN** the user opens the menu of `chrome://settings`
- **THEN** its "About Clair" item shows the one-color silhouette of the twilight sun, with the sun visible inside the disc, not Chromium's logo

#### Scenario: White logo in Dark Mode
- **WHEN** the system is in Dark Mode and the user opens the menu of `chrome://settings`, or `chrome://extensions` in a wide window
- **THEN** the menu's header and the extensions toolbar show the white silhouette, not Chrome's logo

### Requirement: Clair wordmark
Where Chromium shows its wordmark, the application SHALL show the Clair wordmark: the colour mark followed by "Clair" set in Albert Sans. A variant with white text SHALL be used where Chromium uses its white wordmark.

#### Scenario: Version page
- **WHEN** the user opens `chrome://version`
- **THEN** the page header shows the twilight sun followed by "Clair", and no "chromium" wordmark appears
