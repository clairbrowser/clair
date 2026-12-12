# Spec Delta

## ADDED Requirements

### Requirement: One drawing per size
The application icon SHALL have its own drawing of the cabbit for each size it ships, each simpler than the next larger one: one for 256 px, 512 px and 1024 px, one for 128 px, one for 64 px, one for 32 px and one for 16 px. The system SHALL show each size its own drawing rather than a scaled copy of another.

#### Scenario: Largest sizes
- **WHEN** the icon is shown at 256 px, 512 px or 1024 px
- **THEN** the cabbit has whiskers, toe lines on its paws and two white highlights in each eye

#### Scenario: App switcher
- **WHEN** Clair is in the Cmd+Tab app switcher on a Retina display, at 128 pt
- **THEN** the cabbit has whiskers, toe lines on its paws and two white highlights in each eye

#### Scenario: 128 px
- **WHEN** the icon is shown at 128 px
- **THEN** the whole cabbit shows without whiskers or toe lines, with one highlight in each eye and bolder stripes, eyes and mouth than at 256 px

#### Scenario: 64 px
- **WHEN** the icon is shown at 64 px
- **THEN** the whole cabbit shows as at 128 px, with bolder stripes, eyes, nose and mouth again

#### Scenario: 32 px
- **WHEN** the icon is shown at 32 px
- **THEN** the cabbit's head and ears fill the tile, without the body, the paws, the stripes or the mouth

#### Scenario: 16 px
- **WHEN** the icon is shown at 16 px
- **THEN** the cabbit is its head, its ears and its two eyes alone

### Requirement: Cabbit inside the tile
No part of the cabbit SHALL be drawn outside the icon's tile. At 64 px and larger, where the drawing shows the body, its front paws SHALL rest on the tile's bottom edge, and its body SHALL run off that edge.

#### Scenario: Nothing outside the tile
- **WHEN** any of the icon's images is examined
- **THEN** no part of the cabbit lies outside the tile's rounded square

#### Scenario: Paws on the bottom edge
- **WHEN** the icon is viewed at 128 px or larger
- **THEN** both front paws touch the tile's bottom edge, with no background showing beneath them

### Requirement: Icon whole on its tile on macOS 26 and later
On macOS 26 and later, the application icon SHALL fill its tile at every size. The system MUST NOT show it shrunk onto a grey tile at any size.

#### Scenario: Dock
- **WHEN** Clair is in the Dock on macOS 26 or later
- **THEN** the icon's colourful background reaches the tile's edges, and no grey shows around it

#### Scenario: Finder list view
- **WHEN** Clair is shown in a Finder list view or in the Finder sidebar at 16 pt on macOS 26 or later
- **THEN** the icon's colourful background reaches the tile's edges, and no grey shows around it

## MODIFIED Requirements

### Requirement: Clair mark as the application icon
The application icon SHALL be Clair the cabbit, a cat with a rabbit's ears, on a colourful tile: a cat's head, wider than it is tall, with pointed cheek tufts, three forehead stripes, two dark eyes, a pink nose and a smiling mouth; two long upright rabbit's ears, pink inside, joined to the top of the head; and a cat's body with two front paws. Surfaces that show the application icon MUST NOT show Chromium's logo.

#### Scenario: Dock and Finder show the Clair mark
- **WHEN** Clair is installed and launched
- **THEN** its Dock tile, its Finder icon, its Get Info window and the Cmd+Tab app switcher all show the cabbit on its tile, and none of them shows Chromium's logo

#### Scenario: Mark colours
- **WHEN** the icon is viewed at 256 px or larger
- **THEN** the cabbit is white shading to pale lilac, its ears are pink inside, its eyes are dark and its nose is pink, and the tile behind it blends pink and orange at the top into indigo and sky blue at the bottom

#### Scenario: Ears joined to the head
- **WHEN** the icon is viewed at 256 px or larger
- **THEN** the ears and the head are one piece of white fur, with no shadow of the head falling on the ears

