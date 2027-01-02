# sidebar Specification

## Purpose
Defines the native window's sidebar: the browser controls it carries in place of Chromium's toolbar, the window's tab list, and how the sidebar is hidden, revealed and resized.

## Requirements

### Requirement: Navigation controls
The sidebar's top row SHALL hold, after the window controls, a button that hides the sidebar, then back, forward and reload. Back and forward SHALL be dimmed and inert when the active tab can't go that way. Reload SHALL become stop while the active tab loads. In a sidebar too narrow for it, the row SHALL hold back, forward and a menu offering reload (or stop) and Hide Sidebar. The toolbar SHALL take these buttons (but see `developer-mode`), and a split's pane headers back, forward and reload.

#### Scenario: Going back
- **WHEN** the user has followed a link in the active tab and clicks back
- **THEN** the tab returns to the previous page, and forward becomes available

#### Scenario: Loading
- **WHEN** the active tab starts loading a page
- **THEN** reload shows as stop until loading ends, and clicking it stops the load

#### Scenario: Narrow sidebar
- **WHEN** the toolbar is off and the user narrows the sidebar until the hide-sidebar button, back, forward and reload no longer fit after the window controls
- **THEN** the top row shows back, forward and a "More" menu with Reload and Hide Sidebar

#### Scenario: Toolbar shown
- **WHEN** the toolbar is shown, over a page that isn't in developer mode
- **THEN** the sidebar's top row shows only the window controls, and the hide-sidebar button, back, forward and reload are in the toolbar

#### Scenario: A split with the toolbar off
- **WHEN** the toolbar is off and the window shows a split
- **THEN** the sidebar's top row shows the window controls and the hide-sidebar button where they were, and back, forward and reload are in the pane headers

#### Scenario: A developer mode page with the toolbar on
- **WHEN** the toolbar is on, the sidebar is shown and the active tab shows `http://localhost:3000/`
- **THEN** the top row shows the hide-sidebar button, back, forward and reload after the window controls

### Requirement: Tooltips in Arc's wording
The sidebar's controls SHALL have Clair's own tooltips, but for the New Space form's (i) and icon button, in Arc's wording and with their shortcuts: "Hide sidebar" ("Show sidebar" while hidden, "Lock sidebar" while the hidden sidebar is revealed), "Go back", "Go forward", "Reload this page" or "Stop loading this page", "Copy URL", "Site Control Center", "Close tab" and "More options"; also the downloads button's, and a pinned extension's action title, or its name when that's empty.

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

### Requirement: Long tooltips
A tooltip's line wider than 280 points SHALL go on in more lines of that width, three at most, ending in "…" where there's more. An address SHALL have up to ten (`page-toolbar`).

#### Scenario: A long title
- **WHEN** the pointer rests on the row of a tab whose title is 500 characters long
- **THEN** the tooltip shows three lines of it, the last ending in "…", with "Double-click to rename" below

### Requirement: Icon controls
Every icon control in the sidebar, buttons and menus alike, SHALL highlight under the pointer, as in Arc, except while disabled, and SHALL dim while the window isn't key. A tab's speaker and close buttons SHALL keep their grey while the window isn't key, as their row looks the same then, and a pinned extension keeps its own icon. Each icon control SHALL have a VoiceOver label in its tooltip's words.

#### Scenario: Highlight
- **WHEN** the pointer rests on the downloads button, or on the back button while the tab can't go back
- **THEN** a rounded highlight shows behind the downloads button, and none behind the disabled back button

#### Scenario: Window in the background
- **WHEN** another window is key
- **THEN** the sidebar's icon controls dim, and a hovered tab's close button keeps its grey

### Requirement: A pressed icon button
While an icon button is pressed, its highlight SHALL shrink to 93 % of its size about its middle and its glyph SHALL turn to 92 % opacity, over 0.15 seconds, and back on release. The sidebar, copy and site-controls buttons and one with no highlight SHALL shrink whole instead, glyph included. With Reduce Motion on, a press SHALL show at once. A pinned extension's and the Site Control Center's tiles, pills and badges SHALL dim to three quarters instead.

#### Scenario: Press
- **WHEN** the user holds the mouse button down on a hovered tab's close button
- **THEN** the highlight behind the × shrinks a little and the × darkens, without the button turning fainter

#### Scenario: Letting go over an entry
- **WHEN** the user holds back until the history menu opens, moves the pointer onto an entry and lets go
- **THEN** the tab goes to that page

#### Scenario: Press dragged off
- **WHEN** the pointer leaves the button during a press
- **THEN** the button goes back to its resting look

### Requirement: A button while its menu or popover is open
A button that opens a menu SHALL open it on the press, so that one press, a move onto an item and a release choose it. While its menu or popover is open, an icon button SHALL look pressed, with its highlight, wherever the pointer is: a pull-down, back and forward with their history, the split button, the plus button and the site-controls button.

#### Scenario: Press, move and release
- **WHEN** the user presses the split button, moves onto Close This Tab while holding, and releases
- **THEN** the menu closes and the tab closes

#### Scenario: The site-controls button
- **WHEN** the Site Control Center is open and the pointer is in it
- **THEN** its button is still drawn pressed, with its highlight, until it closes

### Requirement: Glyphs that move with a press
While back or forward is pressed, its arrow SHALL move 2.8 points the way it points. While reload is pressed, its arrow SHALL turn a quarter clockwise about its circle; stop SHALL stay as it is. Each SHALL spring there and back, and SHALL go back when the press leaves the button. With Reduce Motion on, they SHALL move at once.

#### Scenario: Holding reload
- **WHEN** the user presses reload and lets go
- **THEN** its arrow turns a quarter clockwise while it's held and springs back as it's let go, wherever the button is: the sidebar, the toolbar, a pane's header or a Peek's toolbar

#### Scenario: Holding back
- **WHEN** the user presses the back button
- **THEN** its arrow moves a little to the left until the press ends

### Requirement: Tab titles and clicks in tooltips
A tooltip SHALL show a title in full as `tab-names` defines ("Titles in tooltips"). A click on a control, including the right click that opens a context menu, SHALL put its tooltip away until the pointer leaves the control.

#### Scenario: Context menu on a tab
- **WHEN** the user right-clicks a tab row and leaves its context menu open
- **THEN** no tooltip shows the tab's title

### Requirement: URL field
Below the top row, the sidebar SHALL show the active tab's host without a leading `www.`, or its full URL for pages without a host such as `chrome://` pages and files, with a search icon and "Search or Enter URL…" for a new tab page. Clicking the field SHALL open the command bar on the current URL, and its context menu SHALL offer Copy URL while there is a URL to copy. While the pointer is over the field, its background SHALL darken. While the toolbar shows, the field SHALL be its host instead.

#### Scenario: Web page
- **WHEN** the active tab shows `https://news.ycombinator.com/item?id=1`
- **THEN** the URL field reads `news.ycombinator.com`

#### Scenario: Host with www
- **WHEN** the active tab shows `https://www.apple.com/mac/`
- **THEN** the URL field reads `apple.com`

#### Scenario: Clicking the field
- **WHEN** the user clicks the URL field
- **THEN** the command bar opens with the tab's full URL selected

#### Scenario: Copying the URL
- **WHEN** the toolbar is off, the pointer is over the URL field and the user clicks its copy button
- **THEN** the tab's full URL is on the pasteboard, and Arc's "Copied Current URL" popup shows in the card's top-trailing corner

#### Scenario: Toolbar shown
- **WHEN** the toolbar is shown
- **THEN** the sidebar shows no URL field, and the toolbar shows the host

#### Scenario: A split with the toolbar off
- **WHEN** the toolbar is off and the window shows a split with "Docs" focused
- **THEN** the sidebar's URL field shows "Docs"'s host where it was, and each pane's header shows its own host

### Requirement: A URL field's text too long for it
A text longer than its room in the URL field SHALL fade out at its end over 16 points, gone 2 points before the field's buttons or the end of its room, with no ellipsis.

#### Scenario: A host too long for the field
- **WHEN** the sidebar is narrow, the active tab's host is longer than the field and the pointer comes over the sidebar
- **THEN** the host's start shows and its end fades out just before the copy button, with no "…"

### Requirement: Between an address and the empty URL field
When a page's address takes the placeholder's place in the URL field, or gives way to it, the text SHALL slide to its new place in 0.11 seconds, and the search icon SHALL fade in or out, at once with Reduce Motion on.

#### Scenario: From a page to a new tab page
- **WHEN** the user switches from a tab showing a page to one showing the new tab page
- **THEN** the search icon fades in as "Search or Enter URL…" slides to its place after it

### Requirement: URL field buttons
While the toolbar is off and the pointer is anywhere over the key window's sidebar, the URL field's trailing end SHALL show a copy button and the site-controls button, fading in and out. While a hidden sidebar is revealed, they SHALL show for as long as it's out, wherever the pointer is. While the toolbar shows, its buttons SHALL always show (`page-toolbar`). In a window with no tab, the URL field SHALL show neither button.

#### Scenario: Pointer over the tab list
- **WHEN** the toolbar is off and the pointer moves over the tab list of the key window
- **THEN** the URL field shows its copy and site-controls buttons

#### Scenario: Revealed sidebar
- **WHEN** the toolbar is off and the user reveals the hidden sidebar from the window's edge, without moving the pointer over it
- **THEN** the URL field shows its copy and site-controls buttons until the sidebar hides again

#### Scenario: No tab
- **WHEN** the toolbar is off, the window shows no tab, and the pointer moves over the sidebar
- **THEN** the URL field shows no copy button and no site-controls button

### Requirement: A checkmark for a copied URL
A click on the button that copies the URL, in the URL field or in the toolbar, SHALL turn its link into a checkmark that draws itself in, stays until about 1.1 seconds after the click and undraws, and the link SHALL spring back. Copy URL from a menu or the keyboard SHALL leave the link as it is. With Reduce Motion on, the checkmark SHALL take the link's place at once, for as long.

#### Scenario: Clicking the link
- **WHEN** the user clicks the copy button in the URL field
- **THEN** the "Copied Current URL" popup shows, and the link turns into a checkmark for about a second and back

#### Scenario: Copying with the keyboard
- **WHEN** the toolbar shows and the user presses Shift+Cmd+C
- **THEN** the "Copied Current URL" popup shows, and the toolbar's link icon doesn't change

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
- **THEN** the URL field shows no screen-sharing indicator, and the tab's row shows a yellow ring

#### Scenario: Opening site controls
- **WHEN** the user rests the pointer on the URL field of an HTTPS page and clicks the site-controls button
- **THEN** the Site Control Center opens attached to the button

#### Scenario: Opening site controls on the new tab page
- **WHEN** the active tab is the new tab page and the user rests the pointer on the URL field
- **THEN** the site-controls button shows, and clicking it opens the Site Control Center

### Requirement: Extension actions
The sidebar SHALL show the actions of extensions the user has pinned as tiles with their icons and badges, in a row of their own below the URL field at every sidebar width, while the toolbar is off. Clicking an action SHALL run it as Chromium's toolbar would, opening its popup window beside the tile, as `extensions` defines. An action that's off for the active tab SHALL be dimmed and SHALL NOT run when clicked. The row SHALL show only while some extension is pinned.

#### Scenario: Icon size
- **WHEN** an extension is pinned and the toolbar is off
- **THEN** its tile in the sidebar is 28 points tall and draws the extension's icon at 16 points, as in Arc

#### Scenario: Pinned extension with a popup
- **WHEN** the user clicks a pinned extension's tile and its action has a popup
- **THEN** the popup window opens beside that tile and is interactive

#### Scenario: Pinned extension that's off for the tab
- **WHEN** a pinned extension's action is off for the active tab and the user clicks its tile
- **THEN** the tile stays dimmed and the action doesn't run, and right-clicking the tile still shows the extension's menu

#### Scenario: Badge text
- **WHEN** an extension sets its action's badge text to "3"
- **THEN** its tile in the sidebar shows a "3" badge

#### Scenario: Badge with the default colours
- **WHEN** an extension sets badge text without setting its colours
- **THEN** the badge shows black text on white in Light Mode, and white text on near-black in Dark Mode

#### Scenario: Badge colours set by the extension
- **WHEN** an extension sets its badge's background with `chrome.action.setBadgeBackgroundColor` and its text colour with `chrome.action.setBadgeTextColor`
- **THEN** the badge uses both colours, and without a text colour it uses black or white, whichever contrasts more with the background

#### Scenario: Extension without a pin
- **WHEN** the user opens the Site Control Center and chooses an unpinned extension
- **THEN** its action runs, and its popup window opens beside the site-controls button

#### Scenario: Nothing pinned
- **WHEN** extensions are installed and none of them is pinned
- **THEN** the sidebar shows no row for them

#### Scenario: Newly installed extension
- **WHEN** the user installs an extension with an action
- **THEN** its tile appears among the pinned actions, and the row shows if it was hidden

#### Scenario: Toolbar shown
- **WHEN** the toolbar is shown and an extension is pinned
- **THEN** the sidebar shows no row for it, and its tile is in the toolbar

### Requirement: Downloads indicator
The sidebar SHALL always show a downloads button in its footer. It SHALL mark downloads that finished or failed and that the user hasn't looked at. Resting the pointer on it SHALL show the downloads list. Its tooltip SHALL say what a click does, "Show latest download in Finder", or "Open downloads folder" with no download to show, and SHALL NOT cover the list.

