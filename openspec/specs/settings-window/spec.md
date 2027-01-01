# settings-window Specification

## Purpose
Clair's native Settings window, in the style of Arc's: how Settings… opens it, its pages and their rows, and the hand-off to `chrome://settings` for Chromium's own settings.

## Requirements

### Requirement: Settings… opens the Settings window
The application menu SHALL contain exactly one Settings item, titled "Settings…" with the shortcut Cmd+,. Choosing it SHALL open Clair's native Settings window without opening a browser tab or window. There SHALL be at most one Settings window: choosing Settings… while it's open SHALL bring that window to the front.

#### Scenario: Opening Settings from the menu
- **WHEN** the user chooses Clair › Settings…
- **THEN** the native Settings window opens, and no tab showing `chrome://settings` opens

#### Scenario: One Settings item
- **WHEN** the user opens the Clair menu
- **THEN** it has exactly one item titled "Settings…", with the shortcut Cmd+,, and no item titled "Preferences…"

#### Scenario: Opening Settings with the shortcut
- **WHEN** a browser window is key and the user presses Cmd+,
- **THEN** the native Settings window opens

#### Scenario: Opening Settings again
- **WHEN** the Settings window is open behind a browser window and the user chooses Settings… again
- **THEN** the same Settings window comes to the front, and no second one opens

#### Scenario: No browser window open
- **WHEN** no browser window is open and the user chooses Settings…
- **THEN** the Settings window opens, and no browser window opens

### Requirement: Default browser row
The General page SHALL say whether Clair is the default web browser. When it isn't, the row SHALL offer "Make Default", which asks macOS to make Clair the default browser, leaving the confirmation to macOS. When it is, the row SHALL say so and show a green checkmark in place of the button. The row SHALL reflect a change made elsewhere, such as in System Settings, whenever the Settings window comes to the front.

#### Scenario: Clair isn't the default browser
- **WHEN** another browser is the default and the user opens the General page
- **THEN** the row says Clair isn't the default browser and offers "Make Default"

#### Scenario: Making Clair the default
- **WHEN** the user chooses "Make Default" and confirms macOS's prompt
- **THEN** Clair becomes the default web browser, and the row says Clair is the default browser, with a green checkmark in place of the button

#### Scenario: Changed in System Settings
- **WHEN** the Settings window is open on General, the user changes the default browser in System Settings, and then brings the Settings window to the front
- **THEN** the row shows the new state

### Requirement: Window dragging toggle
The Advanced page SHALL have a toggle labelled "Allow window dragging from the top of webpages" that shows and changes the window dragging preference of `browser-window`. It SHALL be on when no value is stored, and a change SHALL apply to open browser windows at once, without relaunching Clair.

#### Scenario: Default
- **WHEN** Clair has no stored value for the preference and the user opens the Advanced page
- **THEN** the toggle is on

#### Scenario: Turning it off
- **WHEN** the user turns the toggle off and then drags from empty space at the top of an open browser window's page
- **THEN** the drag reaches the page and the window doesn't move

#### Scenario: Turning it back on
- **WHEN** the user turns the toggle on again and drags from empty space at the top of the page
- **THEN** the window moves with the pointer

### Requirement: Full URL toggle
The Advanced page SHALL have, right below the window dragging toggle, a toggle labelled "Show full URL when Toolbar is enabled", as Arc's has, that shows and changes whether the toolbar shows the page's full URL (`page-toolbar`, "Full URL in the toolbar"). It SHALL be off when no value is stored, and a change SHALL apply to open windows at once.

#### Scenario: Default
- **WHEN** Clair has no stored value for the preference and the user opens the Advanced page
- **THEN** the toggle is off, right below "Allow window dragging from the top of webpages"

#### Scenario: Turning it on
- **WHEN** the toolbar is shown in two open windows and the user turns the toggle on
- **THEN** both windows' toolbars show their page's full URL

