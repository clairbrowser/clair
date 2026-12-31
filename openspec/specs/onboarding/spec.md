# onboarding Specification

## Purpose

Greets a new user on Clair's first run, in a window of its own shown before any browser window: a welcome, an offer to import from their old browser, what to block on websites, and the choice of where the location bar goes.

## Requirements

### Requirement: Onboarding shows on a first run
Clair SHALL show onboarding when it launches with onboarding unfinished, except as "Launches that open no browser window" says. Onboarding SHALL become unfinished on Chromium's first run of a data folder, and at no other time, so it shows once per data folder and not per profile. A launch that Chromium doesn't treat as a first run, such as one with `--no-first-run`, SHALL NOT make it unfinished.

#### Scenario: A new user
- **WHEN** Clair launches on a Mac with no Clair data folder
- **THEN** the onboarding window shows its welcome screen, and no browser window opens

#### Scenario: An existing user after an update
- **WHEN** a user whose data folder was made by an earlier Clair updates to a version with onboarding and launches it
- **THEN** their browser windows open as usual and onboarding doesn't show

#### Scenario: A test launch
- **WHEN** Clair launches with `--no-first-run` and a new data folder
- **THEN** a browser window opens and onboarding doesn't show

#### Scenario: A second profile
- **WHEN** a user who finished onboarding adds a profile, deletes their first one and relaunches Clair
- **THEN** onboarding doesn't show

### Requirement: Launches that open no browser window
A launch that wouldn't open a normal browser window, one with `--app`, `--app-id`, `--no-startup-window` or `--headless`, SHALL show no onboarding and SHALL leave onboarding as it was, finished or unfinished, except that the first launch of a new data folder SHALL make it unfinished whether or not it opens a window. The next launch that would open a normal browser window SHALL show onboarding if it's unfinished.

#### Scenario: A headless first run
- **WHEN** Clair's first launch on a new data folder is with `--headless`, and its second is a normal launch
- **THEN** the first shows no onboarding window, and the second shows onboarding

#### Scenario: An app window before onboarding is finished
- **WHEN** onboarding is unfinished and Clair launches with `--app` and a URL
- **THEN** the app window opens, no onboarding shows, and onboarding stays unfinished

### Requirement: Only Get Started finishes onboarding
Onboarding SHALL stay unfinished until the user clicks Get Started on its last screen, except as "A ClairUI that can't show onboarding" says. Leaving Clair before that, however far the user went, SHALL leave it unfinished, and the next launch SHALL show onboarding again from the welcome screen. What the user did in it before leaving, an import, a content blocking choice or a location bar choice, SHALL stay done.

#### Scenario: Quitting on the import screen
- **WHEN** the user quits Clair while onboarding shows its import screen, and launches Clair again
- **THEN** onboarding shows its welcome screen, and no browser window opens

#### Scenario: Quitting after an import
- **WHEN** the user imports from Arc in onboarding, quits before Get Started, and launches Clair again
- **THEN** onboarding shows again, and what the import brought is still in Clair

#### Scenario: Quitting after the privacy screen
- **WHEN** the user turns "Block cookie banners" on in onboarding, quits before Get Started, and launches Clair again
- **THEN** onboarding shows again, and its privacy screen shows "Block cookie banners" on

#### Scenario: Finished
- **WHEN** the user clicks Get Started, quits Clair and launches it again
- **THEN** browser windows open as usual and onboarding doesn't show

### Requirement: A ClairUI that can't show onboarding
When the ClairUI Clair loads can't show onboarding, Clair SHALL mark onboarding finished at launch, hold no browser window, and open windows as usual. A later launch with a ClairUI that can show it SHALL NOT show it for that data folder.

#### Scenario: A ClairUI without onboarding
- **WHEN** onboarding is unfinished and Clair launches with a ClairUI that can't show onboarding, then later with one that can
- **THEN** the first launch opens browser windows as usual, and the later one shows no onboarding

### Requirement: The onboarding window
Onboarding SHALL show in one window of its own, centred on the screen, with no title, no close, minimise or zoom button, and a size the user can't change and that stays the same from screen to screen. The window SHALL NOT be a browser window and SHALL show no sidebar, tabs or page.

#### Scenario: No way to close it
- **WHEN** the onboarding window shows and the user presses Cmd+W
- **THEN** the window stays open