#### Scenario: Pointer on the button
- **WHEN** the pointer rests on the downloads button after a file was downloaded
- **THEN** the list opens above the button and the tooltip, "Show latest download in Finder", shows below the list

### Requirement: Clicking the downloads button
Clicking the downloads button SHALL show the newest finished download whose file is still there selected in Finder, of every profile's downloads, wherever the file is now, after a relaunch too. With none, a click SHALL open the profile's download folder, or the user's Downloads folder when the profile asks where to save each file.

#### Scenario: Latest download
- **WHEN** the user downloads a file, moves it to another folder on the same volume and clicks the downloads button
- **THEN** Finder shows that folder with the file selected

#### Scenario: Latest download after a relaunch
- **WHEN** the user downloads a file, quits Clair, opens it again and clicks the downloads button
- **THEN** Finder shows the file selected

#### Scenario: Latest file deleted
- **WHEN** the user downloads two files, moves the later one to the Trash and clicks the downloads button
- **THEN** Finder shows the earlier one selected

#### Scenario: Every file deleted
- **WHEN** every downloaded file is in the Trash and the user clicks the downloads button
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
The downloads list SHALL open once the pointer has rested on the downloads button for 0.125 seconds, or at once while the button shows progress or marks a download. It SHALL close 0.07 seconds after the pointer leaves the button and the list, or 0.5 seconds while the pointer is in the rest of the footer. With nothing to list, it SHALL open with a message. VoiceOver SHALL offer an action on the button that opens and closes the list.

#### Scenario: Pointer rests on the button
- **WHEN** a file was downloaded and the pointer rests on the downloads button
- **THEN** the list shows the file, and the button stops marking unseen downloads

#### Scenario: From the button to the list
- **WHEN** the list is open and the pointer moves from the button up to a row
- **THEN** the list stays open, until the pointer leaves it for the page or the tabs

#### Scenario: No downloads yet
- **WHEN** nothing has been downloaded in this session, in any window, and the pointer rests on the downloads button
- **THEN** the list opens with "No recent downloads" just above the footer

### Requirement: Downloads list with nothing to list
With no downloads from this session, or only finished ones whose files are gone, the downloads list SHALL show "No recent downloads" in place of its rows, where the lowest row would be. It SHALL open, close and clear what's behind it as it does with rows. An open list whose last download goes SHALL show the message and stay open.

#### Scenario: Every file gone
- **WHEN** the file of every download is in the Trash and the pointer rests on the downloads button
- **THEN** the list opens with "No recent downloads", and the button stops marking unseen downloads

#### Scenario: A download starts meanwhile
- **WHEN** the list says "No recent downloads" and a download starts
- **THEN** the download's row takes the message's place

#### Scenario: The last download goes
- **WHEN** the list shows one download and the user chooses Remove from List in its menu
- **THEN** the list says "No recent downloads" until the pointer leaves it

### Requirement: Room above the downloads list
While the downloads list is open, the 24 points above its top row SHALL count as the list for when it closes. A click there SHALL go to what's under it.

#### Scenario: Just past the top row
- **WHEN** the list is open and the pointer rests 20 points above its top row
- **THEN** the list stays open, and it closes once the pointer goes 30 points above the row

### Requirement: Rows of the downloads list
A finished download's row SHALL show a picture of its file, its name and how long ago it finished, kept up to date while the list is open. A click on it SHALL open the file, a drag SHALL take the file out of the window, and its button SHALL show the file in Finder. The row under the pointer SHALL have a fill, and its button one of its own only while the pointer is on the button.

#### Scenario: Opening a finished download
- **WHEN** the user clicks a finished download in the list
- **THEN** the file opens in its default app

#### Scenario: Dragging a file out
- **WHEN** the user drags a finished download's row to a Finder window
- **THEN** the row's image follows the pointer, the list stays open meanwhile, and the file is copied to that window's folder

### Requirement: Menu of a finished download
A finished download's row SHALL have a context menu with Open, Copy and Show in Finder, then Remove from List and Move to Trash. Open and Copy SHALL name the file's kind, the first that fits of Image, Disk Image, PDF, Movie, Audio, Zip Archive and Archive, or else its extension, or "File" without one. Copy SHALL put the file itself on the pasteboard. The list SHALL stay open while a row's menu is.

#### Scenario: Copying a file
- **WHEN** the user right-clicks the row of "notes.txt", chooses "Copy txt" and pastes in a Finder window
- **THEN** a copy of the file is in that window's folder

#### Scenario: Names of the kinds
- **WHEN** the user right-clicks the rows of "photo.png", "Installer.dmg" and "LICENSE"
- **THEN** their menus start with "Open Image", "Open Disk Image" and "Open File"

#### Scenario: Pointer on the menu
- **WHEN** the user right-clicks a row and moves the pointer out of the sidebar along the menu
- **THEN** the list stays open until the menu closes

### Requirement: Taking a download off the list
Remove from List SHALL take the download off the list, in every window, and out of the download history, and SHALL leave a downloaded file where it is. Move to Trash SHALL move the file to the Trash, from where Finder can put it back, and its row SHALL leave the list.

#### Scenario: Removing a finished download
- **WHEN** the user chooses Remove from List in a finished download's menu
- **THEN** the row leaves the list, and the file is still in its folder

#### Scenario: Moving a file to the Trash
- **WHEN** the user chooses Move to Trash in a finished download's menu, and later puts the file back in Finder
- **THEN** the row leaves the list, and is back the next time the list opens

### Requirement: Menus of unfinished downloads
A running or paused download's row SHALL have a context menu with Show in Finder, once its partial file exists, then Cancel Download. A failed or cancelled one's SHALL offer Remove from List. VoiceOver SHALL offer what each row's menu does as the row's actions, and Retry for a failed download that can go on.

#### Scenario: Running download's menu
- **WHEN** the user right-clicks the row of a running download and chooses Show in Finder
- **THEN** Finder shows the partial file selected, and the download goes on

#### Scenario: Failed download's menu
- **WHEN** a download failed and the user chooses Remove from List in its row's menu
- **THEN** the row leaves the list

### Requirement: Rows of unfinished downloads
A running download's row SHALL show its progress in place of a picture, an empty ring while the size isn't known, and, for a known size, the amount downloaded, the size and the time left; its button SHALL cancel it. A failed one that can go on SHALL have a button that resumes it.

#### Scenario: Running download
- **WHEN** a 24 MB file is downloading with 4.7 MB of it here and 12 seconds left
- **THEN** its row says "4.7/24.0 MB · 12s", and the button at its end cancels it

### Requirement: Downloads that don't finish
A download that ends in any way but by finishing SHALL stay in the downloads list, with its name and, under it, why it ended. Its name SHALL be the one its address gives when it never got a file's. One that failed, was blocked, or was cancelled by anything but the user SHALL say so in a few words, Chromium's own where they fit a row, and "Failed" only when nothing more is known. "Cancelled" alone SHALL mean that the user cancelled it.

#### Scenario: Disk full
- **WHEN** the disk fills up while a file downloads
- **THEN** its row shows the file's name over "Disk full"

#### Scenario: File missing on the website
- **WHEN** the user downloads "report.zip" from a link, the website doesn't have it and answers with an error page
- **THEN** the downloads button is marked, and the list has "report.zip" over "File not available"

#### Scenario: Connection lost
- **WHEN** the Mac goes offline while a file downloads
- **THEN** its row says "No connection", with a button that goes on with the download

#### Scenario: File downloaded onto itself
- **WHEN** the user drags "photos.zip" from the profile's download folder into the window, which would save it over itself
- **THEN** the list has "photos.zip" over "Already downloaded", and the file is untouched

#### Scenario: Cancelled by an extension
- **WHEN** an extension cancels a download that's running
- **THEN** its row says "Cancelled by an extension", and the downloads button is marked

#### Scenario: Cancelled by the user
- **WHEN** the user cancels a download from its row
- **THEN** its row says "Cancelled", and the downloads button isn't marked

### Requirement: Downloads over an insecure connection
A file that comes over plain HTTP, or from a page that did, SHALL download as any other: Clair SHALL NOT warn about it, hold it until the user keeps it, or cancel it. macOS's quarantine mark SHALL be on it as on any other download, so that macOS checks a downloaded app as it's opened.

#### Scenario: App over HTTP
- **WHEN** the user downloads a disk image over plain HTTP
- **THEN** it downloads with no question, and is marked as downloaded from the internet

### Requirement: Downloaded files are followed
Clair SHALL follow a downloaded file that's moved or renamed on its volume, after a relaunch too: its row SHALL show its present name, and opening it, showing it in Finder and dragging it SHALL use the file where it is. What Clair keeps to follow a file SHALL be the profile's own, SHALL NOT be saved for an incognito or guest window's downloads, and SHALL go when the download leaves Chromium's download history.

#### Scenario: File renamed
- **WHEN** the user renames a downloaded file in Finder and opens the downloads list
- **THEN** the row shows the new name, and clicking it opens the file

#### Scenario: Another download at the old path
- **WHEN** the user downloads "report.pdf", moves it to another folder, downloads another "report.pdf" and opens the downloads list
- **THEN** each row opens its own file, the older one also once the later one was removed from the list

#### Scenario: File edited in place
- **WHEN** the user edits a downloaded file where it is, in an app that saves by putting a new file in its place, and opens the downloads list
- **THEN** its row is still there and opens the file

#### Scenario: History cleared
- **WHEN** the user clears the profile's download history and clicks the downloads button
- **THEN** Finder opens the profile's download folder

### Requirement: Downloaded files that are gone
The downloads list SHALL leave out a finished download whose file was deleted or is in the Trash, and older downloads SHALL take the free rows. It SHALL look for the files each time it opens. The download SHALL stay in the download history. A file that goes while the list is open SHALL leave it once the user acts on its row, and nothing else SHALL happen.

#### Scenario: File in the Trash
- **WHEN** five files were downloaded, the user moves the newest to the Trash and opens the downloads list
- **THEN** it shows the other four

#### Scenario: File put back
- **WHEN** the user then puts the file back and opens the list again
- **THEN** the file is the lowest row

#### Scenario: Every file gone
- **WHEN** the file of every download was deleted and the pointer rests on the downloads button
- **THEN** no list opens, and the button stops marking unseen downloads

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

### Requirement: Tip on the downloads button
The first time a download lands on the downloads button, a tip on the button SHALL say that pointing at it shows the downloads and clicking it shows the latest one in Finder. It SHALL show once, SHALL leave the keyboard where it was, and SHALL close with its close button or as the downloads list opens.

#### Scenario: First download
- **WHEN** a download starts for the first time and its glyph lands on the downloads button
- **THEN** the tip shows, and what the user types still goes to the page

#### Scenario: Next downloads
- **WHEN** another download starts, in this launch or a later one
- **THEN** no tip shows

### Requirement: Sidebar footer
The sidebar SHALL end in a footer, as in Arc, however short the tab list is: the downloads button leading, the Space switcher in the middle and a plus button trailing. The switcher SHALL show one item per Space, the current one darker, and SHALL be absent with one Space and in incognito, guest and blank windows. The plus button SHALL open the plus menu, and SHALL show no tooltip, as Arc's.

#### Scenario: Plus menu
- **WHEN** the user clicks the footer's plus button
- **THEN** a popover shows New Space, New Folder, New Split with ⌃⇧= and New Tab with ⌘T, and choosing New Tab opens the command bar for a new tab

#### Scenario: No tooltip on the plus button
- **WHEN** the pointer rests on the footer's plus button
- **THEN** no tooltip shows

#### Scenario: Line above the footer
- **WHEN** the window has more tabs than the list can show, and the list is at its start
- **THEN** a line shows between the list and the footer, and it goes once tabs are closed until the rest fit

#### Scenario: Switcher with two Spaces
- **WHEN** there are two Spaces and the window shows the first
- **THEN** the footer shows two items between the downloads button and the plus, the first darker

#### Scenario: One Space
- **WHEN** there is one Space
- **THEN** the footer shows no switcher

### Requirement: Tab list
Below the pinned section, the sidebar SHALL show a "New Tab" row and then every Today tab of the Space the window shows, from every window, in the Space's tab order, with its favicon and title. The active tab SHALL be highlighted, the same whether or not the window is key. A tab that plays sound or is muted SHALL show a speaker between its favicon and title, as in Arc, that mutes or unmutes it, with the tooltip "Mute this tab" or "Unmute this tab". It SHALL scroll when it doesn't fit.

#### Scenario: Selecting a tab
- **WHEN** the user clicks a tab row
- **THEN** that tab becomes active and its row is highlighted

#### Scenario: Muting a tab
- **WHEN** a tab plays sound and the user clicks its speaker
- **THEN** the tab is muted and its speaker shows as muted

#### Scenario: Many tabs
- **WHEN** the window has more tabs than the sidebar can show
- **THEN** the tab list scrolls, and the top row, URL field and footer stay in place

#### Scenario: Another Space's tabs
- **WHEN** "Home" has two tabs and "Work" has three, and the window shows "Work"
- **THEN** the list shows the three tabs of "Work" and none of "Home"

#### Scenario: A tab opened in another window
- **WHEN** two windows show "Home" and a tab is opened in the first
- **THEN** the second window's list shows it too

### Requirement: The speaker's change
As a tab's speaker changes between muted and not, the old glyph SHALL shrink and fade out while the new one grows and fades in, in 0.15 seconds. With Reduce Motion on, it SHALL change at once.

#### Scenario: Muting a tab
- **WHEN** a tab plays sound and the user clicks its speaker
- **THEN** the speaker with waves shrinks and fades out as the crossed-out one grows in its place