### Requirement: More Settings opens Chromium's settings
The Advanced page SHALL have a "More Settings…" button that opens `chrome://settings` in a new foreground tab of the most recently active browser window, or in a new browser window if none is open, and closes the Settings window. `chrome://settings` SHALL stay reachable by URL as well.

#### Scenario: More Settings with a browser window open
- **WHEN** a browser window is open and the user chooses "More Settings…" on the Advanced page
- **THEN** the Settings window closes, and that window comes to the front with a new tab showing `chrome://settings`

#### Scenario: More Settings with no browser window open
- **WHEN** no browser window is open and the user chooses "More Settings…"
- **THEN** the Settings window closes, and a new browser window opens showing `chrome://settings`

### Requirement: Peek toggle
The Links page SHALL have a toggle labelled "Open a Peek window when clicking on links with Shift held" that shows and changes the Peek preference, kept for the user across launches. It SHALL be on when no value is stored. A change SHALL apply to open windows at once. While it's off, Shift+clicking a link SHALL open a new window, as in Chromium.

#### Scenario: Default
- **WHEN** Clair has no stored value for the preference and the user opens the Links page
- **THEN** the toggle is on

#### Scenario: Turning it off
- **WHEN** the user turns the toggle off and Shift+clicks a link in an open window
- **THEN** the link opens in a new window, and no Peek opens

#### Scenario: Turning it back on
- **WHEN** the user turns the toggle on again and Shift+clicks a link
- **THEN** the link opens in a Peek

### Requirement: Warn before quitting toggle
The Advanced page SHALL have a toggle labelled "Warn before quitting" that shows and changes Chromium's warn-before-quitting setting. It SHALL be on when the user never changed it, as in Chromium, and a change SHALL apply at once. While it is on, Cmd+Q and Clair › Quit Clair SHALL ask in a quit dialog laid out as Dia's, and Chromium's "Hold ⌘Q to Quit" panel SHALL NOT show. No other quit SHALL ask. The menu bar SHALL NOT have Chromium's own "Warn Before Quitting" item, which the toggle replaces.

#### Scenario: On
- **WHEN** the toggle is on and the user presses Cmd+Q
- **THEN** Clair shows the quit dialog on the window and keeps running until the user answers

#### Scenario: The quit dialog
- **WHEN** the quit dialog shows
- **THEN** it is on the key browser window, or the most recently active one, with the title "Are you sure you want to quit Clair?", the message "You may lose unsaved work in your tabs.", "Always quit" at the bottom leading corner, and Cancel and a destructive Quit at the trailing corner, as in Dia's

#### Scenario: Cancel
- **WHEN** the quit dialog shows and the user presses Esc or clicks Cancel
- **THEN** the dialog closes and Clair keeps running

#### Scenario: Quit
- **WHEN** the quit dialog shows and the user presses Return or clicks Quit
- **THEN** Clair quits

#### Scenario: Always quit
- **WHEN** the quit dialog shows and the user clicks "Always quit"
- **THEN** Clair quits, and after the next launch the toggle is off and Cmd+Q quits at once

#### Scenario: The Quit menu item
- **WHEN** the toggle is on and the user chooses Clair › Quit Clair
- **THEN** Clair shows the quit dialog

#### Scenario: Other quits
- **WHEN** the toggle is on and the user quits from the Dock, logs out, or Clair relaunches for an update, or no browser window is open
- **THEN** Clair quits without the dialog

#### Scenario: A download in progress
- **WHEN** the toggle is on, a download is in progress and the user presses Cmd+Q
- **THEN** only Chromium's warning about the download shows

#### Scenario: Off
- **WHEN** the user turns the toggle off and presses Cmd+Q
- **THEN** Clair quits at once

#### Scenario: Menu bar
- **WHEN** the user opens the Clair menu
- **THEN** it has no "Warn Before Quitting" item

### Requirement: Restore windows toggle
The Advanced page SHALL have a toggle labelled "When opening Clair, restore windows from previous session", as Arc's has, that shows and changes whether Clair reopens the previous session's windows at launch (`browser-window`, "Windows restored at launch"). It SHALL be off when no value is stored, and a change SHALL apply from the next launch.

