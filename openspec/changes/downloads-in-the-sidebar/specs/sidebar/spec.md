## ADDED Requirements

### Requirement: Clicking the downloads button
Clicking the downloads button SHALL show the most recently finished download's file selected in Finder, wherever the file is now, after a relaunch too. With no download, or when that file is gone, a click SHALL open the profile's download folder, or the user's Downloads folder when the profile asks where to save each file.

#### Scenario: Latest download
- **WHEN** the user downloads a file, moves it to another folder on the same volume and clicks the downloads button
- **THEN** Finder shows that folder with the file selected

#### Scenario: Latest download after a relaunch
- **WHEN** the user downloads a file, quits Clair, opens it again and clicks the downloads button
- **THEN** Finder shows the file selected

#### Scenario: Latest file deleted
- **WHEN** the most recent download's file is in the Trash and the user clicks the downloads button
- **THEN** Finder opens the profile's download folder

#### Scenario: Profile that asks where to save
- **WHEN** the profile asks where to save each file, nothing has been downloaded and the user clicks the downloads button
- **THEN** Finder opens the user's Downloads folder

### Requirement: Downloads list
The downloads list SHALL show the newest downloads, at most four, and fewer in a sidebar with no room for them, as rows over the bottom of the tab list, the newest at the bottom, with no panel behind them. While it's open, the tab list SHALL fade out behind it, and the media player's cards and the update banner SHALL be hidden. The rows SHALL fan out from the button as it opens and fall back as it closes; with Reduce Motion on, all of this SHALL change at once.

#### Scenario: Over the tabs
- **WHEN** two files were downloaded and the downloads list opens
- **THEN** the later one is the lowest row, just above the footer, and the tabs behind the rows and just above them fade out

#### Scenario: Media player playing
- **WHEN** the media player shows a card and the downloads list opens
- **THEN** the card is hidden while the list is open, and comes back once it has closed

#### Scenario: Small window
- **WHEN** the window is 300 points tall and the list opens with four downloads
- **THEN** it shows the newest that fit between the Space's name and the footer

### Requirement: When the downloads list opens and closes
The downloads list SHALL open once the pointer has rested on the downloads button for 0.125 seconds, or at once while the button shows progress or marks a download. It SHALL close 0.07 seconds after the pointer leaves the button and the list, or 0.5 seconds while the pointer is in the rest of the footer. With no downloads from this session nothing SHALL open. VoiceOver SHALL offer an action on the button that opens and closes the list.

#### Scenario: Pointer rests on the button
- **WHEN** a file was downloaded and the pointer rests on the downloads button
- **THEN** the list shows the file, and the button stops marking unseen downloads

#### Scenario: From the button to the list
- **WHEN** the list is open and the pointer moves from the button up to a row
- **THEN** the list stays open, until the pointer leaves it for the page or the tabs

#### Scenario: No downloads yet
- **WHEN** nothing has been downloaded in this session, in any window, and the pointer rests on the downloads button
- **THEN** no list opens

### Requirement: Rows of the downloads list
A finished download's row SHALL show a picture of its file, its name and how long ago it finished, kept up to date while the list is open. A click on it SHALL open the file, a drag SHALL take the file out of the window, and its button SHALL show the file in Finder. The row under the pointer SHALL have a fill.

#### Scenario: Opening a finished download
- **WHEN** the user clicks a finished download in the list
- **THEN** the file opens in its default app

#### Scenario: Dragging a file out
- **WHEN** the user drags a finished download's row to a Finder window
- **THEN** the row's image follows the pointer, the list stays open meanwhile, and the file is copied to that window's folder

### Requirement: Rows of unfinished downloads
A running download's row SHALL show its progress in place of a picture, an empty ring while the size isn't known, and, for a known size, the amount downloaded, the size and the time left; its button SHALL cancel it. A failed one that can go on SHALL have a button that resumes it, and a download Clair warns about, buttons that keep or delete it.

#### Scenario: Running download
- **WHEN** a 24 MB file is downloading with 4.7 MB of it here and 12 seconds left
- **THEN** its row says "4.7/24.0 MB · 12s", and the button at its end cancels it

### Requirement: Downloaded files are followed
Clair SHALL follow a downloaded file that's moved or renamed on its volume, after a relaunch too: its row SHALL show its present name, and opening it, showing it in Finder and dragging it SHALL use the file where it is. What Clair keeps to follow a file SHALL be the profile's own, SHALL NOT be saved for an incognito or guest window's downloads, and SHALL go when the download leaves Chromium's download history.

#### Scenario: File renamed
- **WHEN** the user renames a downloaded file in Finder and opens the downloads list
- **THEN** the row shows the new name, and clicking it opens the file

#### Scenario: History cleared
- **WHEN** the user clears the profile's download history and clicks the downloads button
- **THEN** Finder opens the profile's download folder