### Requirement: "New Tab" while a new tab opens
While the command bar is open for a new tab, the "New Tab" row SHALL be drawn as the active tab's: its fill, its shadow in Light Mode, and its plus and label in the titles' colour. The active tab's row, pinned or in Today, a split's included, or the open favorite's tile, SHALL then be drawn as one that isn't active, so that only "New Tab" is lit. VoiceOver SHALL still read it as selected.

#### Scenario: Opening the command bar
- **WHEN** the window shows "News" and the user presses Cmd+T
- **THEN** "New Tab" is drawn as the active row, and the row of "News" has no fill

#### Scenario: A favorite is open
- **WHEN** the window shows the favorite "Mail" and the user presses Cmd+T
- **THEN** the tile of "Mail" looks as the other favorites' do, without its ring

#### Scenario: Closing it
- **WHEN** the window shows "News" and the user closes the command bar with Esc
- **THEN** the row of "News" is highlighted again, and "New Tab" isn't

#### Scenario: The current URL
- **WHEN** the window shows "News" and the user presses Cmd+L
- **THEN** the row of "News" stays highlighted, and "New Tab" isn't

### Requirement: Lines at the tab list's edges
A line 1 point thick SHALL show across the top or the bottom edge of the tab list only while rows are hidden past that edge, in black at 5 % in Light Mode and white at 7 % in Dark Mode. It SHALL fade in and out over 0.25 seconds, and with Reduce Motion on change at once. The bottom edge is where the list ends: above the footer, the update banner or the media player's cards.

#### Scenario: More tabs than fit
- **WHEN** the list has more rows than it can show and is scrolled to its start
- **THEN** a line shows at its bottom edge, and none at its top

#### Scenario: Scrolled partway
- **WHEN** the user scrolls the list so that rows are hidden above and below
- **THEN** a line shows at both edges

#### Scenario: Scrolled to the end
- **WHEN** the user scrolls the list to its last row
- **THEN** the bottom line fades out, and the top one stays

#### Scenario: Every tab fits
- **WHEN** tabs are closed until the rest fit
- **THEN** neither line shows

### Requirement: A row's favicon
The favicon on a tab's row, in a split's chip, in a folder's popover and in a Peek's badge on a row SHALL have rounded corners, 3.5 points of its 16. One that is only a black or a white shape, and would be lost on the sidebar, black in Dark Mode or white in Light Mode, SHALL be drawn in white at 92 % in Dark Mode and in black at 85 % in Light Mode.

#### Scenario: A black favicon in Dark Mode
- **WHEN** the Mac is in Dark Mode and a tab's favicon is a black shape on nothing
- **THEN** its row shows the shape in white

#### Scenario: A favicon with colours
- **WHEN** a tab's favicon is a dark square with a red letter
- **THEN** its row shows it in its own colours, with rounded corners

### Requirement: A row without a favicon
The row of a tab whose page has no favicon SHALL show a rounded square in the favicon's place, as in Arc: 14 points across with 3-point corners, in the middle of the favicon's 16 points, in the title's colour at 18 % of its opacity in Light Mode and 28 % in Dark Mode. This SHALL apply to Today tabs, pinned tabs, tabs in folders and each tab of a split's row. While such a page loads, the row SHALL show a spinner instead.

#### Scenario: A page without a favicon
- **WHEN** a tab's page has loaded and has no favicon
- **THEN** its row shows the square where a favicon would be, and its title starts where the other rows' titles do

#### Scenario: The favicon arrives
- **WHEN** a row shows the square and its page's favicon arrives
- **THEN** the favicon takes the square's place, and the title doesn't move

### Requirement: New tabs at the top
Every new tab SHALL be inserted at the top of the tab list, directly under the "New Tab" row, whether it comes from Cmd+T, the "New Tab" row, the command bar, or an extension or page that doesn't ask for a position, except a link opened in a new tab ("Links opened in the background", "Links opened in a new foreground tab"). Whether a new tab becomes active SHALL follow Chromium. Tabs that come back through session restore or Reopen Closed Tab SHALL return to their previous positions.

#### Scenario: Command bar tab
- **WHEN** the user opens a URL from the command bar with Cmd+T
- **THEN** the new tab is first in the list and active

### Requirement: Links opened in the background
A link opened in the background, as with Cmd-click, a middle click or Open Link in New Tab, SHALL stay in the background, below the tab it came from and after the rows that directly follow that tab and came from it, or from one of those, as in Arc. A tab, its Peek and its split are one row. From a tab not in the list, as a pinned tab or a favorite, it SHALL go at the top of the list, after the rows there that came from that tab.

#### Scenario: Two links in a row
- **WHEN** the user Cmd-clicks one link and then another in the third tab of five
- **THEN** the two new tabs follow the third tab, in the order they were clicked, and the third tab stays active

#### Scenario: Links from a tab opened in the background
- **WHEN** tab "Root" opened "A" and then "B" in the background, and the user Cmd-clicks a link in "A"
- **THEN** the new tab is between "A" and "B"

#### Scenario: Another link from the first tab
- **WHEN** "Root" is followed by "A", the tab "A1" opened from "A", and "B", all opened in the background, and the user Cmd-clicks another link in "Root"
- **THEN** the new tab follows "B"

#### Scenario: A tab moved away from what it opened
- **WHEN** the user drags "Root" below its tabs, or drags an unrelated tab between "Root" and them, and Cmd-clicks a link in "Root"
- **THEN** the new tab directly follows "Root"

#### Scenario: A link from a pinned tab
- **WHEN** the user Cmd-clicks one link and then another in a pinned tab
- **THEN** the two new tabs are at the top of the tab list, in the order they were clicked

### Requirement: Links opened in a new foreground tab
A link opened in a new active tab, as a `target="_blank"` link or Cmd+Shift-click, SHALL be inserted directly below the row of the tab it was clicked in, before the rows that came from that tab, as Chromium places it, and SHALL count as having come from that tab ("Links opened in the background"). A tab, its Peek and its split are one row. From a tab not in the list, as a pinned tab or a favorite, it SHALL go at the top of the list.

#### Scenario: A link with a target
- **WHEN** the user clicks a `target="_blank"` link in the third tab of five
- **THEN** the new tab is fourth in the list, directly below the third, and active

#### Scenario: Before the tabs opened in the background
- **WHEN** tab "Root" opened "A" in the background, and the user clicks a `target="_blank"` link to "B" in "Root"
- **THEN** the list reads "Root", "B", "A"

#### Scenario: Another link from the first tab
- **WHEN** "Root" is followed by "B", opened from it in the foreground, and "A", opened from it in the background, and the user Cmd-clicks a link in "Root"
- **THEN** the new tab follows "A"

#### Scenario: A link with a target from a pinned tab
- **WHEN** the user clicks a `target="_blank"` link in a pinned tab
- **THEN** the new tab is at the top of the tab list, and active

### Requirement: Closing, reordering and tab menu
Hovering a Today tab's row SHALL show a close button, as large as Arc's, which highlights under the pointer. Clicking it, or middle-clicking the row, SHALL close the tab. Tabs SHALL be reorderable by dragging, and draggable between Today, the pinned section and favorites. A row's context menu SHALL offer the items of its kind (Today tab menu, `pinned-tabs`, `favorites`), and opening it SHALL draw no selection ring around the row.

#### Scenario: Reordering
- **WHEN** the user drags the third tab above the first
- **THEN** it becomes the first tab, and Cmd+1 selects it

#### Scenario: Close Tabs Below
- **WHEN** the user chooses Close Tabs Below on the second of five tabs
- **THEN** the third to fifth tabs close, each with its usual leave-page confirmation

### Requirement: Hiding the sidebar
Cmd+S, the sidebar button and View > Hide Sidebar SHALL hide the sidebar with the system's animation for a collapsing pane, the page resizing with it as it moves, and the card SHALL grow to fill the window, keeping a margin of about 10 points on every edge in a window, as in Arc. Hiding SHALL also hide the window controls. The same commands SHALL show it again, and the View menu item SHALL read "Show Sidebar" while it is hidden. File > Save Page As… SHALL move to Shift+Cmd+S, as in Arc.

#### Scenario: Hiding and showing
- **WHEN** the user presses Cmd+S twice
- **THEN** the sidebar animates out and the card grows towards the leading edge with its other margins unchanged, then the sidebar animates back and the card returns to its inset

#### Scenario: Save Page As on Shift+Cmd+S
- **WHEN** the user presses Cmd+S with a page focused, and then Shift+Cmd+S
- **THEN** Cmd+S hides the sidebar without opening a save panel, and Shift+Cmd+S opens the save panel for the page

### Requirement: Revealing the hidden sidebar
While the sidebar is hidden, the pointer resting for about 60 ms, without a move, in the edge strip, the key window's first 6 points from its leading edge, SHALL slide the sidebar in as a floating overlay above the page, without resizing the page; one that leaves sooner SHALL NOT. Once the pointer is 75 points past the overlay, it SHALL slide back out. Showing the sidebar while it's revealed SHALL dock it where it is, with only the card moving to make room.

#### Scenario: Hover reveal
- **WHEN** the sidebar is hidden and the pointer reaches the window's leading edge
- **THEN** the sidebar slides in over the page, the page keeps its size, and moving the pointer well off the overlay hides it again

#### Scenario: Straying onto the page
- **WHEN** the sidebar is revealed and the pointer moves onto the page, less than 75 points past the sidebar's trailing edge
- **THEN** the sidebar stays, however long the pointer rests there; in Arc, a sidebar that ends 211 points from the window's edge stays at 285.5 points and hides at 286, the one width measured

#### Scenario: Pushing against the screen's edge
- **WHEN** the sidebar is hidden, the window's leading edge is the screen's, and the pointer keeps moving along it or pushing against it
- **THEN** the sidebar isn't revealed until the pointer rests there, so it doesn't show by accident

#### Scenario: Passing through
- **WHEN** the sidebar is hidden and the pointer crosses the edge strip without resting in it, or is thrown out past the area beside the window, or passes inwards over the edge onto the page
- **THEN** the sidebar isn't revealed

#### Scenario: Showing a revealed sidebar
- **WHEN** the sidebar is revealed over the page and the user presses Cmd+S
- **THEN** the sidebar stays where it is and becomes the docked sidebar, and the card narrows to make room

### Requirement: Overshooting the window's edge
The area outside the key window's leading edge, as tall as the window, SHALL count as the edge strip, as in Arc: 50 points wide, or 250 while the pointer was last in the window or is in that area, so a pointer that overshoots the strip still reveals the sidebar, which stays while the pointer is there. There it SHALL reveal once the pointer rests, or, if it keeps moving, a set time after it crossed the edge. Only pointer moves count, not drags.

#### Scenario: Overshooting the strip
- **WHEN** the sidebar is hidden and the pointer leaves the window through its leading edge and comes to rest up to 250 points beyond it, level with the window
- **THEN** the sidebar is revealed and stays revealed while the pointer rests there

#### Scenario: Too far out
- **WHEN** the pointer leaves the window through its leading edge and comes to rest 260 points or more beyond it, or higher or lower than the window
- **THEN** the sidebar isn't revealed, or hides if it was

#### Scenario: Arriving from elsewhere
- **WHEN** the pointer reaches the area beside the window's leading edge without crossing the window
- **THEN** the sidebar is revealed if the pointer comes to rest within 50 points of the edge, and not if it comes to rest 100 points away

#### Scenario: Dragging past the edge
- **WHEN** the sidebar is hidden and the user drags past the window's leading edge, as when selecting text
- **THEN** the sidebar isn't revealed

### Requirement: The hidden sidebar's timing, as measured in Arc
The hidden sidebar SHALL show and hide when Arc's does, within about a frame at 60 Hz, as a person sees it: timed to the first frame that shows it, which includes the app's own drawing. The scenarios give Arc's medians, measured in Arc 1.174.1 on macOS 27.3 on 2026-12-16 ("Measuring the hidden sidebar's timing").

#### Scenario: Arriving and resting
- **WHEN** the pointer reaches the edge strip, or crosses the edge, and stops
- **THEN** the sidebar's first frame shows about 150 ms after the pointer's last move; beside the window, a move that goes nowhere doesn't count

#### Scenario: Moving on beside the window
- **WHEN** the pointer crosses the window's leading edge and keeps moving in the area beside the window, at any speed
- **THEN** the sidebar's first frame shows about 228 ms after the crossing, or about 150 ms after the last move if that comes first: in Arc, 171, 200, 219 and 228 ms after it for moves that go on for 24, 48, 72 and 96 ms, and 223 to 229 ms for any longer, at 125, 375 and 875 points a second

#### Scenario: Thrown past the area
- **WHEN** the pointer crosses the edge and goes more than 250 points beyond it before the sidebar would be revealed
- **THEN** the sidebar isn't revealed: in Arc, 875 points a second reveals it and 1750 doesn't; where between them it stops wasn't measured

#### Scenario: The edge strip's width
- **WHEN** the pointer rests in the window near its leading edge
- **THEN** the sidebar is revealed up to and including 6 points from the edge, and not beyond: in Arc, 5.9 points reveals and 6 just doesn't

#### Scenario: Passing inwards
- **WHEN** the pointer comes from beside the window and crosses the edge onto the page without stopping
- **THEN** the sidebar isn't revealed

#### Scenario: Moving on in the edge strip
- **WHEN** the pointer arrives in the edge strip and keeps moving there, or pushing against the screen's edge
- **THEN** the sidebar's first frame shows about 155 ms after its last move, however long that takes, and a move that goes nowhere counts: in Arc, 202, 257, 359 and 583 ms after it arrived for moves that go on for 48, 96, 200 and 400 ms