#### Scenario: Default
- **WHEN** Clair has no stored value for the preference and the user opens the Advanced page
- **THEN** the toggle is off

#### Scenario: Turning it on
- **WHEN** the user turns the toggle on, quits with two windows open and relaunches
- **THEN** both windows reopen

### Requirement: Pages of the Settings window
The Settings window SHALL show a toolbar of pages, General, Profiles, Privacy, Links and Advanced in that order, with each page's rows grouped in rounded cards. Choosing a toolbar item SHALL show that page in place of the current one, and the window's title SHALL be the shown page's name. Every page SHALL have the same width, so the window keeps its width when the page changes. The window SHALL open on General each time it opens; it SHALL NOT remember the page last shown.

#### Scenario: Opening
- **WHEN** the user opens Settings
- **THEN** the window shows the General page, titled "General", with toolbar items General, Profiles, Privacy, Links and Advanced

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

### Requirement: Peek on links to other sites toggle
The Links page SHALL have, below the Peek toggle, a toggle labelled "Open a Peek window when clicking on links to other sites" with the note "Note: This only affects Favorites and Pinned tabs" in italics, as Arc's. It SHALL show and change the preference for links to other sites (`peek`), kept for the user across launches, on when no value is stored, and a change SHALL apply to open windows at once.

#### Scenario: Default
- **WHEN** Clair has no stored value for the preference and the user opens the Links page
- **THEN** the toggle is on, below the Shift-click toggle, with its note in italics

#### Scenario: Turning it off
- **WHEN** the user turns the toggle off and clicks a link to another site in an open favorite
- **THEN** the favorite navigates to the link, and no Peek opens

### Requirement: Link Rules button
The Links page SHALL end with a card of its own below the Peek toggles, with no divider between them and the same spacing as between the Advanced page's cards, laid out as Arc's Air Traffic Control row: one row labelled "Choose where links open inside Clair", without a full stop, with a "Link Rules…" button at its trailing edge, and no info button. The button SHALL open the Link Rules dialog on the Settings window (`link-rules`).

#### Scenario: The row
- **WHEN** the user opens the Links page
- **THEN** below the Peek toggles' card, with no divider, a separate card shows "Choose where links open inside Clair" and a "Link Rules…" button, with no info button

#### Scenario: Opening the dialog
- **WHEN** the user chooses "Link Rules…"
- **THEN** the Link Rules dialog opens on the Settings window, which dims behind it

### Requirement: Links page icon
The Links page's toolbar item SHALL show the `macwindow.on.rectangle` symbol, a window over a window as Arc's Links icon.

#### Scenario: The toolbar
- **WHEN** the user opens the Settings window
- **THEN** the Links item shows a window over a window

### Requirement: Peek explanation
The Links page SHALL start with Arc's explanation of Peek, in plain text above the Peek toggles' card: "Peek is a way to preview a link without opening a new tab. It's perfect for quickly looking at a link from an email or news article."

#### Scenario: Opening the Links page
- **WHEN** the user opens the Links page
- **THEN** the explanation shows above the Peek toggles

### Requirement: Location bar picker
The General page SHALL have, below the default browser row, a row labelled "Location bar" that shows and changes the toolbar preference (`page-toolbar`). It SHALL offer two choices side by side, "Toolbar" and "Sidebar", each a drawing of the top-left corner of a Clair window in that layout above its name. The chosen one SHALL have an accent-coloured ring and a bold name. A change SHALL apply to open windows at once.

#### Scenario: Default
- **WHEN** Clair has no stored value for the toolbar preference and the user opens the General page
- **THEN** the "Location bar" row shows "Toolbar" chosen, with an accent ring around its drawing

#### Scenario: Choosing Sidebar
- **WHEN** the user clicks the "Sidebar" drawing
- **THEN** "Sidebar" becomes the chosen one, and every open window moves its browser controls into the sidebar