#### Scenario: From screen to screen
- **WHEN** the user goes from the welcome screen to the import screen
- **THEN** the window keeps its size and place

### Requirement: The welcome screen
The first screen SHALL show Clair's app icon, the welcome word below it, and one button, Next, which Return chooses. Next SHALL show the import screen. Esc SHALL do nothing on this screen.

#### Scenario: Next
- **WHEN** the welcome screen shows and the user presses Return
- **THEN** the import screen shows

#### Scenario: Esc
- **WHEN** the welcome screen shows and the user presses Esc
- **THEN** the welcome screen stays

### Requirement: The welcome in each language
The welcome word SHALL be "Welcome" in the language Clair runs in, then in each other language Clair ships, one at a time in a fixed order, each fading into the next, and around again for as long as the screen shows. A language that doesn't translate the word SHALL be left out, so no word shows twice in a round. Each word SHALL be a translation from Clair's catalog, drawn in its own language's letterforms.

#### Scenario: A French system
- **WHEN** Clair runs in French and the welcome screen shows
- **THEN** the word is first "Bienvenue", then changes to the word of each other language in turn, and comes back to "Bienvenue"

#### Scenario: A system language Clair doesn't ship
- **WHEN** the system language is Swedish, so Clair runs in English
- **THEN** the word is first "Welcome"

#### Scenario: A language without the word
- **WHEN** Clair ships Polish and the catalog has no Polish for "Welcome"
- **THEN** the round has no word for Polish, and "Welcome" shows once in it

#### Scenario: Before any translation
- **WHEN** no shipped language translates "Welcome"
- **THEN** the word stays "Welcome" and doesn't change

### Requirement: The welcome for assistive settings
With Reduce Motion on, the welcome word SHALL stay in the language Clair runs in. VoiceOver SHALL read the word in the language Clair runs in, and SHALL NOT announce it again as the word shown changes.

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on, Clair runs in German and the welcome screen shows
- **THEN** the word stays "Willkommen"

#### Scenario: VoiceOver
- **WHEN** VoiceOver is on, Clair runs in English and the welcome screen shows French's word
- **THEN** VoiceOver reads the word as "Welcome" when the user moves to it, and says nothing as the word changes

### Requirement: The import screen
The second screen SHALL show the import's steps as the import dialog shows them (`browser-import`). Each step before the import runs SHALL have the dialog's title, message, content and default button, with Skip in place of Cancel ("Skipping the import"). The progress and the summary SHALL follow "The end of an import in onboarding".

#### Scenario: The first step
- **WHEN** the import screen shows on a Mac with Arc installed
- **THEN** it reads "Import from your old browser" with a card for Safari, one for Arc and one for Clair, Skip at the bottom leading corner, and Continue alone at the bottom trailing corner

#### Scenario: A protected source
- **WHEN** the user chooses Chrome and clicks Continue
- **THEN** the open panel asking to allow access shows as a sheet on the onboarding window

### Requirement: Skipping the import
Each step of the import screen before the import runs SHALL have Skip at the bottom leading corner, which Esc chooses. Skip SHALL import nothing and show the privacy screen. The progress and the summary SHALL have no Skip.

#### Scenario: Skip
- **WHEN** the user clicks Skip on the step that lists Arc's profiles
- **THEN** nothing is imported and the privacy screen shows

#### Scenario: No Skip on the summary
- **WHEN** an import finishes in onboarding
- **THEN** the summary shows Continue and no Skip

### Requirement: Onboarding only goes forward
No screen of onboarding SHALL have a button that returns to an earlier screen. The import screen SHALL keep the import dialog's Back on the steps where the dialog has it, which returns to the import's previous step and never to the welcome screen.

#### Scenario: The import's first step
- **WHEN** the import screen shows its first step
- **THEN** it has no Back

#### Scenario: Back within the import
- **WHEN** the user clicks Back on the step that lists Arc's profiles
- **THEN** the import's first step shows, still on the import screen

### Requirement: The end of an import in onboarding
While an import runs, the import screen SHALL show its progress with no buttons. Its summary SHALL be the import dialog's, "Import Complete" or "Import Failed", with one button, Continue, in place of the dialog's Done and with no Skip, which Return and Esc choose and which shows the privacy screen.

#### Scenario: An import completes
- **WHEN** an import from Arc finishes in onboarding
- **THEN** the screen reads "Import Complete" with its counts and one button, Continue