#### Scenario: Hiding
- **WHEN** the sidebar is revealed and the pointer goes 75 points past its trailing edge onto the page, or more than 250 points beyond the window's edge
- **THEN** the sidebar is visibly on its way out about 50 ms later, half gone about 70 ms after the pointer left, and gone about 130 ms after

#### Scenario: Sliding in
- **WHEN** the sidebar slides in
- **THEN** it's fastest at first, like a quadratic ease-out over 120 ms: in Arc, 20%, 45%, 66%, 81%, 91% and 97% of it shows in its first six frames at 60 Hz, and half of it about 160 ms after the pointer arrived

### Requirement: The hidden sidebar's settings
Clair SHALL use the values below, which give Arc's timing together with the time Clair takes to draw: its first frame shows about 90 ms after it decides to reveal the sidebar, where Arc's shows about 35 ms after, so Clair's waits are shorter than Arc's. Should Clair's drawing get faster or slower, the waits SHALL change by as much, so that the timing as measured in Arc still holds.

#### Scenario: Waits
- **WHEN** the pointer moves where it can reveal the sidebar, or leaves a revealed one
- **THEN** the sidebar is revealed 60 ms after the last move in the edge strip; beside the window, 55 ms after the last move or 130 ms after the pointer arrived there, whichever comes first; and it hides with no wait

#### Scenario: What restarts a wait
- **WHEN** a wait is under way
- **THEN** every move in the edge strip restarts it, but beside the window only one that changes the pointer's place; the window laying out never does; crossing the window's edge, either way, starts a new one; and leaving for the page, or going past the area beside the window, cancels it

#### Scenario: Distances
- **WHEN** the pointer's place decides whether the sidebar is revealed or stays
- **THEN** the edge strip is 6 points wide, its far edge included; the area beside the window is 50 points wide for a pointer from elsewhere and 250 for one from the window, where Arc stops somewhere between 250 and 260; and a revealed sidebar stays up to 75 points past its trailing edge, and 8 past its others

#### Scenario: Slides
- **WHEN** the sidebar slides in or out
- **THEN** it slides in over 120 ms on the cubic Bézier curve (0.25, 0.46, 0.45, 0.94) and out over 150 ms on the system's ease-out, between 5 points inside the window's edge and 30 points beyond it, its shadow included, and doesn't animate with Reduce Motion on

#### Scenario: An open popover
- **WHEN** the pointer leaves a revealed sidebar while a popover opened from it shows
- **THEN** the sidebar stays until the popover closes, and then hides if the pointer isn't where it would stay

### Requirement: Measuring the hidden sidebar's timing
Whoever changes the hidden sidebar's timing SHALL measure it as Arc's was, so the numbers compare, with `tests/probe/tools/reveal.swift` or another tool that does the same.

#### Scenario: Timing a reveal
- **WHEN** a reveal or a hide is timed
- **THEN** the window is key and its page still; the tool posts real mouse moves at the HID level (`CGEvent`, `.cghidEventTap`), which Arc takes as a hand's; it captures the window's leading 320 points with ScreenCaptureKit, without the pointer; the time runs from the posting of a move to the display time of the first frame that differs from the page at rest, on the same clock; and it takes the median of 6 to 20 trials begun at random moments, since a 60 Hz frame is up to 17 ms late

#### Scenario: Paths to time
- **WHEN** choosing the pointer's paths
- **THEN** they include ones that cross the edge and keep moving, a move every 8 ms, besides ones that stop: a hand rarely stops at the edge, and paths that all ended at rest once hid that Clair never revealed the sidebar for a moving pointer

#### Scenario: Between trials
- **WHEN** a trial ends
- **THEN** the pointer goes back to the page across the sidebar and rests there for about a second, so the next one starts with the sidebar hidden

#### Scenario: A screen recording as a check
- **WHEN** the timing is read from a recording of a hand's moves instead
- **THEN** it comes out later, about 200 ms from the crossing to the first frame in Arc for a pointer that keeps moving, whatever its speed, so recordings compare only with recordings

### Requirement: Moving the window from the sidebar
Dragging the sidebar's empty areas, docked or revealed, SHALL move the window, as in Arc. Controls, tab rows and dragging tabs to reorder them SHALL work as before.

#### Scenario: Dragging below the tabs
- **WHEN** the user drags from the empty space below the last tab
- **THEN** the window moves with the pointer

### Requirement: Resizing the sidebar
The user SHALL be able to resize the sidebar by dragging its trailing edge, between Arc's limits of 164 and 500 points. A double-click on the edge SHALL set the sidebar to its default width, 228 points, as in Arc, unless the window is too narrow to leave the page its minimum. New windows SHALL open with the most recently chosen width and hidden state.

#### Scenario: Narrowest sidebar
- **WHEN** the user drags the sidebar's edge as far left as it goes
- **THEN** the sidebar stops at 164 points wide

#### Scenario: Wider sidebar
- **WHEN** the user drags the sidebar's edge to make it wider and opens a new window
- **THEN** the new window's sidebar has the wider width

#### Scenario: Double-click resets the width
- **WHEN** the sidebar is 400 points wide and the user double-clicks its edge, then opens a new window
- **THEN** the sidebar is 228 points wide, and so is the new window's

### Requirement: Reload and stop follow the page's own loading
Reload SHALL become stop only while the active tab loads a new document in its main frame, as Chromium's toolbar decides. A frame inside the page loading on its own, or a same-document navigation, SHALL leave reload in place. A tab row's loading spinner SHALL follow the same state.

#### Scenario: Frames loading after the page
- **WHEN** a page finishes loading and then an iframe in it reloads every second for ten seconds
- **THEN** the button shows reload throughout, and the tab row shows no spinner

#### Scenario: Same-document navigation
- **WHEN** the page calls `history.pushState` or changes the URL's fragment
- **THEN** the button keeps showing reload

### Requirement: Stop held under the pointer
When a load ends while the pointer is on the stop button, the button SHALL stay inert until the pointer leaves it or about 1.35 seconds pass, and then show reload, so a second click doesn't start a reload by accident.

#### Scenario: Load ends under the pointer
- **WHEN** the user rests the pointer on stop while a page loads, and the load ends
- **THEN** the button stays inert while the pointer stays on it, for up to about 1.35 seconds, and then shows reload

### Requirement: Navigation history menu
Right-clicking or Control-clicking the back or forward button SHALL open a native menu attached to the button listing the active tab's pages in that direction, nearest first, each with its favicon and title (or its URL when it has no title), up to the number of entries Chromium's own back/forward menu shows. The compact top row's back and forward buttons SHALL behave the same. When the tab can't go that way, the button SHALL open no menu.

#### Scenario: Right-click
- **WHEN** the user right-clicks the back button after visiting two pages
- **THEN** the history menu opens under the button without a navigation, listing the previous page first

#### Scenario: Nothing to go back to
- **WHEN** the active tab has no previous page and the user right-clicks back
- **THEN** no menu opens

### Requirement: Holding back or forward
A press held on back or forward for 0.75 seconds SHALL open the button's history menu, as a right click does ("Navigation history menu"), and its release SHALL then do nothing, unless it's over an entry, which it chooses. A press that leaves the button first SHALL open nothing.

#### Scenario: Press and hold
- **WHEN** the user holds the mouse button down on back for 0.75 seconds, then lets go where it is
- **THEN** the history menu opens under the button while it's held and stays open, and the tab doesn't navigate

#### Scenario: Press dragged off
- **WHEN** the user presses back, moves the pointer off it within 0.75 seconds and keeps holding
- **THEN** no menu opens, and letting go does nothing

### Requirement: A menu item's favicon
A page's favicon in the back and forward buttons' menus, in Split with Tab's lists, in a split's menu and in the menu bar's Bookmarks and History menus SHALL have the rounded corners of "A row's favicon". One that is only a black or a white shape SHALL be drawn in the colour of its item's text, a highlighted item's included, and SHALL follow the menu's appearance.

#### Scenario: A black glyph in Dark Mode
- **WHEN** the Mac is in Dark Mode and a menu lists a page whose favicon is a black shape on nothing
- **THEN** the item shows the shape in white, as its title

#### Scenario: A white glyph in Light Mode
- **WHEN** the Mac is in Light Mode, a menu lists a page whose favicon is a white shape on nothing, and the pointer comes over its item
- **THEN** the shape is dark, as the title, and turns white with it as the item is highlighted

#### Scenario: A bookmark
- **WHEN** the Mac is in Dark Mode and the user opens the Bookmarks menu, which lists a page whose favicon is a black shape on nothing
- **THEN** the shape is white, as the bookmark's title

### Requirement: A menu item without a favicon
In Split with Tab's lists and in a split's menu, the item of a page without a favicon SHALL show a rounded square in the favicon's place, as in Arc: 14 points across with 3-point corners, in the middle of the favicon's 16 points, in the menu's text colour at 35 % of its opacity in Light and Dark Mode.

#### Scenario: Split with Tab
- **WHEN** the user opens the split button's menu while a Today tab it lists has no favicon
- **THEN** that tab's item shows the square, dark in Light Mode and light in Dark Mode, and its title lines up with the other tabs' titles

### Requirement: A history entry without a favicon
In the back and forward buttons' menus, the item of a page without a favicon SHALL show the square of "A menu item without a favicon" in the favicon's place, as in Arc, and the page's favicon once it arrives.

#### Scenario: A page without a favicon
- **WHEN** the user right-clicks back and the previous page has no favicon
- **THEN** its item shows the square, and its title lines up with the other items' titles

### Requirement: Choosing a history entry
Choosing an entry in the history menu SHALL take the tab to that page. Choosing it with Cmd held SHALL open that page in a new background tab below the active tab, as a link opened in the background ("Links opened in the background"), and leave the active tab where it is. With Shift held too, the new tab SHALL be in front.

#### Scenario: Going back two pages
- **WHEN** the user has visited pages A, B and C in one tab, right-clicks back and chooses A
- **THEN** the tab shows A, and forward lists B then C

#### Scenario: Opening an entry in a new tab
- **WHEN** the user Cmd-chooses an entry in the back menu
- **THEN** a new tab opens below the active tab on that page, in the background, and the active tab doesn't navigate

### Requirement: Back and forward in a new tab
Clicking back or forward with Cmd held SHALL open the page it would go to as Cmd-choosing its entry in the history menu does ("Choosing a history entry"): in a new background tab, or in front with Shift held too, leaving the tab where it is.

#### Scenario: Cmd+click on back
- **WHEN** the user has gone from page A to page B in a tab and Cmd+clicks back
- **THEN** a new tab opens on A in the background, and the first tab still shows B

#### Scenario: With Shift
- **WHEN** the user then Cmd+Shift+clicks back
- **THEN** a new tab in front shows A

### Requirement: Pinned extensions wrap to the sidebar's width
Pinned extensions SHALL be tiles of equal width that fill the row. At most five SHALL fit across, and fewer if a tile would be under 29 points wide. They SHALL take as few rows as that allows and as few columns as those rows allow. A shorter last row SHALL stay at the leading edge with tiles of the same width.

#### Scenario: A single pinned extension
- **WHEN** one extension is pinned
- **THEN** its tile fills the row

#### Scenario: Five pinned with room for four across
- **WHEN** five extensions are pinned and the row has room for four tiles across
- **THEN** they show as a row of three and a row of two

#### Scenario: Nine pinned with room for four across
- **WHEN** nine extensions are pinned and the row has room for four tiles across
- **THEN** they show as three rows of three

#### Scenario: Ten pinned with room for four across
- **WHEN** ten extensions are pinned and the row has room for four tiles across
- **THEN** they show as rows of four, four and two

#### Scenario: Ten pinned at the default width
- **WHEN** ten extensions are pinned and the sidebar is at its default width
- **THEN** they show as two rows of five

#### Scenario: A very wide sidebar
- **WHEN** ten extensions are pinned and the user widens the sidebar as far as it goes
- **THEN** they still show in rows of five below the URL field, and the tiles grow to fill the row

#### Scenario: Resizing the sidebar
- **WHEN** the user narrows the sidebar until a row of five no longer fits
- **THEN** the tiles move into rows of four, and the tab list moves down to make room

### Requirement: Not-secure indicator
While Chromium rates the active tab's page as not secure, the URL field SHALL show a red `lock.slash.fill` icon at its leading end, before the host. Hovering it SHALL show the tooltip "Site is not secure", which SHALL also be its VoiceOver label. It SHALL be informational, not a control.

#### Scenario: HTTP page
- **WHEN** the active tab shows a plain HTTP page on a public host
- **THEN** the red icon shows before the host in the URL field

#### Scenario: Certificate error
- **WHEN** the user proceeds past a certificate error on an HTTPS page
- **THEN** the red icon shows before the host in the URL field

#### Scenario: Secure page
- **WHEN** the active tab shows an HTTPS page with a valid certificate
- **THEN** the URL field shows no such icon

#### Scenario: Localhost and internal pages
- **WHEN** the active tab shows a page on `localhost`, the new tab page or a `chrome:` page
- **THEN** the URL field shows no such icon

#### Scenario: Hovering the icon
- **WHEN** the pointer rests on the red icon
- **THEN** a tooltip reads "Site is not secure"

#### Scenario: Clicking the icon
- **WHEN** the user clicks the red icon
- **THEN** the icon doesn't respond and nothing opens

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