### Requirement: Downloaded files that are gone
As the downloads list opens, a file that was deleted or is in the Trash SHALL have its name struck through. Its row SHALL NOT open, drag or show it in Finder, and its context menu SHALL offer to remove it from the list.

#### Scenario: File in the Trash
- **WHEN** the user moves a downloaded file to the Trash and opens the downloads list
- **THEN** its name is struck through and clicking the row does nothing

#### Scenario: Removing a file that's gone
- **WHEN** the user right-clicks the row of a file that's gone and chooses Remove from List
- **THEN** the row leaves the list in every window

### Requirement: Tip on the downloads button
The first time a download lands on the downloads button, a tip on the button SHALL say that pointing at it shows the downloads and clicking it shows the latest one in Finder. It SHALL show once, SHALL leave the keyboard where it was, and SHALL close with its close button or as the downloads list opens.

#### Scenario: First download
- **WHEN** a download starts for the first time and its glyph lands on the downloads button
- **THEN** the tip shows, and what the user types still goes to the page

#### Scenario: Next downloads
- **WHEN** another download starts, in this launch or a later one
- **THEN** no tip shows

### Requirement: Landing on the page while the sidebar is hidden
When a download starts while the sidebar is hidden and not revealed, a button SHALL slide in over the page's bottom-leading corner, the glyph SHALL land on it and stay, and the button SHALL leave 2 seconds later, or once the pointer has left it. Clicking it SHALL do what clicking the downloads button does. The sidebar SHALL stay hidden. With Reduce Motion on, the button SHALL come and go at once, with the download on it.

#### Scenario: Sidebar hidden
- **WHEN** a download starts while the sidebar is hidden and not revealed
- **THEN** a button slides in over the page's bottom-leading corner, the glyph lands on it, the button leaves 2 seconds later, and the sidebar stays hidden

## MODIFIED Requirements

### Requirement: Tooltips in Arc's wording
The sidebar's controls SHALL have Clair's own tooltips, never the system's, in Arc's wording and with their shortcuts: "Hide sidebar" ("Show sidebar" while hidden, "Lock sidebar" while the hidden sidebar is revealed), "Go back", "Go forward", "Reload this page" or "Stop loading this page", "Copy URL", "Site Control Center", "Close tab" and "More options"; also the downloads button's, and a pinned extension's action title, or its name when that's empty.

#### Scenario: Tooltip on back
- **WHEN** the pointer rests on the back button
- **THEN** a tooltip reads "Go back"

#### Scenario: Tooltip on a tab's close button
- **WHEN** the pointer rests on a tab's close button
- **THEN** a tooltip reads "Close tab" with the keys ⌘ and W

#### Scenario: Tooltip on the revealed sidebar's button
- **WHEN** the toolbar is off, the hidden sidebar is revealed and the pointer rests on its sidebar button
- **THEN** a tooltip reads "Lock sidebar"

#### Scenario: Tooltip on the toolbar's sidebar button
- **WHEN** the toolbar is shown, the sidebar is hidden, and the pointer rests on the toolbar's sidebar button
- **THEN** a tooltip reads "Show sidebar" with the keys ⌘ and S

#### Scenario: Tooltip on a pinned extension
- **WHEN** a pinned extension has set its action's title to "3 logins for this site" and the pointer rests on its tile
- **THEN** a tooltip reads "3 logins for this site"

### Requirement: Downloads indicator
The sidebar SHALL always show a downloads button in its footer. It SHALL mark finished downloads the user hasn't looked at. Resting the pointer on it SHALL show the downloads list. Its tooltip SHALL say what a click does, "Show latest download in Finder", or "Open downloads folder" with no latest download to show, and SHALL NOT cover the list.

#### Scenario: Pointer on the button
- **WHEN** the pointer rests on the downloads button after a file was downloaded
- **THEN** the list opens above the button and the tooltip, "Show latest download in Finder", shows below the list

### Requirement: Download progress
While downloads run, the downloads button SHALL show their progress together, in every window: the running downloads of every profile, paused ones included. Those of unknown size SHALL be left out of it, so that the ring is empty when that's all of them.

#### Scenario: Download in progress
- **WHEN** a download starts
- **THEN** the downloads button shows the download's progress until it finishes

#### Scenario: Unknown size
- **WHEN** the only running download has an unknown size
- **THEN** the downloads button shows an empty ring until it finishes

#### Scenario: Download in another profile
- **WHEN** a download runs in one profile while a window of another profile is open
- **THEN** both windows' downloads buttons show the same progress, and clear it when the download ends

### Requirement: A revealed sidebar waits for its popovers
While the Site Control Center, a folder's popover (`tab-folders`) or the plus menu is open from a revealed sidebar, the sidebar SHALL stay revealed, wherever the pointer is. Once the popover closes, the sidebar SHALL conceal as usual if the pointer is outside it.

#### Scenario: Site Control Center open
- **WHEN** the Site Control Center is open from a revealed sidebar and the pointer moves over the page
- **THEN** the sidebar stays revealed

