# Spec Delta

## ADDED Requirements

### Requirement: Recording dot on a card
While the panel shows, the card of a tab whose page used the camera, the microphone or both when the switcher opened SHALL show a recording dot, selected or not, as in Arc: a 20-point white disc with a soft shadow, holding a 14-point red core, the same in Light and Dark Mode. Its centre SHALL be 4 points in from the leading and top edges of the card's preview, over the preview. The preview, favicons and title SHALL keep their places. Screen capture and location SHALL show no dot.

#### Scenario: A tab in a call
- **WHEN** "Meeting" uses the camera and the microphone, the window shows "Docs", and the user holds Ctrl+Tab
- **THEN** the card of "Meeting" shows the recording dot over its preview's top-left corner, and the card of "Docs" shows none

#### Scenario: The shown tab records
- **WHEN** the window shows "Meeting", which uses the microphone, and the user holds Ctrl+Tab
- **THEN** the first card, which isn't selected, shows the recording dot

#### Scenario: No preview yet
- **WHEN** a recording tab's card has no preview yet
- **THEN** the dot shows over the blank preview's top-left corner, and stays there when the preview arrives

#### Scenario: Screen sharing only
- **WHEN** a tab's page shares the screen without the camera or the microphone
- **THEN** its card shows no dot

#### Scenario: Recording stops while the panel shows
- **WHEN** the panel shows a card with the dot and its page stops using the microphone
- **THEN** the card keeps the dot until the switcher closes, and shows none the next time it opens

#### Scenario: Clicking the dot
- **WHEN** the user clicks a card's recording dot with Ctrl held
- **THEN** the switcher closes and the window shows that card's tab

### Requirement: Recording dot on a split's card
A split's card SHALL show one recording dot, at the top-left corner of the card's preview, when either of its pages or both use the camera or the microphone, whichever pane records.

#### Scenario: The trailing page records
- **WHEN** the recent tabs include a split of "News" and "Meeting", and "Meeting", on the right, uses the camera
- **THEN** the split's card shows one dot, at its preview's top-left corner, over the page of "News"

#### Scenario: Both pages record
- **WHEN** both pages of a split use the microphone
- **THEN** the split's card shows one dot

### Requirement: A card's recording dot pulses with the sidebar's
A card's recording dot SHALL pulse as `sidebar`'s "The recording dot pulses" says, with the same period and the same faintest opacity, in step with every other dot that shows. With Reduce Motion on, its core SHALL stay at full red.

#### Scenario: In step
- **WHEN** the sidebar shows the dot on the row of "Meeting" and the switcher shows it on the card
- **THEN** both cores fade and return together

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and a card shows the recording dot
- **THEN** its core stays at full red

### Requirement: VoiceOver reads a card's recording dot
VoiceOver SHALL read "This tab is using your camera or microphone", in Clair's language, after the title of a card that shows the recording dot, as part of the card's one element. The card's dot SHALL have no tooltip.

#### Scenario: A recording card
- **WHEN** VoiceOver reads the card of "Meeting", which shows the recording dot
- **THEN** it reads "Meeting" and then "This tab is using your camera or microphone"

#### Scenario: A card without the dot
- **WHEN** VoiceOver reads the card of "Docs", which doesn't record
- **THEN** it reads the title alone