### Requirement: A tab's row stands for its Peek
A Peek SHALL NOT have a row of its own: its parent tab's row SHALL show the Peek page's favicon as a small badge at its trailing end, and SHALL be highlighted while the Peek shows. Clicking that row, badge included, SHALL show the tab with its Peek. While the row shows its close button, or a pinned tab's − or ×, the button SHALL be just before the badge, which SHALL keep its place, as in Arc. In a row with no room for both, the badge SHALL give way to the button.

#### Scenario: Tab with a Peek
- **WHEN** a tab has a Peek open
- **THEN** the tab list has no row for the Peek, and the tab's row shows the Peek page's favicon as a badge

#### Scenario: Hovering the row of a tab with a Peek
- **WHEN** the pointer comes over the row of a tab with a Peek
- **THEN** the close button shows to the left of the Peek's badge, which doesn't move

#### Scenario: Returning to a tab with a Peek
- **WHEN** the user selects another tab and then clicks the row of a tab with a Peek
- **THEN** that row is highlighted and the card shows the tab's page with its Peek

### Requirement: A Peek's badge without a favicon
The badge of a Peek whose page has no favicon SHALL show a rounded square of the favicon's size in its place, as in Arc, black at 13 % in Light Mode and white at 13 % in Dark Mode: 16 points across with 4-point corners on a tab's row, and in proportion on a favorite's tile, whose badge is smaller.

#### Scenario: On a row
- **WHEN** a tab has a Peek open on a page without a favicon
- **THEN** the badge on the tab's row shows the square

### Requirement: An expanded Peek goes below its tab
A Peek expanded into a tab SHALL be inserted directly below its parent tab, an exception to new tabs going to the top of the list, as links opened in a new tab are. A Peek of a pinned tab or favorite SHALL be expanded into a Today tab at the top of the list.

#### Scenario: Expanded Peek
- **WHEN** the user expands a Peek open on the third tab of five
- **THEN** the new tab is fourth in the list, directly below the third, and active

#### Scenario: Expanded Peek of a pinned tab
- **WHEN** the user expands a Peek open on a pinned tab
- **THEN** the new tab is the first Today tab, active, and the pinned tab keeps its page

### Requirement: Row actions apply to the tab, not its Peek
A row's actions SHALL apply to the tab, not its Peek: closing the tab SHALL close its Peek too, moving it SHALL keep its Peek with it, and Copy Link and Duplicate SHALL use the tab's own page.

#### Scenario: Moving a tab with a Peek
- **WHEN** the third tab has a Peek and the user drags it above the first
- **THEN** it becomes the first tab and still has its Peek

#### Scenario: Copy Link on a tab with a Peek
- **WHEN** the user chooses Copy Link on the row of a tab with a Peek
- **THEN** the tab's own URL is copied, not the Peek's

### Requirement: Stop waits for a slow load
Reload SHALL turn into stop only once the active tab's load has run about 750 ms, as in Arc, so a page that loads quickly, or a Peek opening on one, never flashes stop. A tab that becomes active while it loads SHALL count from then, unless stop shows already. The button SHALL crossfade between reload and stop.

#### Scenario: A quick load
- **WHEN** the user opens a Peek, or follows a link, to a page that loads in 300 ms
- **THEN** the button shows reload throughout

#### Scenario: A slow load
- **WHEN** a page takes two seconds to load
- **THEN** the button turns into stop about 750 ms after the load starts, and back into reload when it ends

### Requirement: Sections of the sidebar
Below the URL field, the sidebar SHALL show, in this order: the favorites of the Space's profile (`favorites`), the Space header, the Space's pinned tabs (`pinned-tabs`), the divider, the "New Tab" row and the Space's Today tabs. Rows SHALL show a tab's custom name in place of its title (`tab-names`). The pinned tabs, the divider, "New Tab" and the Today tabs SHALL scroll together; the favorites stay above them, also while the window slides to another Space of the same profile.

#### Scenario: Order of the sections
- **WHEN** a Space's profile has two favorites, and the Space has one pinned tab and one Today tab
- **THEN** the sidebar shows the two favorite tiles, the Space header, the pinned tab, the divider, "New Tab" and the Today tab, in that order

#### Scenario: A renamed tab
- **WHEN** a Today tab is named "Fruit Co"
- **THEN** its row reads "Fruit Co"

### Requirement: Today tab menu
A Today tab's context menu SHALL offer, with a divider between each group: Copy Link and Pin Tab; Change Icon…, Remove Icon if it has a custom icon (`tab-icons`), Rename… and Mute or Unmute; Split with Tab › (`split-view`), Duplicate and Move to › (`spaces`); Close Tab and Close Tabs Below. A group whose items are all left out SHALL be left out with its divider. Close Tabs Below SHALL close only the Today tabs below it.

#### Scenario: Close Tabs Below leaves pinned tabs
- **WHEN** the user chooses Close Tabs Below on the first Today tab of a Space with pinned tabs
- **THEN** the Today tabs below it close, and the pinned tabs stay

#### Scenario: Today tab's menu
- **WHEN** the user right-clicks a Today tab's row
- **THEN** the menu offers Copy Link, Pin Tab, a divider, Change Icon…, Rename…, Mute, a divider, Split with Tab, Duplicate, Move to, a divider, Close Tab and Close Tabs Below

#### Scenario: With another Space
- **WHEN** there are two Spaces, "Home" and "Work", and the user right-clicks a Today tab's row in "Home"
- **THEN** Move to lists Favorites, a divider and "Work"

#### Scenario: Incognito
- **WHEN** the user right-clicks a tab's row in an incognito window
- **THEN** the menu offers Copy Link, a divider, Mute, a divider, Split with Tab, Duplicate, a divider, Close Tab and Close Tabs Below

#### Scenario: A Today tab with a custom icon
- **WHEN** the user right-clicks the row of a Today tab whose icon is 🍎
- **THEN** the menu offers Remove Icon between Change Icon… and Rename…

### Requirement: Mute in menus
In every menu, a tab's, a pinned tab's, a favorite's, a split's page's and a selection's, Mute SHALL be enabled only while the tab makes sound, and Unmute SHALL take its place, always enabled, while the tab is muted. For several selected tabs, those that make no sound and aren't muted SHALL NOT count.

#### Scenario: A quiet tab
- **WHEN** the user right-clicks the row of a tab, pinned or not, that makes no sound
- **THEN** the menu's Mute is disabled

#### Scenario: A muted tab
- **WHEN** the user right-clicks the row of a muted tab
- **THEN** the menu offers Unmute, enabled

### Requirement: Plus menu
The footer's plus menu SHALL be a popover of Clair's own, as Arc's, never a system menu. It SHALL offer New Space, New Folder (`tab-folders`), a line, New Split (⌃⇧=, `split-view`) and New Tab (⌘T), which opens the command bar as Cmd+T does: Arc's rows but Easel and Boost. Each row SHALL show an icon before its title, and its shortcut, if any, at its trailing end. Incognito, guest and blank windows SHALL offer New Tab only.

#### Scenario: The items
- **WHEN** the user clicks the footer's plus button
- **THEN** the popover shows New Space, New Folder, a line, New Split with ⌃⇧= and New Tab with ⌘T, each with its icon

#### Scenario: Incognito
- **WHEN** the user clicks the plus button of an incognito window
- **THEN** the popover shows New Tab only

#### Scenario: New Space
- **WHEN** the user chooses New Space in the popover
- **THEN** the popover closes and the New Space form shows

#### Scenario: New Folder
- **WHEN** the user chooses New Folder in the popover
- **THEN** the popover closes and a new folder shows among the pinned tabs with its name field open

#### Scenario: New Split
- **WHEN** the window shows "News" alone and the user chooses New Split in the popover
- **THEN** the popover closes, and a split shows "News" and a new tab page, the new tab trailing and focused, with the command bar centred on it

#### Scenario: New Split while split
- **WHEN** the page is split and the user chooses New Split in the popover
- **THEN** the popover closes, the toast "Cannot Add New Pane" shows, and the split doesn't change

### Requirement: The plus menu's place and look
The plus menu SHALL show above the footer, at least 210 pt wide at every sidebar width, with an arrow on its bottom edge that points at the plus button, as in Arc. Its trailing edge SHALL line up with the button's where the window has room, and it SHALL otherwise start 6 pt inside the window's leading edge and reach over the page, the arrow still on the button. Its highlight and lines SHALL be tinted with the Mac's accent colour, where Arc's take the Space's colour, in Light and in Dark Mode.

#### Scenario: A longer language
- **WHEN** a row's title needs more room than 210 pt gives it, as in Russian
- **THEN** the menu is as wide as the title needs, and no nearer than 6 pt to either side of the window

#### Scenario: A wide sidebar
- **WHEN** the sidebar is 300 pt wide and the user clicks the plus button
- **THEN** the popover is 210 pt wide, its trailing edge at the button's, its arrow pointing at the button

#### Scenario: The narrowest sidebar
- **WHEN** the sidebar is 164 pt wide and the user clicks the plus button
- **THEN** the popover is 210 pt wide, starts 6 pt inside the window's leading edge and reaches over the page, and its arrow points at the middle of the button

#### Scenario: Dark Mode
- **WHEN** the Mac is in Dark Mode and the plus menu is open
- **THEN** the popover's surface is dark, with white titles and icons

#### Scenario: Another accent colour
- **WHEN** the Mac's accent colour is green and the plus menu is open
- **THEN** the highlighted row and the line are tinted green

### Requirement: Opening the plus menu
The plus menu SHALL open as the plus button is pressed, not as it's released, as in Arc. Holding the press, moving onto a row and releasing there SHALL choose that row, so one press and release makes a choice. A quick click on the button SHALL leave the popover open. Releasing a press that was held, on the button or anywhere else but a row, SHALL close it, choosing nothing.

#### Scenario: The press
- **WHEN** the user presses the plus button and holds
- **THEN** the popover is open before the button is released

#### Scenario: Press, move and release
- **WHEN** the user presses the plus button, moves onto New Folder while holding, and releases
- **THEN** the popover closes and a new folder shows with its name field open

#### Scenario: A quick click
- **WHEN** the user clicks the plus button, releasing at once
- **THEN** the popover stays open

#### Scenario: Held and released on the button
- **WHEN** the user presses the plus button, holds for a second without moving, and releases
- **THEN** the popover closes and nothing is made

#### Scenario: Released away from the rows
- **WHEN** the user presses the plus button, moves over the page while holding, and releases
- **THEN** the popover closes and nothing is made

### Requirement: Choosing in the plus menu
New Tab SHALL be highlighted as the plus menu opens, as in Arc. The row under the pointer SHALL take the highlight, and when the pointer leaves the rows, no row SHALL be highlighted. A click on a row SHALL choose it and close the popover.

#### Scenario: Opening
- **WHEN** the user clicks the plus button
- **THEN** New Tab is highlighted

#### Scenario: The pointer
- **WHEN** the pointer moves onto New Folder
- **THEN** New Folder is highlighted, and New Tab isn't

#### Scenario: The pointer leaves
- **WHEN** the pointer moves from New Folder to the page outside the popover
- **THEN** no row is highlighted

#### Scenario: A click on a row
- **WHEN** the user clicks New Tab in the popover
- **THEN** the popover closes and the command bar opens for a new tab

#### Scenario: Another press in the popover
- **WHEN** the user presses New Tab in the open popover, moves onto New Folder while holding, and releases
- **THEN** the popover closes and a new folder shows with its name field open, as in a menu

### Requirement: Keys in the plus menu
The keyboard SHALL be the plus menu's while it's open, and go back where it was when it closes without a choice. While a row is highlighted, Up and Down SHALL move the highlight over the rows, going round the ends, and Return SHALL choose the highlighted row and close the popover. Once the pointer has left the rows and none is highlighted, Down SHALL highlight the first row that can be chosen and Up the last, and Return SHALL do nothing; Esc SHALL still close the popover.

#### Scenario: Return
- **WHEN** the plus menu has just opened and the user presses Return
- **THEN** the popover closes and the command bar opens for a new tab

#### Scenario: Return with no row highlighted
- **WHEN** no row is highlighted and the user presses Return
- **THEN** the popover stays open and nothing is made

#### Scenario: Down with no row highlighted
- **WHEN** no row is highlighted and the user presses Down
- **THEN** New Space is highlighted

#### Scenario: Up with no row highlighted
- **WHEN** no row is highlighted and the user presses Up
- **THEN** New Tab is highlighted

#### Scenario: Esc with no row highlighted
- **WHEN** no row is highlighted and the user presses Esc
- **THEN** the popover closes

#### Scenario: Down from New Space
- **WHEN** the plus menu has just opened and the user presses Down
- **THEN** New Space is highlighted

#### Scenario: Up past the first row
- **WHEN** New Space is highlighted and the user presses Up
- **THEN** New Tab is highlighted

#### Scenario: One row
- **WHEN** the plus menu of an incognito window is open and the user presses Down
- **THEN** New Tab stays highlighted

### Requirement: Closing the plus menu
The plus menu SHALL close on Esc, on a click outside it, on a click on the plus button, when a row is chosen, and when its window stops being the one the user works in. A click that closes it SHALL do nothing else, as in Arc: a click on a tab's row SHALL NOT show that tab. It SHALL fade in and out, as Arc's, and with Reduce Motion show and go at once.

#### Scenario: Esc
- **WHEN** the user types in a page, opens the plus menu and presses Esc
- **THEN** the popover closes, nothing is made, and the next key pressed goes to the page