#### Scenario: Downloads list open
- **WHEN** the downloads list is open in a revealed sidebar and the pointer moves away over the page
- **THEN** the list closes and the sidebar conceals

#### Scenario: A folder's popover open
- **WHEN** a folder's popover shows beside a revealed sidebar and the pointer moves into it
- **THEN** the sidebar stays revealed

#### Scenario: The plus menu open
- **WHEN** the plus menu is open from a revealed sidebar and the pointer moves into it, over the page
- **THEN** the sidebar stays revealed

#### Scenario: The popover closes
- **WHEN** a popover open from a revealed sidebar closes and the pointer is over the page
- **THEN** the sidebar conceals

#### Scenario: A folder's popover goes
- **WHEN** the pointer leaves a folder's popover for the page, and the popover goes
- **THEN** the sidebar conceals

### Requirement: Download start animation
When a download starts from a tab of the window, a download glyph SHALL be thrown from the pointer and fall as under gravity, shrinking, through the downloads button while it's on screen, whose glyph SHALL dip to catch it, and on out of the window. A download starts once where its file is saved is decided: at once when saving to a folder, or when the user confirms the save dialog. Each download SHALL have its own flight.

#### Scenario: Download saved to a folder
- **WHEN** downloads are saved to a folder, the sidebar shows the downloads button, and the user clicks a link to a file
- **THEN** a download glyph appears at the pointer as the download starts and flies along a curved path through the downloads button, shrinking, and the button's glyph dips and comes back up as it lands

#### Scenario: Asking where to save
- **WHEN** each download asks where to save and the user clicks a link to a file
- **THEN** the save dialog shows and no glyph flies until the user confirms it, and then a glyph flies from where the pointer is to the downloads button

#### Scenario: Save dialog cancelled
- **WHEN** the user cancels the save dialog
- **THEN** no glyph flies

#### Scenario: Two downloads at once
- **WHEN** a second download starts while the first one's glyph is still flying
- **THEN** a second glyph flies, and the first one's flight carries on

### Requirement: Where the download animation starts and lands
The glyph SHALL start where the pointer is as the download starts, with the pointer inside the window or outside it, and SHALL be drawn inside the window only. While the downloads button isn't on screen, it SHALL land on the page ("Landing on the page while the sidebar is hidden").

#### Scenario: Save confirmed with the keyboard
- **WHEN** the user confirms the save dialog with Return while the pointer rests somewhere else in the window
- **THEN** the glyph starts where the pointer rests

#### Scenario: Pointer outside the window
- **WHEN** a download starts while the pointer is outside the window
- **THEN** the glyph's path starts at the pointer, and the glyph shows only once it is inside the window

### Requirement: When no download animation shows
Only the window whose tab started a download SHALL show the flight, and one that no tab started SHALL show none. A download SHALL fly once only, whichever window its tab is moved to afterwards. With Reduce Motion on, over a page in full screen, or for a download an address started, typed or opened from another app, none SHALL fly. The flight SHALL take no clicks, and SHALL NOT change the downloads button's progress, its mark for unseen downloads or the downloads list.

#### Scenario: Two windows of one profile
- **WHEN** a profile has two windows and a download starts from a tab of the first
- **THEN** the first window shows the flight and the second shows none, and both downloads buttons show the download's progress

#### Scenario: Tab moved to another window
- **WHEN** a download's glyph has flown in one window and its tab is then moved to another window while the download runs
- **THEN** no second glyph flies

#### Scenario: Download that no tab started
- **WHEN** a download starts that no tab of a window started, such as one an extension starts
- **THEN** no glyph flies, and the downloads button shows its progress

#### Scenario: Typed address
- **WHEN** the user types a file's address in the command bar and it downloads
- **THEN** no glyph flies, and the downloads button dips

#### Scenario: Page in full screen
- **WHEN** a page in full screen starts a download
- **THEN** no glyph flies and no button comes in over the page

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and a download starts
- **THEN** no glyph flies, the downloads button doesn't dip, and it shows the download's progress

#### Scenario: Clicking under the glyph
- **WHEN** the user clicks a link in the page while the glyph passes over it
- **THEN** the page takes the click

### Requirement: Downloads of the whole app
The downloads list SHALL show the same downloads in every window: this session's downloads of every Space and profile, and of open incognito and guest windows. Each row's actions SHALL work from any window.

#### Scenario: Download in another profile
- **WHEN** the user downloads a file in a Space using "Work", switches to a Space using another profile and opens the downloads list
- **THEN** the list shows that file, and clicking its row opens it

#### Scenario: Download in an incognito window
- **WHEN** a file is downloading in an incognito window and the user opens the downloads list in a regular window
- **THEN** the list shows that download, and its cancel button cancels it

#### Scenario: Regular download seen from an incognito window
- **WHEN** a file was downloaded in a regular window and the user opens the downloads list in an incognito window
- **THEN** the list shows that file