#### Scenario: A failed import
- **WHEN** an import in onboarding brings nothing over because it couldn't run
- **THEN** the screen reads "Import Failed" with Continue, and Continue shows the privacy screen

### Requirement: The location bar screen
The last screen SHALL be titled "Where do you want the location bar?", with the message "You can change this later in Settings.". It SHALL show the Location bar picker of Settings › General (`settings-window`), larger, with the current setting chosen. Choosing one SHALL change the setting at once.

#### Scenario: The default
- **WHEN** a new user reaches the location bar screen
- **THEN** the Toolbar and Sidebar drawings show side by side, with Toolbar chosen

#### Scenario: Choosing Sidebar
- **WHEN** the user clicks the Sidebar drawing
- **THEN** Sidebar is chosen, and Settings › General would show Sidebar chosen too

### Requirement: The location bar screen's button
The location bar screen SHALL have one button, Get Started, at the bottom trailing corner, which Return chooses. It SHALL have no Back. Esc SHALL do nothing on this screen.

#### Scenario: Return
- **WHEN** the location bar screen shows and the user presses Return
- **THEN** onboarding finishes as "Get Started" says

#### Scenario: No way back
- **WHEN** the location bar screen shows
- **THEN** its only button is Get Started, and no key returns to the privacy screen

### Requirement: Get Started
Get Started SHALL finish onboarding, close its window and open Clair's first browser window, as a launch with onboarding finished would, with the location bar where the user chose.

#### Scenario: Get Started with Sidebar chosen
- **WHEN** the user chose Sidebar and clicks Get Started
- **THEN** the onboarding window closes and a browser window opens with the address in its sidebar and no toolbar

#### Scenario: Get Started after an import
- **WHEN** the user imported two Spaces with Today tabs from Arc and clicks Get Started
- **THEN** the browser window that opens has both Spaces, with their pinned tabs and their Today tabs

### Requirement: No browser window while onboarding shows
While onboarding shows, Clair SHALL open no browser window, whatever asks for one. Menu commands that open a browser window or a page, Settings…, "Import from Another Browser…", "Export Clair Data…" and View › Hide Toolbar, whose choice onboarding's last screen makes, SHALL be disabled. Clicking Clair's Dock icon SHALL bring the onboarding window forward. Quit Clair, Hide Clair and About Clair SHALL work as usual.

#### Scenario: New Window
- **WHEN** onboarding shows and the user opens the File menu
- **THEN** New Window is disabled, and Cmd+N opens nothing

#### Scenario: Hide Toolbar
- **WHEN** onboarding shows and the user opens the View menu
- **THEN** Hide Toolbar is disabled, and Shift+Cmd+D changes nothing

#### Scenario: The Dock icon
- **WHEN** onboarding shows behind another app's windows and the user clicks Clair's Dock icon
- **THEN** the onboarding window comes forward and no browser window opens

#### Scenario: Quit
- **WHEN** onboarding shows and the user presses Cmd+Q
- **THEN** Clair quits, and onboarding stays unfinished

### Requirement: No unasked relaunch while onboarding shows
While onboarding shows, Clair SHALL NOT relaunch to install an update without the user asking for it (`software-updates`). A downloaded update SHALL still install when the user quits.

#### Scenario: An update arrives during an import
- **WHEN** an update finishes downloading while onboarding shows an import's progress, and the user leaves the Mac idle
- **THEN** Clair keeps running and the import goes on

#### Scenario: Quitting with an update waiting
- **WHEN** an update is waiting and the user quits Clair while onboarding shows
- **THEN** the update installs, and the next launch shows onboarding again

### Requirement: An import in onboarding replaces the first run's profile and Space
The first profile an import in onboarding would create SHALL be the first run's profile, renamed after the source's, and the first Space the import brings into that profile SHALL be the first run's Space, renamed and with the source's icon, so that after Get Started only the imported profiles and Spaces exist. Once an import uses the first run's profile, or onboarding is finished, later imports SHALL add to what Clair has.

#### Scenario: Importing from Arc
- **WHEN** a new user imports Arc's "Your Arc", with "Space 1" and "Space 2", and "Work", with "Space 3", in onboarding and clicks Get Started
- **THEN** Clair's profiles are "Your Arc" and "Work", its Spaces "Space 1", "Space 2" and "Space 3", and no other profile or Space exists

