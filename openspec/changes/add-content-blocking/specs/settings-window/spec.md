# Spec Delta

## MODIFIED Requirements

### Requirement: Pages of the Settings window
The Settings window SHALL show a toolbar of pages, General, Privacy, Profiles, Links and Advanced in that order, with each page's rows grouped in rounded cards. Choosing a toolbar item SHALL show that page in place of the current one, and the window's title SHALL be the shown page's name. Every page SHALL have the same width, so the window keeps its width when the page changes. The window SHALL open on General each time it opens; it SHALL NOT remember the page last shown.

#### Scenario: Opening
- **WHEN** the user opens Settings
- **THEN** the window shows the General page, titled "General", with toolbar items General, Privacy, Profiles, Links and Advanced

#### Scenario: Switching pages
- **WHEN** the Settings window shows General and the user chooses Advanced in the toolbar
- **THEN** the window shows the Advanced page in place of General, and its title becomes "Advanced"

#### Scenario: Opening again
- **WHEN** the user leaves the Settings window on Advanced, closes it and opens Settings again
- **THEN** the window shows the General page

#### Scenario: Profiles page
- **WHEN** the user chooses Profiles in the toolbar
- **THEN** the window shows the Profiles page at the same width as the other pages, and its title becomes "Profiles"

#### Scenario: Privacy page
- **WHEN** the user chooses Privacy in the toolbar
- **THEN** the window shows the Privacy page at the same width as the other pages, and its title becomes "Privacy"

## ADDED Requirements

### Requirement: Privacy page icon
The Privacy page's toolbar item SHALL show a shield with one half filled, as Dia's Privacy icon.

#### Scenario: The toolbar
- **WHEN** the Settings window shows
- **THEN** the Privacy item, second in the toolbar, shows the half-filled shield above its name

### Requirement: Content blocking switches
The Privacy page SHALL show, under the heading "Content blocking", one card of three rows in this order: "Block ads", "Block trackers" and "Block cookie banners". Each row SHALL have a coloured icon at its leading edge, as Dia's rows, and a switch at its trailing edge that shows and changes its category (`content-blocking`). A change SHALL apply at once.

#### Scenario: A new user
- **WHEN** a new user opens Settings › Privacy
- **THEN** "Block ads" and "Block trackers" are on and "Block cookie banners" is off

#### Scenario: Turning a category off
- **WHEN** the user turns "Block trackers" off
- **THEN** every Trackers list is off, and pages loaded from then on aren't filtered by them

### Requirement: Cookie banner warning
The "Block cookie banners" row SHALL show an info icon after its label. Resting the pointer on the icon SHALL show "Blocking cookie banners may cause pages to load incorrectly", and VoiceOver SHALL read that text for the icon. The other two rows SHALL have no info icon.

#### Scenario: Hovering
- **WHEN** the pointer rests on the info icon beside "Block cookie banners"
- **THEN** a tooltip reads "Blocking cookie banners may cause pages to load incorrectly"

### Requirement: The switches follow the lists
The three switches SHALL show their categories as they are at every moment, including while the lists dialog is open over the page and after a change made in onboarding or elsewhere.

#### Scenario: The last list unchecked in the dialog
- **WHEN** the user unchecks the last checked Trackers list in the lists dialog
- **THEN** the "Block trackers" switch behind the dialog turns off

### Requirement: Customize button
Below the card, at the trailing edge, the Privacy page SHALL have a "Customize…" button that opens the lists dialog on the Settings window.

#### Scenario: Opening the dialog
- **WHEN** the user clicks "Customize…"
- **THEN** the lists dialog shows as a sheet on the Settings window

### Requirement: The lists dialog
The lists dialog SHALL be one of Clair's dialogs (`dialogs`), titled "Ad Block Lists", with the four sections of `content-blocking`'s catalog under the headings "Ad Blockers", "Trackers", "Cookie Banners" and "Regional Ad Blockers", in a list that scrolls. Each list SHALL be a row with a checkbox and the list's name. Its one button, Done, SHALL stay below the scrolling list; Return and Esc SHALL choose it, and it SHALL close the dialog.

#### Scenario: Sections
- **WHEN** the dialog opens for a new user
- **THEN** the lists of Ad Blockers and Trackers are checked, and those of Cookie Banners and Regional Ad Blockers aren't

#### Scenario: Done
- **WHEN** the user presses Return
- **THEN** the dialog closes and the Privacy page shows

### Requirement: Checking a list applies at once
Checking or unchecking a list in the dialog SHALL turn it on or off at once (`content-blocking`). The dialog SHALL have no Cancel, and closing it SHALL undo nothing.

#### Scenario: Checking a regional list
- **WHEN** "Block ads" is off and the user checks EasyList Germany
- **THEN** EasyList Germany is on, the "Block ads" switch turns on, and the Ad Blockers lists stay unchecked

#### Scenario: No row is disabled
- **WHEN** "Block ads" is off and the dialog opens
- **THEN** every row, the regional ones included, can be checked

### Requirement: A list's info button
Each row of the lists dialog SHALL end with an info button, as Arc's rows. Clicking it SHALL open the list's home page in a new tab, as More Settings… opens its page, and leave the dialog open. Its VoiceOver label SHALL name the list.

#### Scenario: EasyList's home page
- **WHEN** the user clicks the info button of EasyList's row
- **THEN** `https://easylist.to/` opens in a new tab of the most recently active browser window, and the dialog stays open