#### Scenario: Changed from the menu bar
- **WHEN** the Settings window shows General and the user presses ⇧⌘D in a browser window
- **THEN** the row's choice changes to match

#### Scenario: Drawings
- **WHEN** the row shows
- **THEN** the "Toolbar" drawing shows the window controls in their colours and, across the top of the page, the sidebar toggle, back, forward and reload symbols, and the "Sidebar" drawing shows those symbols and the URL field in the sidebar above its tabs, both in the current appearance and accent colour

#### Scenario: VoiceOver and keyboard
- **WHEN** VoiceOver reads the row
- **THEN** it reads the two choices as a group labelled "Location bar", says which one is chosen, and lets the user choose the other with the keyboard

### Requirement: Automatically close unpinned tabs row
The General page SHALL have a card of its own below the "Shortcut for Spaces" card, with no divider between them and the same spacing as between the Advanced page's cards, and above the "Sync with iCloud" card. It SHALL hold one row labelled "Automatically close unpinned tabs" with a pop-up menu at its trailing edge offering, in this order, "Off", "12 hours", "24 hours", "3 days" and "7 days".

#### Scenario: The card
- **WHEN** the user opens the General page
- **THEN** below the "Shortcut for Spaces" card, a separate card shows "Automatically close unpinned tabs" with a pop-up menu, and only the "Sync with iCloud" card is below it

#### Scenario: The choices
- **WHEN** the user opens the pop-up menu
- **THEN** it offers "Off", "12 hours", "24 hours", "3 days" and "7 days", in that order, with the chosen one checked

#### Scenario: VoiceOver
- **WHEN** VoiceOver reads the row
- **THEN** it reads the pop-up menu as "Automatically close unpinned tabs" with its chosen value

### Requirement: Automatically close unpinned tabs preference
The pop-up menu SHALL show and change when Clair closes idle Today tabs (`tab-auto-close`), one choice for the whole app kept across launches. It SHALL show "3 days" when no value is stored, or when the stored value isn't one of the five. A change SHALL apply without relaunching Clair.

#### Scenario: Default
- **WHEN** Clair has no stored value for the preference and the user opens the General page
- **THEN** the menu shows "3 days"

#### Scenario: Choosing a time
- **WHEN** the user chooses "12 hours", quits and relaunches Clair, and opens the General page
- **THEN** the menu shows "12 hours"

#### Scenario: Turning it off
- **WHEN** the user chooses "Off"
- **THEN** the menu shows "Off", and no Today tab closes automatically from then on

### Requirement: Delete All Data & Reset button
The Advanced page SHALL end with a card of its own holding one row, labelled "Delete everything and start over", with a "Delete All Data & Reset…" button at its trailing edge. The button SHALL open the reset's dialog on the Settings window (`data-reset`).

#### Scenario: The card
- **WHEN** the user opens the Advanced page
- **THEN** its last card, below the one with "More Settings…", shows "Delete everything and start over" with the "Delete All Data & Reset…" button

#### Scenario: Opening the dialog
- **WHEN** the user clicks "Delete All Data & Reset…"
- **THEN** the reset's dialog opens on the Settings window, which dims behind it, and nothing is deleted yet

#### Scenario: While onboarding shows
- **WHEN** onboarding shows
- **THEN** the button can't be reached, since Settings… is disabled

### Requirement: Shortcut for Spaces row
The General page SHALL have a card of its own between the first card and the "Automatically close unpinned tabs" card, holding one row labelled "Shortcut for Spaces" with a pop-up menu at its trailing edge offering, in this order, "Control (⌃1–9)" and "Command (⌘1–9)".

#### Scenario: The row
- **WHEN** the user opens the General page
- **THEN** a card of its own shows "Shortcut for Spaces" with a pop-up menu, below the first card and above the "Automatically close unpinned tabs" card

#### Scenario: The choices
- **WHEN** the user opens the pop-up menu
- **THEN** it offers "Control (⌃1–9)" and "Command (⌘1–9)", in that order, with the chosen one checked

