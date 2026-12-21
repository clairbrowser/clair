# Spec Delta

## ADDED Requirements

### Requirement: Sharing a tab
A page that asks to share the screen, such as a video call, SHALL be able to share a tab the user picks, and SHALL receive the tab's picture, and its sound if the user shares it, whether the tab is shown or in the background, until the page stops sharing or one of the two tabs closes.

#### Scenario: Sharing a tab in a call
- **WHEN** "Meeting" asks to share the screen and the user picks the tab "Slides"
- **THEN** the window shows "Slides" and "Meeting" receives its picture

#### Scenario: The shared tab in the background
- **WHEN** "Meeting" shares "Slides" and the user selects "Meeting"
- **THEN** "Meeting" still receives the picture of "Slides" as it changes

### Requirement: Border around a shared tab
While another page or an extension shares a tab, the card that shows the tab SHALL have a yellow border, as in Arc: a line centred on the card's edge, following its rounded corners, whose width goes from 2 points to 5 and back every 2 seconds at a steady speed. The card SHALL be the window's, a split's pane or a Peek's, whichever shows the shared tab. The border SHALL take no clicks. With Reduce Motion on, it SHALL stay 2 points wide. In page full screen, it SHALL NOT show.

#### Scenario: The shared tab is shown
- **WHEN** a page shares "Slides" and the window shows "Slides"
- **THEN** the card has the pulsing yellow border, and no bar shows over the page

#### Scenario: Another tab is shown
- **WHEN** a page shares "Slides" and the user selects "Mail"
- **THEN** the card has no border

#### Scenario: In a split
- **WHEN** a page shares "Slides", the trailing page of a split the window shows
- **THEN** the trailing pane has the border and the leading one doesn't

#### Scenario: Sharing stops
- **WHEN** the page stops sharing "Slides"
- **THEN** the border goes

## MODIFIED Requirements

### Requirement: Infobars
Infobars that Chromium attaches to a tab, such as the warning that the browser is being controlled by automated software or that an extension is debugging the browser, SHALL show as a bar at the top of that tab's card with their message, link and buttons, and SHALL act as Chromium's do. The infobars Chromium puts on every tab while a tab is shared SHALL NOT show (`Border around a shared tab`).

#### Scenario: Extension debugging the browser
- **WHEN** an extension attaches the debugger to a tab
- **THEN** a bar at the top of the card says that the extension started debugging the browser, and its cancel button detaches the debugger