### Requirement: Fallback on macOS 15
On macOS 15.6 through 15.x, the application SHALL show the same per-size drawings of the cabbit, inside a standard macOS rounded-square tile.

#### Scenario: Icon on macOS 15.6
- **WHEN** Clair is installed on macOS 15.6
- **THEN** the Dock and Finder show the cabbit on its colourful rounded-square tile, never a generic application icon or Chromium's logo

### Requirement: Small-size legibility
At 32 px, the cabbit's ears, head and eyes SHALL stay recognisable on every supported macOS version. At 16 px, the two ears SHALL stay distinct from each other and the two eyes from the head, and the icon MUST NOT turn into a blur.

#### Scenario: Finder list view on macOS 26
- **WHEN** Clair is shown in a Finder list view or in the Finder sidebar at 16 px on macOS 26
- **THEN** the two ears and the two eyes are distinct

#### Scenario: Finder list view on macOS 15
- **WHEN** Clair is shown in a Finder list view at 16 px on macOS 15.6
- **THEN** the two ears and the two eyes are distinct

### Requirement: Product logo inside the app
Every in-app surface that Chromium brands with its product logo SHALL show the Clair mark instead. Where Chromium shows a color logo, the mark SHALL be the cabbit on its colourful tile, drawn as the application icon draws it at that size. Chromium's logo MUST NOT appear on any of these surfaces. Clair's native About window is not one of them: it shows the app icon itself, as the Dock does.

#### Scenario: About Clair window
- **WHEN** the user chooses "About Clair" from the application menu
- **THEN** the About window shows the app icon, the cabbit on its tile, and Chromium's logo does not appear anywhere in the window

#### Scenario: About settings page
- **WHEN** the user opens `chrome://settings/help`
- **THEN** the product logo shown is the cabbit on its colourful tile, and Chromium's logo does not appear anywhere on the page

### Requirement: Single-color product logo
Where Chromium draws its product logo in a single color, the application SHALL draw the cabbit's head as a silhouette in that color, without the tile: the two ears and the head with its cheek tufts as one shape, with the two eyes cut out of it.

#### Scenario: Single-color logo surfaces
- **WHEN** the user opens the menu of `chrome://settings`
- **THEN** its "About Clair" item shows the one-color cabbit's head, its two ears and two eyes distinct, not Chromium's logo

#### Scenario: White logo in Dark Mode
- **WHEN** the system is in Dark Mode and the user opens the menu of `chrome://settings`, or `chrome://extensions` in a wide window
- **THEN** the menu's header and the extensions toolbar show the white cabbit's head, not Chrome's logo

### Requirement: Clair wordmark
Where Chromium shows its wordmark, the application SHALL show the Clair wordmark: the colour logo, the cabbit on its tile, followed by "Clair" set in Albert Sans. A variant with white text SHALL be used where Chromium uses its white wordmark.

#### Scenario: Version page
- **WHEN** the user opens `chrome://version`
- **THEN** the page header shows the cabbit on its tile followed by "Clair", and no "chromium" wordmark appears

## REMOVED Requirements

### Requirement: Mark proportions
**Reason**: The disc, the C and the sun whose sizes it fixed are gone. The cabbit's geometry is one drawing per size, which a list of radii can't describe.
**Migration**: "One drawing per size" and "Cabbit inside the tile" say what each size shows and where the cabbit sits. The drawings' geometry lives in their generator (design D1 and D2).

### Requirement: System icon appearances
**Reason**: The icon is a set of bitmaps, not an Icon Composer document, so it has no dark, tinted or clear versions of its own. The owner accepted this on 2026-12-03 in exchange for a drawing per size.
**Migration**: None. In the dark, tinted and clear icon settings, macOS applies its own treatment to the icon.

### Requirement: Dawn colours around the C
**Reason**: It kept the twilight disc visible around the C and the sun, and none of the three is in the new mark.
**Migration**: None. The tile's colours fill the whole tile behind the cabbit.
