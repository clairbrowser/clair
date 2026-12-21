# Spec Delta

## MODIFIED Requirements

### Requirement: Site controls and indicators
The URL field SHALL have a site-controls button, with the `slider.horizontal.2.square` symbol, on every tab including the new tab page, shown as `URL field buttons` defines, that opens the Site Control Center. While the active tab uses screen capture, the URL field SHALL show an indicator for it, which opens the matching controls. The camera, the microphone, location and a blocked permission SHALL show no indicator there; page info lists them.

#### Scenario: Page using the camera
- **WHEN** the active page is capturing the camera and the microphone and using the user's location
- **THEN** the URL field shows no indicator for any of them, and the tab's row shows the recording dot

#### Scenario: Page sharing the screen
- **WHEN** the active page is capturing the screen
- **THEN** a screen-sharing indicator shows in the URL field, and clicking it shows the screen-sharing controls for the site

#### Scenario: Page being shared
- **WHEN** another page shares the active tab
- **THEN** the URL field shows no screen-sharing indicator, and the tab's row shows the recording dot

#### Scenario: Opening site controls
- **WHEN** the user rests the pointer on the URL field of an HTTPS page and clicks the site-controls button
- **THEN** the Site Control Center opens attached to the button

#### Scenario: Opening site controls on the new tab page
- **WHEN** the active tab is the new tab page and the user rests the pointer on the URL field
- **THEN** the site-controls button shows, and clicking it opens the Site Control Center

### Requirement: Recording dot on a tab's row
While a tab's page uses the camera, the microphone or both, or another page or an extension shares the tab, its row SHALL show a recording dot left of its favicon, as in Arc: an 8-point white disc holding a 6-point red core, the same in Light and Dark Mode. This SHALL apply to Today tabs, pinned tabs and tabs in folders, selected or not, in every window that lists the tab. A page's own screen capture and location SHALL show no dot.

#### Scenario: A background tab starts a call
- **WHEN** a Today tab that isn't selected starts using the camera and the microphone
- **THEN** its row shows the recording dot left of its favicon

#### Scenario: Microphone only
- **WHEN** a pinned tab's page uses the microphone and not the camera
- **THEN** its row shows the recording dot

#### Scenario: Recording stops
- **WHEN** the page stops using the camera and the microphone
- **THEN** the dot leaves the row

#### Scenario: Screen sharing only
- **WHEN** a tab's page shares the screen without the camera or the microphone
- **THEN** its row shows no dot

#### Scenario: Being shared
- **WHEN** "Meeting" shares the tab "Slides"
- **THEN** the row of "Slides" shows the recording dot until the sharing stops

### Requirement: The recording dot explains itself
The recording dot SHALL have the tooltip "This tab is using your camera or microphone", or "This tab is being shared" while the tab is shared, whatever else it uses, in Clair's language, and VoiceOver SHALL read the same text for it, before the tab's title. Clicking the dot SHALL do what clicking its row or tile there does.

#### Scenario: Tooltip
- **WHEN** the user rests the pointer on a row's recording dot
- **THEN** the tooltip "This tab is using your camera or microphone" shows

#### Scenario: Tooltip of a shared tab
- **WHEN** the user rests the pointer on the recording dot of a tab that's shared
- **THEN** the tooltip "This tab is being shared" shows

#### Scenario: Clicking the dot
- **WHEN** the user clicks the recording dot of a row that isn't selected
- **THEN** the row's tab is selected