### Requirement: Shortcut for Spaces subtitle
Under the "Shortcut for Spaces" label, a subtitle SHALL name the keys that select tabs: "Tabs use Command (⌘1–9)" while the menu shows the Ctrl keys, and "Tabs use Control (⌃1–9)" while it shows the Cmd keys. The label and the subtitle SHALL each read whole without the menu's value.

#### Scenario: The subtitle follows the choice
- **WHEN** the menu shows "Control (⌃1–9)" and the user chooses "Command (⌘1–9)"
- **THEN** the subtitle changes from "Tabs use Command (⌘1–9)" to "Tabs use Control (⌃1–9)"

#### Scenario: VoiceOver
- **WHEN** VoiceOver reads the row
- **THEN** it reads the pop-up menu as "Shortcut for Spaces" with its chosen value, and the subtitle with it

#### Scenario: Another language
- **WHEN** Clair runs in a language whose verb comes last and the user opens the General page
- **THEN** the label and the subtitle are each a whole phrase in that language, and neither depends on the menu coming after it

### Requirement: Shortcut for Spaces preference
The pop-up menu SHALL show and change which of Ctrl and Cmd the number keys take to show a Space (`spaces`, "Number shortcuts for Spaces and tabs"), one choice for the whole app kept across launches. It SHALL show "Control (⌃1–9)" when no value is stored, or when the stored value is neither choice. A change SHALL apply without relaunching Clair.

#### Scenario: Default
- **WHEN** Clair has no stored value for the preference and the user opens the General page
- **THEN** the menu shows "Control (⌃1–9)"

#### Scenario: Kept across launches
- **WHEN** the user chooses "Command (⌘1–9)", quits and relaunches Clair, and opens the General page
- **THEN** the menu shows "Command (⌘1–9)"

#### Scenario: A value that isn't a choice
- **WHEN** the stored value is neither choice and the user opens the General page
- **THEN** the menu shows "Control (⌃1–9)", and Ctrl with a number shows a Space

### Requirement: Privacy page icon
The Privacy page's toolbar item SHALL show a shield with one half filled, as Dia's Privacy icon.

#### Scenario: The toolbar
- **WHEN** the Settings window shows
- **THEN** the Privacy item, third in the toolbar, shows the half-filled shield above its name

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
The lists dialog SHALL be one of Clair's dialogs (`dialogs`), titled "Customize Ad Block Lists", with the four sections of `content-blocking`'s catalog under the headings "Ad Blockers", "Trackers", "Cookie Banners" and "Regional Ad Blockers", in a list that scrolls. Each list SHALL be a row with a checkbox and the list's name. Its one button, Done, SHALL stay below the scrolling list; Return and Esc SHALL choose it, and it SHALL close the dialog.

#### Scenario: Sections
- **WHEN** the dialog opens for a new user on a Mac in English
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

### Requirement: Sync with iCloud card
The General page SHALL end with a card of its own holding a switch labelled "Sync with iCloud", with the subtitle "Keep your Spaces, tabs and favorites the same on all your Macs." and, below it, the status line while sync is on or has something to say (`icloud-sync`). It SHALL show "Delete from iCloud…" only while sync is on. The switch SHALL show on only once sync is on, and SHALL be disabled while Clair is looking in iCloud.

#### Scenario: The card
- **WHEN** the user opens the General page with sync off
- **THEN** the last card shows "Sync with iCloud" with its subtitle and a switch that is off, and no "Delete from iCloud…"

#### Scenario: On
- **WHEN** sync is on and everything has synced
- **THEN** the switch is on, and the card shows "Up to date" and "Delete from iCloud…"

#### Scenario: Cancelling the question
- **WHEN** the user clicks the switch, Clair asks which sidebar to use, and the user cancels
- **THEN** the switch is off

#### Scenario: VoiceOver
- **WHEN** VoiceOver reads the switch
- **THEN** it reads "Sync with iCloud", whether it's on, and the status