#### Scenario: A click on a tab
- **WHEN** the plus menu is open and the user clicks a tab's row
- **THEN** the popover closes and the tab shown doesn't change

#### Scenario: A click on the button
- **WHEN** the plus menu is open and the user clicks the plus button
- **THEN** the popover closes and doesn't open again

#### Scenario: Another app
- **WHEN** the plus menu is open and the user switches to another app
- **THEN** the popover closes

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user clicks the plus button
- **THEN** the popover shows without a fade

### Requirement: The plus button while its menu is open
While the plus menu is open, the plus button's glyph SHALL be a ×: the plus SHALL start to turn into it as soon as the popover opens, and back as soon as it closes, each way on a spring that goes a little past its end and settles, or without turning with Reduce Motion. The button SHALL look pressed meanwhile ("A button while its menu or popover is open"). VoiceOver SHALL read it as a menu button named "New" either way, and the popover's rows as a menu's items.

#### Scenario: Opening
- **WHEN** the user clicks the plus button
- **THEN** the plus turns an eighth of a turn into a ×, going a little past it and back, and the button keeps its highlight as the pointer moves onto the popover

#### Scenario: Closing
- **WHEN** the plus menu closes
- **THEN** the × turns back into a plus, and the button's fill goes unless the pointer is on it

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the plus menu opens
- **THEN** the button shows a × at once

#### Scenario: VoiceOver
- **WHEN** VoiceOver's cursor is on the plus button and the user presses it
- **THEN** the popover opens, and VoiceOver reads New Tab as a menu item

### Requirement: The sidebar's own menu
Right-clicking the sidebar between the Space header and the footer where there is no row or control, or right-clicking the "New Tab" row, SHALL open the Space header's menu (`spaces`) at the pointer, as in Arc. The "New Tab" row SHALL show its hover pill while the menu is open. Incognito, guest and blank windows SHALL open no menu there.

#### Scenario: Below the tabs
- **WHEN** the user right-clicks the empty sidebar below the last Today tab
- **THEN** the Space header's menu opens, offering New Folder

#### Scenario: The "New Tab" row
- **WHEN** the user right-clicks the "New Tab" row
- **THEN** the Space header's menu opens, and the row shows its hover pill

#### Scenario: Incognito
- **WHEN** the user right-clicks the empty sidebar of an incognito window
- **THEN** no menu opens

### Requirement: Dragging a row
A dragged row of the list SHALL follow the pointer as a floating copy, a pill with a shadow, while the row stays in its place until the drop. While the drop would land between rows, a line in the accent color with a ring at its leading end SHALL show there, starting as far in as the items of the folder that place is in, if any. No line SHALL show over the dragged row itself, nor while the drop would land in a folder by the middle of its row or make a split (`split-view`).

#### Scenario: Lifting a row
- **WHEN** the user starts dragging the second Today tab
- **THEN** a copy of its row follows the pointer, and the row stays second in the list

#### Scenario: Between two tabs
- **WHEN** the user drags a Today tab between the pinned tabs "Mail" and "Docs"
- **THEN** a line in the accent color shows between them

#### Scenario: In a folder
- **WHEN** the user drags a Today tab just below the last tab of the open folder "Docs"
- **THEN** the line shows there, starting as far in as the folder's tabs

#### Scenario: Cancelling
- **WHEN** the user drags a row and presses Esc
- **THEN** the list is as it was, and the line is gone

#### Scenario: In a nested folder
- **WHEN** the user drags a Today tab between two tabs of the open folder "Drafts", which is in the open folder "Docs"
- **THEN** the line starts as far in as the tabs of "Drafts", 32 pt further in than outside the folders

### Requirement: The look of a dragged row
The floating copy SHALL show the row at rest, without the hover's fill or a button, on a pill that lets a little of what it passes over show through: white in Light Mode, dark grey in Dark Mode. While the drag is over the list, what each dragged row holds SHALL fade to 40 %, its fill staying, and it SHALL fade back once the drag leaves the list or ends. With Reduce Motion on, it SHALL change at once.

#### Scenario: Lifted from under the pointer
- **WHEN** the pointer is on the row of "News", which shows its ×, and the user drags it
- **THEN** the floating copy shows the icon and title of "News", with no ×

#### Scenario: Over the list
- **WHEN** the user drags the row of "News" over the list
- **THEN** its icon and title in the list fade to 40 %

#### Scenario: Off the list
- **WHEN** the user then moves the drag over the page
- **THEN** the row in the list is as it was before the drag

#### Scenario: Several rows
- **WHEN** "News" and "Docs" are selected and the user drags them over the list
- **THEN** what both rows hold fades

### Requirement: Where Today starts for a drag
A drag over the divider's upper half SHALL be at the end of the pinned section, and one over its lower half, or anywhere on "New Tab", at the top of Today.

#### Scenario: The top of New Tab
- **WHEN** the user drops the pinned tab "Docs" on the upper edge of "New Tab"
- **THEN** "Docs" is no longer pinned and is the first Today tab

#### Scenario: Just below the pinned tabs
- **WHEN** the user drops a Today tab on the upper half of the divider
- **THEN** it is the last pinned tab

### Requirement: Dropping below the last tab
A Today tab or pinned tab dropped in the list's empty space below the last Today tab SHALL go where a drop just below that tab would: the end of Today. A folder dropped there SHALL stay where it was.

#### Scenario: A Today tab
- **WHEN** the list has three Today tabs and the user drops the first in the empty space below the third
- **THEN** it becomes the third Today tab

#### Scenario: A pinned tab
- **WHEN** the user drops the pinned tab "Docs" in the empty space below the last Today tab
- **THEN** "Docs" is no longer pinned and is the last Today tab, with its page

#### Scenario: A folder
- **WHEN** the user drops the folder "Docs" there
- **THEN** "Docs" stays where it was

### Requirement: Opening on the release
A Today tab's, a pinned tab's or a split's row SHALL show its tab or split as the primary mouse button is released over it, not as it goes down, so that it can be dragged without opening. It SHALL NOT wait for a second click. A folder's row and the "New Tab" row SHALL act on the release too. A press on a row's button or with Control held SHALL open nothing, nor SHALL a drag but one "A row let go in its own place" ends. A press with Command or Shift held SHALL follow `tab-selection` instead.

#### Scenario: Holding the button
- **WHEN** "Mail" is the active tab and the user presses the mouse button on the row of the Today tab "News" and holds it
- **THEN** "Mail" is still the active tab, and its page still shows

#### Scenario: Releasing it
- **WHEN** the user then releases the button over the row of "News"
- **THEN** "News" is the active tab at once, and its row is highlighted

#### Scenario: A pinned tab
- **WHEN** the user clicks the row of the pinned tab "Mail", whose page is closed
- **THEN** the page of "Mail" opens and shows on the release

#### Scenario: A split
- **WHEN** the user presses the mouse button on either chip of a split that isn't shown, and releases it there
- **THEN** the split shows on the release

#### Scenario: Dragging a row
- **WHEN** "Mail" is the active tab and the user presses the row of "News" and drags it above the first tab
- **THEN** "News" is the first in the list, and "Mail" is still the active tab

#### Scenario: A double-click
- **WHEN** the user double-clicks the row of the Today tab "News", which isn't active
- **THEN** "News" is active on the first release, and its title becomes a field on the second

#### Scenario: A folder
- **WHEN** the user presses the mouse button on a folder's row and holds it
- **THEN** the folder stays as it is until the button is released over the row

#### Scenario: The close button
- **WHEN** the user clicks the close button of a tab that isn't active
- **THEN** the tab isn't shown first

#### Scenario: With Command held
- **WHEN** "Mail" is the active tab and the user presses the row of "News" with Command held
- **THEN** "Mail" is still the active tab, and "News" is selected with it

### Requirement: A row let go in its own place
A Today tab's, a pinned tab's or a split's row dragged by itself and dropped in the list where it stays where it was SHALL act as its click does: its tab or split shows, and a selection ends. All of its own row SHALL be such a place, whatever rows are beside it. A drag cancelled with Esc or let go outside the list, one that moves the row or makes something of it, and one that carries several selected rows SHALL open nothing.

#### Scenario: A click that strays
- **WHEN** "Mail" is the active tab and the user presses the row of "News", moves the pointer 6 pt and releases it, still over that row
- **THEN** "News" is the active tab, in the place it had

#### Scenario: Back from another place
- **WHEN** the user drags the row of "News" down the list and back, and drops it over its own row
- **THEN** "News" is the active tab, in the place it had

#### Scenario: Cancelled
- **WHEN** the user drags the row of "News" and presses Esc
- **THEN** the row goes back, and "Mail" is still the active tab

#### Scenario: Several rows
- **WHEN** "Mail" is active, "News" and "Docs" are selected with it, and the user drags the three and drops them where they are
- **THEN** nothing moves, and "Mail" is still the active tab

#### Scenario: Under an open folder's last tab
- **WHEN** the pinned tab "Mail" is right under the last tab of the open folder "Work", and the user presses the upper half of its row, moves the pointer 6 pt and releases it, still over that half
- **THEN** "Mail" is the active tab, and it isn't in "Work"

### Requirement: A folder's row let go in its own place
A folder's row dragged by itself and dropped where it stays where it was SHALL open or close the folder, as its click does ("A row let go in its own place"), and end a selection. All of its own row SHALL be such a place, but not the rows it lists. A drag of it that ends any other way SHALL leave it open or closed as it was.

#### Scenario: A click that strays
- **WHEN** the user presses the row of the open folder "Work", moves the pointer 6 pt and releases it, still over that row
- **THEN** "Work" closes, in the place it had

#### Scenario: In itself
- **WHEN** the user drags the row of the open folder "Work" and lets go of it over the second tab it lists
- **THEN** the row goes back, and "Work" is still open

#### Scenario: Cancelled
- **WHEN** the user drags the row of "Work" and presses Esc
- **THEN** the row goes back, and "Work" is still open

### Requirement: The row a release acts on
The release SHALL act on the row that was pressed, wherever it's listed by then, and only over that row: released off it, or once it has left the list, the press SHALL do nothing.

#### Scenario: A row that closes under the press
- **WHEN** the user holds the button down on the row of "News", its page closes itself, and the row of "Docs" moves up under the pointer
- **THEN** the release opens nothing

#### Scenario: A row that moves
- **WHEN** a tab opens above "News" while the button is down on its row, and the user releases it over the row of "News" where it is now
- **THEN** "News" is the active tab

### Requirement: Pressing a row
While the primary mouse button is down on a Today tab's, a pinned tab's or a split's row, the "New Tab" row or a favorite's tile, it SHALL be drawn slightly smaller about its centre, until the button is released or a drag of it starts: a row at 0.992 of its size, a tile at 0.99, each springing there and back, a little past it each way. With Reduce Motion on, both SHALL change at once. A folder's row, a row whose button is pressed, and the divider and Clear above "New Tab" SHALL keep their size.

#### Scenario: Pressing and releasing
- **WHEN** the user presses the mouse button on a Today tab's row and releases it there
- **THEN** the row springs about 1 pt narrower each side while the button is down, and back to its size on release

#### Scenario: New Tab
- **WHEN** the user presses the mouse button on "New Tab" and holds it
- **THEN** the row shrinks the same way, without fading, the divider and Clear above it keep their size, and the command bar opens only on release

#### Scenario: A favorite
- **WHEN** the user presses the mouse button on a favorite's tile and releases it there
- **THEN** the tile is slightly smaller while the button is down, returns to its size on release, and the favorite opens on release

#### Scenario: Starting a drag
- **WHEN** the user presses a row or a favorite's tile and drags it
- **THEN** the row or tile returns to its size as the drag starts

#### Scenario: A folder
- **WHEN** the user presses the mouse button on a folder's row
- **THEN** the row keeps its size

#### Scenario: The close button
- **WHEN** the user presses the mouse button on a row's close button
- **THEN** the row keeps its size

### Requirement: A double-click's second press
The second press of a double-click on a tab's or a split's row SHALL NOT draw it smaller. On "New Tab", each press SHALL.

#### Scenario: A double-click
- **WHEN** the user double-clicks a Today tab's row
- **THEN** the row springs smaller and back on the first press alone, and its title becomes a field

### Requirement: The keyboard after a rename
When a name field in the sidebar ends its edit, the keyboard SHALL go to the active tab's page: a tab's or a folder's name, ended by Return, by Esc or by a click outside the field, and a Space's name, ended by Return, by "Done", by Esc, by Tab or by a click outside the field. It SHALL NOT when something else has taken the keyboard, such as another field or the command bar.

#### Scenario: Renaming a tab
- **WHEN** the user double-clicks a tab's row, types a name and presses Return
- **THEN** the row shows the name, and the next key pressed goes to the page

#### Scenario: Cancelling a Space's rename
- **WHEN** the user chooses Rename Space… and presses Esc
- **THEN** the Space keeps its name, and the next key pressed goes to the page

#### Scenario: Another field takes the keyboard
- **WHEN** a tab's name is being edited and the user clicks the URL field, which opens the command bar
- **THEN** the rename ends and the keyboard is in the command bar

### Requirement: The keyboard after the Space's other edits
The keyboard SHALL go to the active tab's page when Tab leaves a Space's name field, which ends its edit, with no control to go on to, when the Space's icon picker closes, and when the New Space form is cancelled, unless something else has taken it.

#### Scenario: Cancelling the New Space form
- **WHEN** the user chooses New Space… and presses Esc
- **THEN** the form closes, and the next key pressed goes to the page

