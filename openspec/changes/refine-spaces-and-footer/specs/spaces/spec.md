## RENAMED Requirements

- FROM: `### Requirement: The New Space form and the icon picker with the sidebar hidden`
- TO: `### Requirement: Editing a Space with the sidebar hidden`

## ADDED Requirements

### Requirement: The Space header's height
The Space header and the highlight it shows under the pointer SHALL be as tall as a tab row's pill.

#### Scenario: Under the pointer
- **WHEN** the Space has a pinned tab and the pointer moves from that tab's row onto the header
- **THEN** the header's highlight is as tall as the row's

### Requirement: The New Space form's motion
The New Space form SHALL slide in from the right as the Space's header and list leave to the left, as a switch between Spaces slides. Cancel or Esc SHALL slide it out to the right as it fades, over 0.12 seconds, while the Space comes back from the left. A Space made in it, or another Space chosen meanwhile, SHALL show as a switch between Spaces does, and the form SHALL go at once. With Reduce Motion on, the form SHALL come and go at once.

#### Scenario: Opening the form
- **WHEN** the user chooses New Space…
- **THEN** the Space's header and tabs slide out to the left while the form slides in from the right, all but there in about 0.2 seconds

#### Scenario: Cancelling
- **WHEN** the form shows and the user presses Esc
- **THEN** the form slides out to the right and fades while the Space's header and tabs slide in from the left

#### Scenario: Cancelling as the form comes in
- **WHEN** the user presses Esc before the form has finished sliding in
- **THEN** the form and the Space go back from where they are, without a jump

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user opens the form and cancels it
- **THEN** each shows at once, without a slide or a fade

### Requirement: The New Space form in a narrow sidebar
In a sidebar 227 points wide or narrower, the form's Profile row SHALL lose its glyph, and its label SHALL start 16 points into the row. At 190 points and under, the row SHALL be 60 points tall with the profile popup below its label, as wide as the row but for 8 points on each side.

#### Scenario: A wide sidebar
- **WHEN** the sidebar is 228 points wide and the New Space form shows
- **THEN** the Profile row shows its glyph, its label and the popup in one line

#### Scenario: A narrower sidebar
- **WHEN** the sidebar is 227 points wide
- **THEN** the row shows its label and the popup in one line, without the glyph

#### Scenario: The narrowest sidebar
- **WHEN** the sidebar is 164 points wide
- **THEN** the popup is below the label and as wide as the row but for its margins, and the row is 60 points tall

### Requirement: The New Space form's icon button under the pointer
While the New Space form has no icon, the dashed square of its icon button SHALL fill, black in Light Mode and white in Dark Mode at 18 %, while the pointer is on the button.

#### Scenario: Hovering
- **WHEN** the pointer moves onto the form's icon button before an icon is chosen
- **THEN** the dashed square fills, and it empties when the pointer leaves

#### Scenario: With an icon
- **WHEN** the form's icon is 📚 and the pointer moves onto the button
- **THEN** the button shows 📚 with no fill

## MODIFIED Requirements

### Requirement: Switching animation
Switching Spaces SHALL slide the sidebar's content between the URL field and the footer sideways, with the new Space coming from the side it is on in the Space order, on a spring that doesn't bounce and is within 1 % of its end in about 0.2 seconds. The top row, URL field, footer and card SHALL not slide. With Reduce Motion on, the content SHALL change without sliding.

#### Scenario: Space to the right
- **WHEN** a window shows the first Space and the user switches to the second
- **THEN** the first Space's header and tabs slide out to the left while the second's slide in from the right, all but there in about 0.2 seconds

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user switches Spaces
- **THEN** the sidebar shows the new Space without a slide

### Requirement: Editing a Space with the sidebar hidden
The New Space form, the name field that Rename Space… opens and the emoji picker that Change Space Icon… opens SHALL reveal a hidden sidebar over the page rather than dock it, and it SHALL stay out wherever the pointer goes while they're up. It SHALL then go in if the pointer is outside it.

#### Scenario: The form
- **WHEN** the sidebar is hidden and the user chooses Spaces › New Space…, moves the pointer over the page, then presses Esc
- **THEN** the sidebar slides in over the page with the form in it and the keyboard in its name field, stays while the form is up, and slides out again once it's cancelled

#### Scenario: The name field
- **WHEN** the sidebar is hidden, the user chooses Rename Space… in the Spaces menu, moves the pointer over the page, types "Research" and presses Return
- **THEN** the sidebar slides in over the page with the name's text selected and the keyboard in its field, stays while the name is edited, and slides out again with the Space named "Research"

#### Scenario: The icon picker
- **WHEN** the hidden sidebar is revealed, the user chooses Change Space Icon… in the Space header's menu and moves the pointer over the page
- **THEN** the sidebar stays revealed until the picker closes

#### Scenario: New windows
- **WHEN** the user has made a Space with the sidebar hidden and opens a new window
- **THEN** the new window's sidebar is hidden too

### Requirement: Renaming a Space
Rename Space… SHALL turn the header's name into a field with its text selected. Return, "Done" and the keyboard leaving the field, as with a click elsewhere or Tab, SHALL each keep a non-empty name and close the field. Esc SHALL discard the edit. The name SHALL go to the Space the edit began on, whichever Space the window shows as it ends.

#### Scenario: Renaming
- **WHEN** the user chooses Rename Space…, types "Research" and presses Return
- **THEN** the header and the Spaces menu show "Research"

#### Scenario: A click elsewhere
- **WHEN** the user chooses Rename Space…, types "Research" and clicks the page
- **THEN** the field closes and the header shows "Research"

#### Scenario: Another Space during the edit
- **WHEN** a window shows "Home", the user chooses Rename Space…, types "House" and presses Opt+Cmd+Right
- **THEN** the window shows the next Space, whose name is unchanged, and "Home" is now "House"

#### Scenario: Empty name
- **WHEN** the user clears the name and presses Return
- **THEN** the Space keeps its earlier name