#### Scenario: Skipping the import
- **WHEN** a new user clicks Skip in onboarding and then Get Started
- **THEN** the browser window shows Clair's first Space in its default profile

#### Scenario: Safari's export
- **WHEN** a new user imports Safari's export in onboarding and clicks Get Started
- **THEN** the default profile holds Safari's bookmarks and history, and the browser window shows Clair's first Space

#### Scenario: A quit after the import
- **WHEN** a new user imports from Arc in onboarding, quits before Get Started, and imports from Chrome on the next launch
- **THEN** Arc's profiles stay as they came over, and Chrome's "Person 1" comes over as a new profile beside them

### Requirement: The privacy screen
The third screen, after the import and before the location bar, SHALL be titled "Block ads and trackers?", with the message "You can change this later in Settings.". It SHALL show the card of Settings › Privacy (`settings-window`): "Block ads", "Block trackers" and "Block cookie banners" with their icons and switches, and the info icon on "Block cookie banners" with the same text on hover. The switches SHALL show and change the same categories as Settings, at once.

#### Scenario: The defaults
- **WHEN** a new user reaches the privacy screen
- **THEN** "Block ads" and "Block trackers" are on, and "Block cookie banners" is off

#### Scenario: Turning ads off
- **WHEN** the user turns "Block ads" off on the privacy screen and finishes onboarding
- **THEN** Settings › Privacy shows "Block ads" off, and pages load their ads

#### Scenario: The warning
- **WHEN** the pointer rests on the info icon beside "Block cookie banners"
- **THEN** a tooltip reads "Blocking cookie banners may cause pages to load incorrectly"

### Requirement: The privacy screen's buttons
The privacy screen SHALL have "Customize…" at the bottom leading corner and Continue at the bottom trailing corner, which Return chooses and which shows the location bar screen. It SHALL have no Back and no Skip. Esc SHALL do nothing on this screen.

#### Scenario: Continue
- **WHEN** the privacy screen shows and the user presses Return
- **THEN** the location bar screen shows

#### Scenario: Changing nothing
- **WHEN** a new user clicks Continue without touching a switch
- **THEN** ads and trackers are blocked, with the regional lists for the Mac's language, and cookie banners aren't

### Requirement: The language's regional lists
When the privacy screen shows and the user has never chosen which lists are on, Clair SHALL turn on the regional lists for the Mac's language (`content-blocking`, "Regional lists for a language"), and the lists dialog SHALL show them checked.

#### Scenario: A regional list for the language
- **WHEN** a new user on a Mac whose first language is German reaches the privacy screen and clicks "Customize…"
- **THEN** EasyList Germany is checked, and the user can uncheck it

#### Scenario: A regional list unchecked, then onboarding again
- **WHEN** that user unchecks EasyList Germany, quits before Get Started, and reaches the privacy screen on the next launch
- **THEN** EasyList Germany is still unchecked

#### Scenario: No regional list for the language
- **WHEN** a new user on a Mac in English reaches the privacy screen
- **THEN** every regional list is off

### Requirement: The lists dialog in onboarding
"Customize…" on the privacy screen SHALL open the lists dialog of `settings-window` as a sheet on the onboarding window, with the same sections, rows and Done. Its rows SHALL have no info button there, since no page can open while onboarding shows.

#### Scenario: Customizing in onboarding
- **WHEN** the user clicks "Customize…", checks "EasyList - Cookie Notices" and clicks Done
- **THEN** the privacy screen shows "Block cookie banners" on

#### Scenario: No info buttons
- **WHEN** the lists dialog shows on the onboarding window
- **THEN** no row has an info button, and no browser window opens

### Requirement: Settings imported in onboarding
When an import in onboarding brings settings from a Clair export (`browser-import`, "Settings from a Clair export"), the privacy and location bar screens SHALL still show, with the imported choices. Its Settings checkbox SHALL have no note about replacing settings.

#### Scenario: The later screens
- **WHEN** a new user imports an export with "Block trackers" off and the location bar in the sidebar, Settings ticked
- **THEN** the privacy screen shows "Block trackers" off, and the location bar screen shows Sidebar chosen

#### Scenario: Regional lists
- **WHEN** the exporting user chose which lists are on, with no regional list, and a new user on a Mac in German imports the export with Settings ticked
- **THEN** the lists dialog shows EasyList Germany unchecked