#### Scenario: Tab from a Space's name
- **WHEN** the user chooses Rename Space… and presses Tab
- **THEN** the field closes, and the next key pressed goes to the page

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

### Requirement: Landing on the page while the sidebar is hidden
When a download starts while the sidebar is hidden and not revealed, a button SHALL slide in over the page's bottom-leading corner, the glyph SHALL land on it and stay, and the button SHALL leave 2 seconds later, or once the pointer has left it. Clicking it SHALL do what clicking the downloads button does. The sidebar SHALL stay hidden. With Reduce Motion on, the button SHALL come and go at once, with the download on it.

#### Scenario: Sidebar hidden
- **WHEN** a download starts while the sidebar is hidden and not revealed
- **THEN** a button slides in over the page's bottom-leading corner, the glyph lands on it, the button leaves 2 seconds later, and the sidebar stays hidden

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

### Requirement: Tab rows coming and going
When a tab opens in the Space shown, its row SHALL fade in where it goes while the rows below slide down to make room; when a tab closes, its row SHALL fade out where it was, over the rows below, which slide up into its place; each in 0.22 seconds, most of the way at once and then settling. Other changes to the list, such as a reorder or a row replaced by another, SHALL stay at once. With Reduce Motion, the rows SHALL change at once.

#### Scenario: Opening a tab
- **WHEN** the Today list holds "Mail" and the user opens a URL from the command bar with Cmd+T
- **THEN** the new tab's row fades in at the top of the list while "Mail" slides down below it, within 0.22 seconds

#### Scenario: Closing a tab
- **WHEN** the Today list holds "Mail" and "Docs" and the user closes "Mail"
- **THEN** "Mail"'s row fades out while "Docs" slides up into its place, within 0.22 seconds

#### Scenario: Closing one tab after another
- **WHEN** the user closes a second tab while the rows are still sliding
- **THEN** the rows go on from where they are, without a jump

#### Scenario: Reordering
- **WHEN** the user drags the third tab above the first
- **THEN** the rows change at once, without fading

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user opens or closes a tab
- **THEN** the rows change at once

### Requirement: Scrolling to the active tab
When a tab becomes active, whatever made it so, or opens in the background, the list SHALL scroll by as little as shows its whole row in 0.22 seconds, or at once in a new window, in another Space and with Reduce Motion on. It SHALL NOT scroll when the whole row shows already, when the active tab's row only moves, or while a row is dragged. A press at the list's edge SHALL scroll on its release.

#### Scenario: Next Tab
- **WHEN** the list has more tabs than fit, the last one that shows is active, and the user presses Opt+Cmd+Down
- **THEN** the next tab is active, and the list scrolls up by one row to show it at its lower edge

#### Scenario: A new tab
- **WHEN** the list is scrolled to its end and the user opens a URL with Cmd+T
- **THEN** the list scrolls to the new tab's row, at the top of Today

#### Scenario: A tab in the background
- **WHEN** the list is scrolled away from the active tab, and the user Cmd-clicks a link in its page
- **THEN** the list scrolls to the new tab's row, and the active tab stays active

#### Scenario: Scrolled by hand
- **WHEN** the user scrolls the active tab's row out of view
- **THEN** the list stays there until another tab becomes active or opens

#### Scenario: Pinning the active tab
- **WHEN** the list is scrolled past the pinned section and the user presses Cmd+D
- **THEN** the tab is pinned, and the list doesn't scroll to it

#### Scenario: A row cut off at the edge
- **WHEN** the last row that shows is cut in half, and the user presses it, then releases the button
- **THEN** the list stays as it is under the press, and on the release the row's tab is active and the list scrolls to show the whole row

### Requirement: Space switcher follows the sidebar's width
The footer's Space switcher SHALL follow the sidebar's width. Its items SHALL narrow evenly when the room between the buttons runs out. Once they would be narrower than 22 points, the strip SHALL be compact: every Space's item but the current one's SHALL be a small dot, icons too, while the current one's SHALL keep 22 points, the others narrowing to 8 at the least, and show its icon or its dot. The strip SHALL turn compact, and whole again, without an animation.

#### Scenario: Switcher in a narrow sidebar
- **WHEN** there are nine Spaces, the second with an icon, the window shows the first, and the user narrows the sidebar from 400 to 228 points
- **THEN** the switcher's items narrow, and at 228 points the second Space's item and the seven without an icon are small dots, and the first's is a larger, darker dot

#### Scenario: Switcher in a wide sidebar
- **WHEN** there are three Spaces, or nine in a sidebar of 300 points or wider
- **THEN** each item shows its Space's icon, or a dot for a Space without one

#### Scenario: Items of exactly 22 points
- **WHEN** the sidebar is narrowed until the switcher's items are exactly 22 points wide, then by one more point
- **THEN** every item shows its icon or its dot at 22 points, and the strip is compact one point narrower

### Requirement: Recording dot on a tab's row
While a tab's page uses the camera, the microphone or both, its row SHALL show a recording dot left of its favicon, as in Arc: an 8-point white disc holding a 6-point red core, the same in Light and Dark Mode. This SHALL apply to Today tabs, pinned tabs and tabs in folders, selected or not, in every window that lists the tab. A page's own screen capture and location SHALL show no dot.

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
- **WHEN** "Meeting" shares the tab "Slides", which uses neither the camera nor the microphone
- **THEN** the row of "Slides" shows no dot, but a ring ("Ring on a shared tab's row")

### Requirement: Ring on a shared tab's row
While another page or an extension shares a tab, its row, in Today, pinned or in a folder, SHALL show a yellow ring 2 points wide along the edge of the row's fill, inside it, whether or not the row is filled, the same in Light and Dark Mode. Sharing alone SHALL show no recording dot on the row; a shared tab that uses the camera or the microphone SHALL show both. VoiceOver SHALL read "This tab is being shared", in Clair's language, before the tab's title.

#### Scenario: Until the sharing stops
- **WHEN** "Meeting" shares the tab "Slides"
- **THEN** the row of "Slides" shows a yellow ring and no recording dot, its favicon in its usual place, until the sharing stops

#### Scenario: Shared and in a call
- **WHEN** the shared tab "Slides" also uses the microphone
- **THEN** its row shows the ring and the recording dot

### Requirement: The recording dot makes room on the row
While a row shows the recording dot, its favicon, speaker and title SHALL sit 14 points further from the row's leading edge, with the dot where the favicon was and centred on the row's height, as in Arc. They SHALL take their places at once, without sliding, when the dot comes or goes. The title SHALL truncate to make the room.

#### Scenario: The dot appears
- **WHEN** a tab starts using the camera
- **THEN** its favicon and title are 14 points further right in the next frame, with no slide, and the dot shows in the room they left

#### Scenario: With the speaker
- **WHEN** a tab that plays sound uses the microphone
- **THEN** its row shows, from the leading edge, the dot, the favicon, the speaker and the title

#### Scenario: Narrowest sidebar
- **WHEN** the sidebar is at its narrowest and a tab with a long title starts recording
- **THEN** the dot and the favicon show whole and the title truncates

### Requirement: The recording dot pulses
The dot's red core SHALL fade to about a third of its opacity and back every 1.5 seconds for as long as it shows, as in Arc, while its white ring stays steady. With Reduce Motion on, the core SHALL stay at full red.

#### Scenario: Pulsing
- **WHEN** a row shows the recording dot for three seconds
- **THEN** its red core fades and returns twice, and its white ring doesn't change

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and a row shows the recording dot
- **THEN** the core stays at full red

### Requirement: The recording dot explains itself
The recording dot SHALL have the tooltip "This tab is using your camera or microphone", or, on a favorite's tile, "This tab is being shared" while the page is shared, whatever else it uses, in Clair's language, and VoiceOver SHALL read the same text for it, before the tab's title. Clicking the dot SHALL do what clicking its row or tile there does.

#### Scenario: Tooltip
- **WHEN** the user rests the pointer on a row's recording dot
- **THEN** the tooltip "This tab is using your camera or microphone" shows

#### Scenario: Tooltip of a shared tab
- **WHEN** the user rests the pointer on the recording dot of a favorite whose page is shared
- **THEN** the tooltip "This tab is being shared" shows

#### Scenario: Clicking the dot
- **WHEN** the user clicks the recording dot of a row that isn't selected
- **THEN** the row's tab is selected

### Requirement: Recording dot on a pinned tab away from its pinned URL
A pinned tab away from its pinned URL SHALL show the recording dot as any row does, before its favicon and its "/", as in Arc, and its Back to Pinned URL button SHALL leave the dot uncovered.

#### Scenario: Away and in a call
- **WHEN** a pinned tab that has left its pinned URL uses the camera
- **THEN** its row shows, from the leading edge, the dot, the favicon, the "/" and the title

#### Scenario: Clicking the dot
- **WHEN** the user clicks that row's dot
- **THEN** the tab is selected, and stays away from its pinned URL

### Requirement: A hovered row's title
A tab's, a pinned tab's, a folder's or a named split's title SHALL end at most 21 points before its row's end. While the row shows its button, the title SHALL end 15 points before the button's box, and no shorter. The − of "Close and Keep Pinned" SHALL be 13 points across, as Arc's.

#### Scenario: A long title under the pointer
- **WHEN** the pointer comes over a Today tab whose title is longer than its row
- **THEN** the title is cut short with an ellipsis that ends 15 points before the × button's box, or within a letter's width of that

#### Scenario: A long folder name under the pointer
- **WHEN** the pointer comes over a closed folder that lists a tab and whose name is longer than its row
- **THEN** the name is cut short the same way before the −

### Requirement: Space switcher with room to spare
Where the footer has more room than the switcher's items need, as in Arc, the items SHALL be 34 points apart and no further, however wide the sidebar, and the strip SHALL be centred between the footer's buttons.

#### Scenario: Switcher with room to spare
- **WHEN** there are seven Spaces in a sidebar of 400 points, and the user widens it to 500
- **THEN** at both widths the items are 34 points apart, and the strip is as far from the downloads button as from the plus button

### Requirement: Space switcher tooltip
Resting the pointer on a switcher item SHALL show Clair's tooltip after its usual delay, as Arc's: the Space's name, then a chip with the name of the Space's profile, then the keys of the Space's shortcut, in one line. The chip SHALL show only while there is more than one profile, and the keys only for the first nine Spaces. The tooltip SHALL sit above the switcher, centred over the item the pointer is on, and moved sideways only as far as keeps it on the screen.

#### Scenario: Second Space of two profiles
- **WHEN** there are two profiles, the second Space is "Work" and uses the profile "Office", and the pointer rests on its item
- **THEN** a tooltip above the switcher shows "Work", a chip with "Office", and the keys ⌃ and 2

#### Scenario: One profile
- **WHEN** there is one profile and the pointer rests on the first Space's item
- **THEN** the tooltip shows the Space's name and the keys ⌃ and 1, and no chip

#### Scenario: Tenth Space
- **WHEN** there are ten Spaces and the pointer rests on the tenth's item
- **THEN** the tooltip shows no keys

#### Scenario: Centred over its item
- **WHEN** the window is away from the screen's edges and the pointer rests on the first Space's item, then on the last's
- **THEN** each tooltip is centred over its own item, and both have the same bottom edge, above the switcher

#### Scenario: Window at the screen's edge
- **WHEN** the window's leading edge is the screen's and the pointer rests on the first Space's item, whose tooltip is wider than the room before the item's middle
- **THEN** the tooltip starts at the screen's edge, whole, and is no longer centred over the item

### Requirement: Space switcher tooltip follows the pointer
While a switcher item's tooltip shows, moving the pointer onto another item SHALL show that item's tooltip at once, as Arc's, in its own place and without hiding in between or waiting for the delay. Moving the pointer off the switcher SHALL hide the tooltip within 0.1 seconds, and coming back once it has hidden SHALL wait for the delay again. A click SHALL hide it until the pointer leaves the item, as for Clair's other tooltips.

#### Scenario: From one item to the next
- **WHEN** the first Space's tooltip shows and the pointer moves onto the second Space's item
- **THEN** the tooltip shows the second Space's name, profile and keys at once, centred over the second item

#### Scenario: Before the tooltip shows
- **WHEN** the pointer crosses the first item and comes to rest on the second before any tooltip has shown
- **THEN** the second Space's tooltip shows after the usual delay

#### Scenario: Leaving and coming back
- **WHEN** a tooltip shows, the pointer moves up onto the tab list, and then back onto an item
- **THEN** the tooltip hides within 0.1 seconds of the pointer leaving, and, once hidden, shows again only after the delay

### Requirement: Switcher item's size and fill
As in Arc, a switcher item SHALL be 34 points wide where the footer has room and 32 points high, and the items SHALL touch without overlapping. The fill an item shows under the pointer SHALL be the item's size, with rounded corners as the footer's buttons have. A press anywhere in an item's box SHALL be that item's.
#### Scenario: The fill's size
- **WHEN** the pointer is on an item in a sidebar wide enough for the items' widest, then in one where they have narrowed to 27 points
- **THEN** the fill is 34 points wide and 32 high in the first and 27 wide and 32 high in the second, and it covers no part of a neighbouring item

### Requirement: Switcher item under the pointer
In a whole strip, the item under the pointer SHALL show a fill, and its icon in full colour or its dot darker, with no item moving. In a compact strip, as in Arc, the item under the pointer SHALL be the wide one, showing its Space's icon in full colour or the large dot, while the current Space's item is a small dot like the others, and no fill SHALL show. The strip's width SHALL stay the same. When the pointer leaves the strip, the current Space's item SHALL be the wide one again.

