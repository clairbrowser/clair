## MODIFIED Requirements

### Requirement: Clair mark as the application icon
The application icon SHALL be the Clair glass C: a round disc in twilight colours, indigo at the top through lavender to peach at the bottom, holding a white letter C, a ring with round ends open to the right, and a small yellow sun in the C's counter. The disc SHALL be flat; the C and the sun SHALL be Liquid Glass. Surfaces that show the application icon MUST NOT show Chromium's logo.

#### Scenario: Dock and Finder show the Clair mark
- **WHEN** Clair is installed and launched
- **THEN** its Dock tile, its Finder icon, its Get Info window and the Cmd+Tab app switcher all show the glass C, and none of them shows Chromium's logo

#### Scenario: Mark colours
- **WHEN** the icon is viewed in its default light or dark appearance
- **THEN** the disc runs from indigo at the top to peach at the bottom, the C is white, the sun is yellow, and they sit on the system's default icon background

### Requirement: Mark proportions
The disc's diameter SHALL be 78% of the icon tile's width, with a tolerance of one percentage point, and the disc SHALL be centred on the tile. The C's outer radius SHALL be 0.7425 of the disc's and its inner radius 0.4675, and the sun's radius 0.255 of the disc's. The C and the sun SHALL share one centre, 0.025 of the disc's radius right of the disc's centre.

#### Scenario: Disc size on the 1024 px canvas
- **WHEN** the default-appearance icon is rendered on a 1024 px canvas, whose tile is 824 px wide
- **THEN** the disc's diameter measures between 635 px and 651 px

#### Scenario: Centred mark
- **WHEN** the same rendering is measured
- **THEN** the disc's centre lies within 2 px of the canvas centre, horizontally and vertically

#### Scenario: C and sun on Icon Composer's canvas
- **WHEN** the icon's layers are measured on Icon Composer's 1024 px canvas, whose disc has radius 400
- **THEN** the C runs from radius 187 to 297 and the sun has radius 102, both centred at (522, 512), within 2 px

### Requirement: System icon appearances
On macOS 26 and later, the icon SHALL follow the user's icon appearance setting. It SHALL use the system's default icon background in each appearance rather than a custom background.

#### Scenario: Light and dark appearances
- **WHEN** the user sets icons to the light appearance, then to the dark appearance
- **THEN** the icon shows the glass C on the system's light background, then on the system's dark background, with the sun a little brighter in the dark appearance

#### Scenario: Tinted appearance
- **WHEN** the user sets icons to a tinted appearance with any tint color
- **THEN** the mark is drawn in that tint, and the disc, the C and the sun are all still distinguishable

#### Scenario: Clear appearance
- **WHEN** the user sets icons to the clear appearance
- **THEN** the mark is drawn as clear glass, and the disc, the C and the sun are still recognisable

### Requirement: Fallback on macOS 15
On macOS 15.6 through 15.x, the application SHALL show a rendition of the same mark in its light appearance, inside a standard macOS rounded-square tile.

#### Scenario: Icon on macOS 15.6
- **WHEN** Clair is installed on macOS 15.6
- **THEN** the Dock and Finder show the glass C on a light rounded-square tile, never a generic application icon or Chromium's logo

### Requirement: Small-size legibility
At 32 px, the C and the sun SHALL stay recognisable on every supported macOS version. At 16 px, the sun SHALL stay distinct from the disc and the C, and the mark MUST NOT turn into a blur.

#### Scenario: Finder list view on macOS 26
- **WHEN** Clair is shown in a Finder list view or in the Finder sidebar at 16 px on macOS 26
- **THEN** the sun is distinct from the disc and the C, in every icon appearance

#### Scenario: Finder list view on macOS 15
- **WHEN** Clair is shown in a Finder list view at 16 px on macOS 15.6
- **THEN** the sun is distinct from the disc and the C, in every icon appearance

### Requirement: Product logo inside the app
Every in-app surface that Chromium brands with its product logo SHALL show the Clair mark instead, without the icon's rounded-square background. Where Chromium shows a color logo, the mark SHALL be in its own colours, drawn flat. Chromium's logo MUST NOT appear on any of these surfaces. Clair's native About window is not one of them: it shows the app icon itself, on its tile, as the Dock does.

#### Scenario: About Clair window
- **WHEN** the user chooses "About Clair" from the application menu
- **THEN** the About window shows the app icon, the glass C on its tile, and Chromium's logo does not appear anywhere in the window

#### Scenario: About settings page
- **WHEN** the user opens `chrome://settings/help`
- **THEN** the product logo shown is the mark in colour without the tile, the disc with a white C and the yellow sun, and Chromium's logo does not appear anywhere on the page

### Requirement: Single-color product logo
Where Chromium draws its product logo in a single color, the application SHALL draw the Clair mark's C and sun in that color, without the disc.

#### Scenario: Single-color logo surfaces
- **WHEN** the user opens the menu of `chrome://settings`
- **THEN** its "About Clair" item shows the one-color C with the sun inside it, not Chromium's logo

#### Scenario: White logo in Dark Mode
- **WHEN** the system is in Dark Mode and the user opens the menu of `chrome://settings`, or `chrome://extensions` in a wide window
- **THEN** the menu's header and the extensions toolbar show the white C and sun, not Chrome's logo

### Requirement: Clair wordmark
Where Chromium shows its wordmark, the application SHALL show the Clair wordmark: the colour mark followed by "Clair" set in Albert Sans. A variant with white text SHALL be used where Chromium uses its white wordmark.

#### Scenario: Version page
- **WHEN** the user opens `chrome://version`
- **THEN** the page header shows the colour mark followed by "Clair", and no "chromium" wordmark appears

## ADDED Requirements

### Requirement: Dawn colours around the C
The disc SHALL show between the sun and the C and outside the C: on the 1024 px canvas, at least 80 px of disc between the sun's edge and the C's inner edge, and at least 90 px between the C's outer edge and the disc's edge.

#### Scenario: Colours at Dock size
- **WHEN** the icon is viewed at 32 px
- **THEN** a ring of the disc's colours shows both inside the C, around the sun, and outside the C

## REMOVED Requirements

### Requirement: C-shaped disc
**Reason**: The C is now its own white glass shape on a whole disc, not an opening cut into the disc.
**Migration**: None; "Clair mark as the application icon" and "Mark proportions" describe the new C.

### Requirement: Lines clear of the sun
**Reason**: The mark has no lines.
**Migration**: None.

### Requirement: Fewer lines on small in-app logos
**Reason**: With no lines, every form of the mark is drawn from one geometry at every size.
**Migration**: None.