#### Scenario: Hovering in a whole strip
- **WHEN** the strip is whole and the pointer is on the item of a Space that isn't current and has an icon
- **THEN** the item shows the hover fill and its icon in full colour, and every item keeps its frame

#### Scenario: Hovering another Space in a compact strip
- **WHEN** the strip is compact, the window shows the first Space, and the pointer is on the item of the fourth, which has an icon
- **THEN** the fourth's item is 22 points wide and shows its icon in full colour without a fill, the first's is a small dot, and the strip is as wide as before

#### Scenario: Leaving a compact strip
- **WHEN** the pointer then leaves the switcher
- **THEN** the first Space's item is the wide one again, and the fourth's is a small dot

#### Scenario: Hovering the current Space in a compact strip
- **WHEN** the strip is compact and the pointer is on the current Space's item
- **THEN** the strip looks as it does without the pointer

### Requirement: A pressed switcher item
While a switcher item is pressed, all of it SHALL shrink to 93 % of its size about its middle, over 0.15 seconds, eased out, showing its icon in full colour, and go back on release, or once the press leaves the item or becomes a drag. The press SHALL add no fill: an item in a whole strip SHALL keep the one it has under the pointer, and one in a compact strip SHALL show none. With Reduce Motion on, it SHALL change at once.

#### Scenario: Press
- **WHEN** the strip is whole and the user holds the mouse button down on another Space's item
- **THEN** the item's hover fill and its icon, in full colour, shrink together a little, without turning fainter

#### Scenario: Press in a compact strip
- **WHEN** the strip is compact and the user holds the mouse button down on an item
- **THEN** the item shrinks a little, with no fill behind it

#### Scenario: A drag
- **WHEN** the user then moves the pointer 4 points along the strip
- **THEN** the item goes back to its full size and follows the pointer

### Requirement: Space switcher motion
The switcher SHALL animate what changes in it. In a whole strip, an icon's colour, a dot's darkness and the hover fill SHALL fade over 0.25 seconds as the pointer comes and as it leaves, and the icons of the Space left and the Space shown SHALL fade in under 0.2 seconds. With Reduce Motion on, each of these SHALL change at once.

#### Scenario: Switching Spaces in a whole strip
- **WHEN** the strip is whole, the window shows the third Space and the user presses Ctrl+4
- **THEN** the third Space's icon fades to grey as the fourth's takes its colour, and no item moves

#### Scenario: Switching Spaces in a compact strip
- **WHEN** the strip is compact, the window shows the fourth Space and the user presses Ctrl+1
- **THEN** the first Space's item is the wide one, the fourth's a small dot and the items between them in their new places at once, without a slide

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on, the strip is whole and the pointer moves onto another Space's item
- **THEN** the item shows its fill and its full colour at once

### Requirement: The compact strip's motion
In a compact strip, the items SHALL slide to their places over 0.2 seconds, eased out, their dots growing and shrinking and their icons fading with them, as the pointer makes another item the wide one. A change of the current Space SHALL change them at once, and so SHALL the pointer with Reduce Motion on.

#### Scenario: Pointing at another Space
- **WHEN** the strip is compact, the window shows the first Space, and the pointer moves onto the fourth's item
- **THEN** the fourth's item widens over 0.2 seconds as the first's narrows to a small dot, and the items between them slide to their new places

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on, the strip is compact and the pointer moves onto another Space's item
- **THEN** the items are in their new places and sizes at once

### Requirement: Space switcher scrolls when it doesn't fit
With more Spaces than the switcher's room holds at its items' narrowest, the strip SHALL keep its room between the footer's buttons, be clipped at its ends and scroll sideways, as Arc's, without a visible scroller. The downloads button and the plus button SHALL keep their places. When the current Space changes, the strip SHALL scroll just far enough to show that Space's item whole. Hovering an item and its tooltip SHALL work as in a strip that fits.

#### Scenario: More Spaces than fit
- **WHEN** there are fourteen Spaces in a sidebar of 164 points
- **THEN** the plus button is where it is with two Spaces, the strip ends before it, the last Spaces' items are out of sight, and no scroller shows

#### Scenario: Scrolling the strip
- **WHEN** the user then scrolls sideways over the switcher
- **THEN** the items move under the pointer until the last Space's item shows, and clicking it shows that Space

#### Scenario: Switching to a Space out of sight
- **WHEN** the strip shows its first items, the window shows the first Space, and the user chooses the fourteenth from the Spaces menu
- **THEN** the strip scrolls until the fourteenth Space's item shows whole, as the wide item

#### Scenario: Spaces that fit
- **WHEN** there are eight Spaces in a sidebar of 164 points
- **THEN** every item shows and the strip doesn't scroll

### Requirement: Space switcher tooltip shows the chosen keys
The keys in a switcher item's tooltip SHALL be those the "Shortcut for Spaces" preference gives Spaces (`settings-window`): ⌃ and the Space's number unless the user chose ⌘. They SHALL follow a change of the preference in every open window without a relaunch.

#### Scenario: The default
- **WHEN** no value is stored for the preference and the pointer rests on the second Space's item
- **THEN** the tooltip shows the keys ⌃ and 2

#### Scenario: Cmd chosen for Spaces
- **WHEN** the user chooses "Command (⌘1–9)" in Settings while a window is open, and then rests the pointer on the second Space's item
- **THEN** the tooltip shows the keys ⌘ and 2

#### Scenario: Tenth Space
- **WHEN** the preference is Cmd, there are ten Spaces, and the pointer rests on the tenth's item
- **THEN** the tooltip shows no keys

### Requirement: Space switcher items make room during a reorder drag
While a Space's item is dragged along the switcher (`spaces`, "Reordering Spaces"), each item it has passed SHALL slide toward the place it left, so that a gap shows where the Space would land if dropped now. On the drop the dragged item SHALL settle into the gap, and no other item SHALL move. Esc SHALL slide every item back. The slides SHALL take the switcher's usual time, and with Reduce Motion on the items SHALL move at once.

#### Scenario: Dragging past one item
- **WHEN** the Spaces are "Home", "Work" and "Travel", and the user drags "Travel"'s item to the left past the middle of "Work"'s
- **THEN** "Work"'s item slides right into the place "Travel"'s had, leaving a gap between "Home" and "Work", and "Home"'s item stays where it is

#### Scenario: Dragging past two items
- **WHEN** the user goes on dragging "Travel"'s item to the left past the middle of "Home"'s
- **THEN** "Home"'s item slides right too, and the gap is at the strip's start

#### Scenario: Dragging back
- **WHEN** "Work" has made room for "Travel" and the user drags "Travel"'s item back to the right, to where it started
- **THEN** "Work"'s item slides back to its own place, and no gap shows but the one under the dragged item

#### Scenario: Dropping
- **WHEN** "Home" and "Work" have made room for "Travel" at the strip's start and the user lets go
- **THEN** "Travel"'s item settles into the gap, the order is "Travel", "Home", "Work", and neither "Home"'s nor "Work"'s item moves or flickers

#### Scenario: Esc during the drag
- **WHEN** "Work" has made room for "Travel" and the user presses Esc
- **THEN** "Work"'s and "Travel"'s items slide back to their places, and the order doesn't change

#### Scenario: A compact strip
- **WHEN** the strip is compact, the dragged item is the wide one, and it passes a narrow item
- **THEN** the narrow item moves by the wide item's width, so the gap is as wide as the dragged item

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and a dragged item passes another
- **THEN** the other item is in its new place at once, without a slide

### Requirement: A dragged switcher item stops at the strip's ends
While a Space's item is dragged along the switcher, it SHALL follow the pointer no further than the strip's first and last place.

#### Scenario: Dragging past the end
- **WHEN** the Spaces are "Home", "Work" and "Travel", and the user drags "Travel"'s item to the left, past the downloads button
- **THEN** the item stops in the first place, and dropping it there makes "Travel" the first Space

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

### Requirement: Unseen downloads of the whole app
The mark for unseen downloads SHALL show in every window when any download in the downloads list finishes or fails, and SHALL NOT show for one the user cancelled. A failed download that goes on SHALL count as unseen when it next ends. Opening the list, or a finished download, in one window SHALL count as seeing it in every window.

#### Scenario: Seen in another window
- **WHEN** a download finishes in one window's profile, every window's downloads button is marked, and the user opens the downloads list in a window of another profile
- **THEN** no window's downloads button is marked

### Requirement: Downloads whose window closed
Downloads of an incognito or guest session SHALL leave every window's list, and its mark, when that session ends. A regular profile's finished downloads MAY leave them once no window of that profile is open, and MAY come back when one opens again. A running download SHALL stay in the list.

#### Scenario: The incognito session ends
- **WHEN** the downloads list has a finished download from an incognito window and the user closes the last incognito window
- **THEN** no window's downloads list shows it, and no button is marked for it

#### Scenario: Still downloading with its window closed
- **WHEN** a file is downloading in a Space using "Work", its only tab closes and the window shows a Space using another profile
- **THEN** the downloads list shows the download while it runs, and its cancel button cancels it

### Requirement: Where a downloaded file opens
A finished download that Clair itself shows, such as a PDF, SHALL open in a tab of the profile it was downloaded in.

#### Scenario: PDF from another profile
- **WHEN** a PDF was downloaded in a Space using "Work" that still has a tab open, the window shows a Space using another profile, and the user clicks the PDF in the downloads list
- **THEN** the window shows a Space using "Work" with the PDF in a tab

### Requirement: The hidden sidebar in a window with no tab
While the window shows no tab (`spaces`, "A window with no tab"), a hidden sidebar SHALL be out over the page area by itself, without sliding in, and stay out wherever the pointer goes. Cmd+S SHALL dock it. A sidebar the user hides while the window shows no tab SHALL stay in, until the window has shown a tab or another Space. Once a tab shows, the sidebar SHALL go in if the pointer is outside it.

#### Scenario: The last tab closes
- **WHEN** the sidebar is hidden and the user closes the only tab
- **THEN** the sidebar shows over the page area at once, and stays with the pointer over the page area

#### Scenario: Selecting a tab
- **WHEN** a hidden sidebar is out in a window with no tab, and the user opens a page from the command bar with the pointer over the page area
- **THEN** the sidebar slides out of the window

#### Scenario: Hiding it with no tab
- **WHEN** the window shows no tab, the sidebar is docked and the user presses Cmd+S
- **THEN** the sidebar goes in and stays in, and the window's leading edge reveals it as usual

#### Scenario: The next time
- **WHEN** the user then opens a tab and closes it
- **THEN** the sidebar comes out by itself

### Requirement: Resizing the revealed sidebar
While the hidden sidebar is revealed over the page, the user SHALL be able to resize it by dragging its trailing edge, within the docked sidebar's limits and never wider than the window has room for. A double-click on that edge SHALL set the default width. The width chosen there SHALL be the sidebar's from then on: revealed, docked and in new windows. No drag of the edge SHALL hide the sidebar.

#### Scenario: Dragging the revealed edge
- **WHEN** the sidebar is hidden, revealed over the page at 228 points, and the user drags its trailing edge 72 points outwards
- **THEN** the revealed sidebar is 300 points wide, the page keeps its size under it, and the pointer over the edge is the resize pointer

#### Scenario: The same limits
- **WHEN** the user drags the revealed sidebar's edge as far inwards, then as far outwards, as it goes in a wide window
- **THEN** it stops at 164 points, still revealed, then at 500 points

#### Scenario: A narrow window
- **WHEN** the window is at its smallest size and the user drags the revealed sidebar's edge outwards
- **THEN** the edge stops at 475 points, and a wider chosen width stays what it was

#### Scenario: The width is kept
- **WHEN** the user drags the revealed sidebar to 300 points, moves the pointer away, reveals it again, shows it with Cmd+S, and opens a new window
- **THEN** the sidebar is 300 points wide revealed, docked and in the new window

#### Scenario: Double-click resets the width
- **WHEN** the revealed sidebar is 400 points wide and the user double-clicks its trailing edge
- **THEN** it is 228 points wide, and so is a new window's sidebar

### Requirement: A revealed sidebar stays while its edge is dragged
While the user drags a revealed sidebar's trailing edge, the sidebar SHALL stay revealed wherever the pointer goes, even more than 75 points past it, where a pointer that only moves would hide it (`Revealing the hidden sidebar`). When the drag ends, it SHALL stay or slide out by where the pointer then is, as after any move.

#### Scenario: Dragging the edge past the sidebar
- **WHEN** the sidebar is revealed and the user drags its trailing edge outwards until the pointer is 200 points past the sidebar at its widest, then lets go
- **THEN** the sidebar stays revealed for as long as the button is down, and slides out when it's let go

#### Scenario: Letting go on the edge
- **WHEN** the sidebar is revealed and the user drags its trailing edge 50 points inwards and lets go
- **THEN** the sidebar stays revealed at its new width

### Requirement: The sidebar's controls with no tab
In a window with no tab (`spaces`, "A window with no tab"), the URL field SHALL show the search icon and "Search or Enter URL…", and clicking it SHALL open the command bar empty, for a new tab (`command-bar`). Back, forward and reload SHALL be dimmed and inert.

#### Scenario: The URL field
- **WHEN** a window shows no tab
- **THEN** the URL field shows the search icon and "Search or Enter URL…", and clicking it opens the command bar empty

#### Scenario: The navigation buttons
- **WHEN** a window shows no tab
- **THEN** back, forward and reload are dimmed, and clicking them does nothing
