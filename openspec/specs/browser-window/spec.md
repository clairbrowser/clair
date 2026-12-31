# browser-window Specification

## Purpose
Defines Clair's native browser window: which windows are native, how the window looks and hosts the page and DevTools, the native replacements for UI that lived in Chromium's window, and how Chromium's remaining UI, its bookmarks UI and unsupported features behave inside it.

## Requirements

### Requirement: Normal browser windows are native
Every normal browser window, including incognito and guest windows, SHALL be a native window drawn by the native layer, with no Chromium tab strip, toolbar, omnibox or bookmarks bar. Pop-up, app, Picture-in-Picture and undocked DevTools windows SHALL keep Chromium's own windows.

#### Scenario: Launching packaged Clair
- **WHEN** a user launches packaged Clair
- **THEN** each browser window it opens, restored or new, is the native window, and none shows Chromium's tab strip or toolbar

#### Scenario: Incognito window
- **WHEN** a user opens a new incognito window
- **THEN** it is the native window in a dark appearance, labelled as incognito in its sidebar with a crossed-out eye, and its tabs use the incognito profile

#### Scenario: A page opens a pop-up
- **WHEN** a page calls `window.open` with window features that make Chromium open a pop-up window
- **THEN** the pop-up opens in Chromium's own pop-up window

### Requirement: No Chromium browser window in packaged Clair
Packaged Clair SHALL never show Chromium's own browser window, and SHALL have no setting that brings it back. If `ClairUI.framework` is present but fails to load, Clair SHALL show an alert saying it couldn't start its interface, and quit without opening a window. Only a bare engine build, which has no native layer and isn't shipped, SHALL open Chromium's own window.

#### Scenario: Bare engine
- **WHEN** an engine build without the native layer opens a window
- **THEN** it is Chromium's standard window, and the browser works as ungoogled-chromium does

#### Scenario: Native layer fails to load
- **WHEN** packaged Clair is launched and its `ClairUI.framework` can't be loaded
- **THEN** an alert says Clair couldn't start its interface, and Clair quits without opening any browser window

### Requirement: Window layout
The native window SHALL have no title bar. The sidebar SHALL sit at its leading edge with the window controls in it, and the page SHALL sit in a card with rounded corners and a soft shadow, inset from the window's other edges. The sidebar and the window's background SHALL be one continuous translucent material.

#### Scenario: Default layout
- **WHEN** a native window opens with the sidebar shown
- **THEN** the close, minimize and zoom buttons sit at the top of the sidebar, and the page card is inset by about 10 points at the top, trailing and bottom edges, with no inset on the sidebar side

#### Scenario: Window not focused
- **WHEN** another window becomes key
- **THEN** the native window shows as inactive: the sidebar's glyphs and the window controls dim, as other macOS windows do, and the active tab's highlight stays as it was

### Requirement: Page shown in the card
The card SHALL show the active tab's page, resized with the window and the sidebar, and SHALL switch to the newly active tab's page as soon as the active tab changes. Hidden tabs' pages SHALL be reported to the page as hidden. When the active tab has a Peek, the card SHALL show the tab's page behind the Peek, as `peek` describes, and both pages SHALL be reported as visible.

#### Scenario: Switching tabs
- **WHEN** the user selects another tab
- **THEN** the card shows that tab's page, and the previous page reports `document.visibilityState` as `hidden`

#### Scenario: Resizing the window
- **WHEN** the user resizes the window
- **THEN** the page's viewport follows the card's size, with no stretched or stale frame left once resizing stops

#### Scenario: Tab with a Peek
- **WHEN** the active tab has a Peek
- **THEN** the card shows the tab's page behind the Peek, and both report `document.visibilityState` as `visible`

#### Scenario: Leaving a tab with a Peek
- **WHEN** the user selects another tab while a Peek shows
- **THEN** both the Peek's page and its parent's page report `document.visibilityState` as `hidden`

### Requirement: DevTools docked in the card
DevTools SHALL open docked inside the card by default, beside the page, on the side its dock setting names (right, bottom or left), with the page resized to the remaining space. Each tab SHALL keep its own DevTools, shown and hidden with the tab. Choosing DevTools' undock option SHALL move it to Chromium's own DevTools window, and docking it again SHALL bring it back into the card.

#### Scenario: Opening DevTools
- **WHEN** the user presses Opt+Cmd+I on a page with DevTools' default settings
- **THEN** DevTools opens inside the card to the right of the page, and the page's viewport narrows to the space left of it

#### Scenario: Switching tabs with DevTools open
- **WHEN** DevTools is docked in one tab and the user selects another tab without DevTools
- **THEN** the card shows only the other tab's page, and selecting the first tab again shows its page with DevTools docked

#### Scenario: Undocking DevTools
- **WHEN** the user chooses DevTools' undock-into-separate-window option
- **THEN** DevTools moves to its own window, and the page fills the card again

### Requirement: Window size and placement restored
A window restored at launch SHALL have the size, position, minimized and full-screen state Chromium's session restore records, as Chromium's window would. With restoring windows off, the one window SHALL have those of the window that was last active. A window with nothing recorded to go by SHALL open 1400 points wide and 880 tall, in the middle of the screen's usable area, or smaller on a screen with less room, 22 points from its edges.

#### Scenario: Relaunch with two windows
- **WHEN** restoring windows is on, and Clair relaunches after two native windows were open at different sizes
- **THEN** both windows reopen at their previous sizes and positions with their tabs

#### Scenario: Relaunch into one window
- **WHEN** it is off, and Clair relaunches after two native windows were open at different sizes
- **THEN** one window opens, at the size and position of the one that was last active

#### Scenario: First launch
- **WHEN** a new profile opens its first window on a screen with 1920 by 1050 usable points
- **THEN** the window is 1400 by 880 points, with as much room to its left as to its right and as much above as below

#### Scenario: First launch on a small screen
- **WHEN** a new profile opens its first window on a screen with 1440 by 800 usable points
- **THEN** the window is 1396 by 756 points, 22 points from each edge

### Requirement: Full screen
The native window SHALL support macOS full screen. When a page asks for full screen, as a video does, the page SHALL fill the screen alone, without the sidebar or card insets, and Esc SHALL end it. The notice saying so SHALL use the same popup as Copy URL, with the key drawn as a key cap labelled "esc", as in every notice the popup shows.

#### Scenario: Window full screen
- **WHEN** the user chooses View > Enter Full Screen
- **THEN** the window enters macOS full screen and keeps its sidebar state

#### Scenario: Top row in full screen
- **WHEN** the window is in macOS full screen with the sidebar shown and the toolbar off
- **THEN** the top row stays where it is in a window, and the hide-sidebar button moves to the sidebar's leading edge in place of the window controls

#### Scenario: Toolbar in full screen
- **WHEN** the window is in macOS full screen with the toolbar shown
- **THEN** the toolbar stays at the top of the card, with the sidebar toggle at its leading end

#### Scenario: Page full screen
- **WHEN** a page's video enters full screen
- **THEN** the video fills the screen with no sidebar, toolbar, card margin or rounded corners, and pressing Esc returns the window to its previous state

#### Scenario: Full-screen notice
- **WHEN** a page enters full screen
- **THEN** the popup in the card's top-trailing corner reads "To exit full screen, press [esc]", with esc as a key cap

### Requirement: The card in macOS full screen
In macOS full screen, the page card SHALL keep its margins, corners and shadow beside the shown sidebar, and fill the screen, square and without a shadow, while the sidebar is hidden. A split's panes SHALL keep the gap between them.

#### Scenario: Hiding the sidebar
- **WHEN** the window is in macOS full screen and the user hides the sidebar
- **THEN** the card grows to the screen's edges as the sidebar slides out, with square corners and no shadow

#### Scenario: Revealing the sidebar
- **WHEN** the user then rests the pointer on the screen's leading edge
- **THEN** the sidebar shows over the card, which stays as it is

### Requirement: Notice popup
Every notice in the popup at the card's top-trailing corner, Copy URL's and those below, SHALL show for the same time, about 5 seconds, and then hide by itself, unless it waits (`A notice that waits`). A new notice SHALL replace the one showing and show for the full time. A notice SHALL hide sooner only when a newer notice replaces it, when the user sends it away, or when what it describes ends, such as the full screen or the pointer lock it explains; that end SHALL hide only its own notice.

#### Scenario: One time for every notice
- **WHEN** the popup shows the full-screen notice, and later the zoom level
- **THEN** each stays for about 5 seconds

#### Scenario: A newer notice
- **WHEN** a notice has shown for 3 seconds and another one comes
- **THEN** the new one replaces it and stays for about 5 seconds

#### Scenario: Ending early
- **WHEN** the user leaves page full screen while its notice shows
- **THEN** the notice hides at once

#### Scenario: Ending after a newer notice
- **WHEN** the zoom level has replaced the full-screen notice and the user then leaves page full screen
- **THEN** the zoom level stays for the rest of its time

### Requirement: The popup's motion
The popup SHALL spring in from its top centre, from 40% of its size and with no fade, and leave by shrinking back there as it fades, in under a tenth of a second. A notice that replaces the one showing SHALL make the popup swell a little and settle. With Reduce Motion on, the popup SHALL only fade in and out, and SHALL NOT move for a new notice.

#### Scenario: A second message
- **WHEN** the popup shows "110%" and the user zooms in again
- **THEN** it reads "125%" and swells a little, in its place

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user presses Shift+Cmd+C
- **THEN** the popup fades in at its full size, and later fades out

### Requirement: A notice that waits
While the pointer is over a notice with a button, the notice SHALL stay, and SHALL have its full time again once the pointer leaves. A notice that asks for an answer (`protected-media`) SHALL stay until it's answered or closed with its close button. A notice of something under way (`page-capture`) SHALL stay until that ends, and SHALL have no close button.

#### Scenario: The pointer on a notice with a button
- **WHEN** "Copied Current URL" shows and the user rests the pointer on it for 10 seconds, then moves it off
- **THEN** the notice stays all that time, and hides about 5 seconds after the pointer left

#### Scenario: Something under way
- **WHEN** "Capturing Page…" shows and the capture takes 9 seconds
- **THEN** the notice stays all that time, and hides as the capture ends

#### Scenario: The pointer on a notice without a button
- **WHEN** the popup shows the zoom level and the pointer rests on it
- **THEN** it hides after about 5 seconds

### Requirement: Sending a notice away
A swipe with two fingers on a trackpad, or a drag, of 16 points on the popup, towards the window's edge beside it or up, SHALL send the popup away, unless it tells of something under way (`A notice that waits`). The page below SHALL NOT scroll with the swipe.

#### Scenario: Swiping a notice away
- **WHEN** a notice shows and the user swipes right with two fingers on it
- **THEN** it leaves at once, and the page doesn't scroll

#### Scenario: A notice of something under way
- **WHEN** "Capturing Page…" shows and the user swipes or drags it towards the window's edge
- **THEN** it stays where it is until the capture ends

#### Scenario: Dragging a notice away
- **WHEN** a notice shows and the user drags it up
- **THEN** it leaves at once

### Requirement: Hidden cursor notice
When a page locks the pointer outside page full screen, hiding the cursor, the popup in the card's top-trailing corner SHALL read "Your cursor is hidden. Press [esc] to show cursor.", as in Arc, with esc drawn as a key cap. Esc SHALL end the lock and show the cursor. In page full screen, the full-screen notice SHALL show instead.

#### Scenario: Page locks the pointer
- **WHEN** a page in the card locks the pointer after a click
- **THEN** the popup in the card's top-trailing corner reads "Your cursor is hidden. Press [esc] to show cursor." with esc as a key cap

#### Scenario: Esc shows the cursor
- **WHEN** a page holds the pointer lock and the user presses Esc
- **THEN** the lock ends, the cursor shows, and the hidden-cursor notice hides if it is still the one showing

#### Scenario: Pointer lock in page full screen
- **WHEN** a page in page full screen locks the pointer
- **THEN** the popup shows the full-screen notice, not the hidden-cursor one

### Requirement: Window full-screen notice
Whenever the window enters macOS full screen other than for a page, by View › Enter Full Screen, the green button, its shortcut or an extension, the popup SHALL read "To exit full screen, press [esc]", as in Arc.

#### Scenario: Entering from the menu
- **WHEN** the user chooses View › Enter Full Screen
- **THEN** the popup reads "To exit full screen, press [esc]" with esc as a key cap

#### Scenario: Entering from the green button
- **WHEN** the user clicks the window's green button
- **THEN** the same notice shows

### Requirement: Esc twice to leave full screen
In the window's own full screen, an Esc that nothing uses SHALL show "[esc] again to exit fullscreen" in the popup, and another while the popup shows that SHALL leave full screen. The page SHALL receive an Esc first. An Esc that the page uses, as to close a dialog of its own, or that Clair's interface does, as to close the command bar, find or a sheet, SHALL do only that and SHALL NOT count. Holding Esc SHALL NOT leave full screen.

#### Scenario: One press
- **WHEN** the window is in full screen with the focus on the page and the user presses Esc once
- **THEN** the page receives the Esc, the popup reads "[esc] again to exit fullscreen", and the window stays in full screen

#### Scenario: A second press
- **WHEN** the window is in full screen, with the focus on the page or in the sidebar, and the user presses Esc, then again 3 seconds later
- **THEN** the window leaves full screen

#### Scenario: A press after the notice has gone
- **WHEN** the user presses Esc, and again once the popup has hidden or shows something else, such as "Copied Current URL"
- **THEN** the window stays in full screen, and the popup again reads "[esc] again to exit fullscreen"

#### Scenario: The page uses the key
- **WHEN** a page cancels the Esc's `keydown`, or closes a dialog of its own with it, and the user presses Esc twice
- **THEN** the page gets both, the window stays in full screen, and the popup doesn't read "[esc] again to exit fullscreen"

#### Scenario: Esc closes the command bar
- **WHEN** the window is in full screen with the command bar open and the user presses Esc
- **THEN** the command bar closes, the window stays in full screen, and the popup doesn't show "[esc] again to exit fullscreen"

### Requirement: No download notice
A download that starts while the window or a page is in full screen, or while a page holds the pointer lock, SHALL NOT show a notice in the popup. A notice already showing SHALL stay as it was, and a notice the same change of mode brings SHALL show without mention of the download.

#### Scenario: Download in page full screen
- **WHEN** a page in page full screen starts a download
- **THEN** the popup shows no "Download started" notice, and the window stays in full screen

#### Scenario: Entering full screen with a download
- **WHEN** a page enters full screen while a download it started a moment ago is in progress
- **THEN** the popup reads "To exit full screen, press [esc]", with no mention of the download

### Requirement: Zoom notice
When the user changes a page's zoom, by View's zoom commands, their shortcuts or a pinch, the popup SHALL show the new level alone, such as "110%". Each further change SHALL show its level in the same popup.

#### Scenario: Zooming in
- **WHEN** a page is at 100% and the user presses Cmd+=
- **THEN** the popup in the card's top-trailing corner reads "110%"

#### Scenario: Zooming again
- **WHEN** the zoom popup shows "110%" and the user presses Cmd+= again
- **THEN** the same popup reads "125%"

### Requirement: Find in page
Cmd+F SHALL open a floating find field at the top-trailing corner of the card. It SHALL highlight matches as the user types, show the active match's position and the total, step through matches with Return, Shift+Return, Cmd+G and Shift+Cmd+G, and with ↓ and ↑ in the field, and close with Esc. ↓ and ↑ SHALL leave the insertion point where it is. Pressing Cmd+F while the field is open SHALL put the keyboard in the field and select its text, wherever the keyboard was.

#### Scenario: Finding text
- **WHEN** the user presses Cmd+F on a page containing "clair" three times and types "clair"
- **THEN** the field shows "1 of 3", the first match is selected, and Cmd+G moves to "2 of 3"

#### Scenario: Stepping with the arrow keys
- **WHEN** the field holds "clair" with its insertion point in the middle and shows "1 of 3", and the user presses ↓, then ↑
- **THEN** the field shows "2 of 3", then "1 of 3", and the insertion point stays

#### Scenario: Closing find
- **WHEN** the user presses Esc in the find field
- **THEN** the field closes, the highlights are cleared, and focus returns to the page

#### Scenario: Cmd+F with the field open
- **WHEN** the find field is open holding "clair", the user clicks in the page and presses Cmd+F
- **THEN** the keyboard is in the find field with "clair" selected, and typing replaces it

### Requirement: Copy URL from the menu bar
Edit SHALL offer Copy URL after Copy, on Shift+Cmd+C, as in Arc, copying the active tab's URL. Opt+Cmd+C SHALL still inspect an element. While there is a URL to copy, the shortcut SHALL act whatever the page does with the key, and the page SHALL NOT receive it. With none, as on a new tab page, the key SHALL go to the page as any other key. A page that holds the keyboard lock in full screen SHALL still receive it.

#### Scenario: Copying with the shortcut
- **WHEN** a page is focused and the user presses Shift+Cmd+C
- **THEN** the page's URL is on the pasteboard, Arc's "Copied Current URL" popup with a share button springs in at the card's top-trailing corner for about 5 seconds, and DevTools doesn't open

#### Scenario: A page that uses the shortcut
- **WHEN** a page handles Shift+Cmd+C and prevents its default, and the user presses Shift+Cmd+C with the page focused
- **THEN** the page's URL is on the pasteboard, and the page receives no key event for it

### Requirement: Clearing history
Clearing browsing data, history included, from Chromium's settings or history page SHALL work in a native window.

#### Scenario: Deleting all history
- **WHEN** the user deletes all browsing history from `chrome://settings/clearBrowserData`
- **THEN** the history is deleted and Clair keeps running

### Requirement: Link status
Hovering a link SHALL show its URL in a small capsule at the bottom-leading corner of the card. The capsule SHALL fade in once the pointer has rested on links for about half a second, and fade out about half a second after the pointer leaves them; moving to another link while it shows SHALL update it at once. While a Peek shows, the capsule SHALL show at the Peek's bottom-leading corner instead.

#### Scenario: Hovering a link
- **WHEN** the pointer rests on a link
- **THEN** after about half a second the link's URL fades in, in a capsule at the card's bottom-leading corner, and about half a second after the pointer leaves the link it fades out

#### Scenario: Hovering a link in a Peek
- **WHEN** the pointer rests on a link inside a Peek
- **THEN** the link's URL fades in at the Peek's bottom-leading corner

### Requirement: A long address in the link status
The link status SHALL be at most 528 points wide, with a longer address cut in its middle, until the pointer has been on the link for a second. It SHALL then grow at once to show the whole address, up to 8 points from the page's trailing edge, as far as it starts from the leading one. Another link SHALL start over.

#### Scenario: Resting on a long link
- **WHEN** the pointer rests on a link whose address is wider than 528 points, in a wide window
- **THEN** the capsule shows it cut in its middle, and a second after the pointer came to the link shows it whole

#### Scenario: Another long link
- **WHEN** a link's address shows whole and the pointer moves to another long link
- **THEN** the other address shows cut in its middle for a second

### Requirement: The link status's words are dimmer than the address
While a modifier key puts words around the address in the link status (`split-view`, `peek`), the words SHALL be dimmer than the address.

#### Scenario: Holding Option
- **WHEN** the link status shows and the user holds Option
- **THEN** "Open" and "in Split View" are grey around the address

### Requirement: Infobars
Infobars that Chromium attaches to a tab, such as the warning that the browser is being controlled by automated software or that an extension is debugging the browser, SHALL show as a bar at the top of that tab's card with their message, link and buttons, and SHALL act as Chromium's do. The infobars Chromium puts on every tab while a tab is shared SHALL NOT show (`Border around a shared tab`).

#### Scenario: Extension debugging the browser
- **WHEN** an extension attaches the debugger to a tab
- **THEN** a bar at the top of the card says that the extension started debugging the browser, and its cancel button detaches the debugger

### Requirement: Short confirmations
Short confirmations, "Copied Link", "Copied Links", "Cannot Add New Pane" and those Chromium shows as toasts, SHALL show in the notice popup, as its other notices do and one at a time with them, in a small capsule of the window's colour rather than the notices' tinted card.

#### Scenario: Copying a tab's link
- **WHEN** the user chooses Copy Link on a row
- **THEN** a "Copied Link" capsule springs in at the card's top-trailing corner and leaves after about 5 seconds

#### Scenario: A confirmation while a notice shows
- **WHEN** "Copied Current URL" shows and the user chooses Copy Link on a row
- **THEN** "Copied Link" takes its place

### Requirement: Crashed page
When a tab's page crashes or its renderer is killed, the card SHALL show a native view saying the page crashed, with a Reload button that reloads it.

#### Scenario: Renderer killed
- **WHEN** the user opens `chrome://crash` in a tab
- **THEN** the card shows that the page crashed with a Reload button, and Reload loads the tab's previous page again

### Requirement: Chromium bubbles placed in the native window
Chromium bubbles that remain, including permission prompts and page info, SHALL open attached to their control in the sidebar while it is shown, or to the card's top-leading corner while it is hidden or the window is in full screen. While the toolbar shows, they SHALL attach below their control in it instead, unless a page is in full screen. They SHALL work as they do in Chromium. Extension popups and the install and remove confirmations are not bubbles (`extensions`).

#### Scenario: Permission prompt with the sidebar shown
- **WHEN** the toolbar is off and a page asks for the user's location while the sidebar is shown
- **THEN** Chromium's permission prompt opens attached to the site controls in the sidebar, and choosing Allow grants the permission to the page

#### Scenario: Permission prompt with the sidebar hidden
- **WHEN** the toolbar is off and a page asks for the user's location while the sidebar is hidden
- **THEN** the prompt opens at the card's top-leading corner, fully on screen, and choosing Block denies the permission

#### Scenario: Extension popup with the sidebar hidden
- **WHEN** the toolbar is off and an extension opens its popup while the sidebar is hidden
- **THEN** the popup window opens at the card's top-leading corner, fully on screen

#### Scenario: Permission prompt with the toolbar shown
- **WHEN** the toolbar is shown and a page asks for the user's location, with the sidebar shown or hidden
- **THEN** Chromium's permission prompt opens below the toolbar's site-controls button, and choosing Allow grants the permission to the page

#### Scenario: Toolbar in window full screen
- **WHEN** the toolbar is shown, the window is in macOS full screen, and a page asks for the user's location
- **THEN** the prompt opens below the toolbar's site-controls button

#### Scenario: A site's own permission button
- **WHEN** the user presses a permission button that Chromium draws in the page, such as a video call's for the camera and the microphone
- **THEN** the page dims and Chromium's prompt opens over it, and if the page navigates or its tab closes meanwhile, the prompt goes with it

### Requirement: Dialogs and windows Chromium keeps
Tab-modal dialogs SHALL show over the card of the tab they belong to, including JavaScript alerts and confirms, HTTP authentication and print preview. While one has focus, the window's menu commands and their shortcuts, such as Close Tab, SHALL still reach the window, so a page that shows dialogs in a loop can't keep its tab open. File pickers SHALL open as sheets or panels of the native window. The task manager and profile picker SHALL open in Chromium's own windows.

#### Scenario: JavaScript alert
- **WHEN** a page calls `alert("hi")`
- **THEN** the alert shows over that tab's card, and dismissing it returns control to the page

#### Scenario: Closing a tab that alerts in a loop
- **WHEN** a page that asks before leaving shows alerts in a loop, and the user presses Cmd+W while an alert has focus
- **THEN** the tab closes without asking

#### Scenario: Tab-scoped dialog
- **WHEN** HTTPS-first can't upgrade a site the user opens and falls back to HTTP, asking first
- **THEN** its "Ask before HTTP" dialog shows over that tab's card, and Clair keeps running

### Requirement: Features the native window doesn't host
Chromium features with no place in the native window SHALL be unavailable rather than broken. Their menu items SHALL be hidden, and invoking them by shortcut, page API or extension API SHALL neither crash Clair nor leave UI behind. These include side panels, tab search, Chrome Labs, the EyeDropper, tab group UI, the app menu and the profile menu.

#### Scenario: Page asks for the EyeDropper
- **WHEN** a page calls `new EyeDropper().open()` after a click
- **THEN** the promise rejects, and Clair keeps running

#### Scenario: Tab search shortcut
- **WHEN** the user presses Shift+Cmd+A
- **THEN** nothing opens, and Clair keeps running

### Requirement: Dragging the window from the top of the page
While the preference is on, a drag that starts on the page within 60 points of its card's top SHALL move the window, unless the page keeps it. What lies above the page in the card, such as the toolbar, SHALL count towards the 60 points. In a split, each pane's page SHALL have the strip. The strip SHALL span the page's width, however far the page is scrolled and whatever its content. A drag that starts anywhere else on the page SHALL reach the page as before.

#### Scenario: Drag from empty space at the top of the page
- **WHEN** the user presses on empty space 20 points below the page's top edge and drags 40 points down and to the right
- **THEN** the window moves with the pointer, and the page's content doesn't scroll, select or change

#### Scenario: Sidebar hidden
- **WHEN** the sidebar is hidden and the user drags from empty space 20 points below the page's top edge
- **THEN** the window moves with the pointer

#### Scenario: Edge of the strip
- **WHEN** no toolbar shows and the user drags from empty space 58 points below the page's top edge, and then from 61 points below it
- **THEN** the first drag moves the window, and the second reaches the page and leaves the window in place

#### Scenario: Under the toolbar
- **WHEN** the toolbar shows, 32 points tall, and the user drags from empty space 26 points below the page's top edge, and then from 30 points below it
- **THEN** the first drag moves the window, and the second reaches the page and leaves the window in place

#### Scenario: The trailing pane
- **WHEN** the page is split and the user drags from empty space 20 points below the top edge of the trailing pane's page
- **THEN** the window moves with the pointer

#### Scenario: Tall page header
- **WHEN** the page has a 120-pixel header and the user drags from empty space in it 80 points below the page's top edge
- **THEN** the drag reaches the page and the window stays in place

#### Scenario: Drag from below into the strip
- **WHEN** the user presses on empty space 100 points below the page's top edge and drags up into the strip
- **THEN** the drag reaches the page and the window stays in place

#### Scenario: Scrolled page
- **WHEN** the page is scrolled down and the user drags from empty space 20 points below the page's top edge
- **THEN** the window moves with the pointer

#### Scenario: Inactive window
- **WHEN** another app is active and the user drags from the strip at the top of a Clair window's page, over empty space, text or a link
- **THEN** Clair becomes active, and the window comes forward and moves with the pointer

### Requirement: The page keeps drags under its own cursors
A press in the strip SHALL reach the page first. If the pointer shows any cursor other than the arrow when the press starts or when the drag begins, such as the I-beam over selectable text, the pointing hand over a link, or a cursor the page sets itself, the drag SHALL stay with the page and the window SHALL NOT move. So SHALL a drag from a scrollbar that can scroll. Elsewhere under the arrow cursor, the window SHALL move, whether or not the page handles the press.

#### Scenario: Selecting text at the top of the page
- **WHEN** the user drags across selectable text in the strip
- **THEN** the text is selected and the window doesn't move

#### Scenario: Dragging a link at the very top of the page
- **WHEN** the user drags a link 10 points below the page's top edge, where the window's title bar overlaps the page
- **THEN** the link is dragged as a link, as elsewhere on the page, and the window doesn't move

#### Scenario: Element with its own cursor
- **WHEN** an element in the strip sets `cursor: crosshair` and the user drags from it
- **THEN** the page receives the movement and the window doesn't move

#### Scenario: Dragging a scrollbar from the top
- **WHEN** the page is scrolled to its top, so its scrollbar's thumb is in the strip, and the user drags the thumb down
- **THEN** the page scrolls and the window doesn't move

#### Scenario: Scrollbar inside the page
- **WHEN** a frame or an element that scrolls has its scrollbar's thumb in the strip and the user drags the thumb
- **THEN** the frame or the element scrolls and the window doesn't move

#### Scenario: Drag from a button
- **WHEN** the user drags from a button in the strip that shows the arrow cursor
- **THEN** the window moves with the pointer

#### Scenario: Page that cancels the press under the arrow
- **WHEN** an element in the strip cancels `mousedown`, shows the arrow cursor, and the user drags from it
- **THEN** the window moves with the pointer, as in Arc

### Requirement: Clicks at the top of the page
Presses in the strip that don't move the window SHALL reach the page as anywhere else on it. A double-click in the strip SHALL go to the page and SHALL NOT zoom or minimize the window. Once the window has moved, the page SHALL receive the release, so it isn't left with the button held down.

#### Scenario: Clicking a link at the top of the page
- **WHEN** the user clicks a link in the strip without moving the pointer
- **THEN** the link opens as it would anywhere else on the page

#### Scenario: Double-clicking at the top of the page
- **WHEN** the user double-clicks empty space in the strip
- **THEN** the page receives the double-click, and the window keeps its size and place

#### Scenario: Page after the window moved
- **WHEN** the user drags the window from the strip, releases, and then moves the pointer over the page with no button pressed
- **THEN** the page receives ordinary pointer movement, with no text being selected and no element left pressed

### Requirement: Where the strip doesn't apply
The strip SHALL apply only to the page in the card. Native views over the page, such as the command bar, find, toasts, infobars and the revealed sidebar, docked DevTools, and the crashed-page view SHALL take presses as before. In window or page full screen, no press on the page SHALL move the window.

#### Scenario: Find field over the strip
- **WHEN** the find field is open over the top of the page and the user drags from it
- **THEN** the find field gets the press and the window doesn't move

#### Scenario: Full screen
- **WHEN** the window is in full screen and the user drags from the top of the page
- **THEN** the drag reaches the page and the window doesn't move

### Requirement: Window dragging preference
A preference, on by default and kept for the user across launches, SHALL turn dragging the window from the top of the page on and off for every native window, including incognito ones. A change SHALL apply to open windows at once. With it off, presses on the page SHALL reach the page as they did before this change, and no press on the page SHALL move the window, in key and inactive windows alike.

#### Scenario: Default
- **WHEN** Clair starts with no stored value for the preference
- **THEN** dragging from the top of the page moves the window

#### Scenario: Turned off
- **WHEN** the preference is turned off while a window is open and the user drags from empty space at the top of its page
- **THEN** the drag reaches the page and the window doesn't move, without relaunching Clair

#### Scenario: Turned off in an inactive window
- **WHEN** the preference is off, another app is active, and the user drags from the top of a Clair window's page
- **THEN** Clair becomes active, and the window doesn't move

### Requirement: Window controls stay in place
The close button SHALL sit at a fixed place near the sidebar's top leading corner, with the minimize and zoom buttons after it at the system's spacing. On macOS 27 that place SHALL be Arc's: 12 points from the sidebar's leading edge and 16 points from its top. The buttons SHALL stay there, without showing anywhere else even for a frame, when the window's title changes, the window becomes or stops being key, or the window is resized.

#### Scenario: Default place on macOS 27
- **WHEN** a native window opens with the sidebar shown on macOS 27
- **THEN** the close button reads 12 points from the sidebar's leading edge and 16 points from its top, as Arc's does

#### Scenario: Page title changes
- **WHEN** the active tab navigates to a page with a different title
- **THEN** the window controls keep their place

#### Scenario: Window loses and regains focus
- **WHEN** another window becomes key and then the native window becomes key again
- **THEN** the window controls dim and brighten in place without moving

#### Scenario: Window resized
- **WHEN** the user resizes the window from any edge
- **THEN** the window controls keep their place relative to the sidebar's top leading corner

### Requirement: Window controls follow the sidebar
The window controls SHALL move with the sidebar: they SHALL slide with it while it hides, shows or is revealed over the page, sit at the same place relative to the revealed sidebar's corner, and be hidden while the sidebar is hidden and not revealed ("Window controls in full screen" has the exception). Where the system can't move them while the sidebar moves, they SHALL instead be hidden during the motion and shown at their place once it ends, and Clair SHALL log that once per launch.

#### Scenario: Hiding the sidebar
- **WHEN** the user presses Cmd+S with the sidebar shown
- **THEN** the window controls slide out with the sidebar and are hidden once it is hidden

#### Scenario: Revealed sidebar
- **WHEN** the sidebar is hidden and the pointer rests on the window's leading edge
- **THEN** the window controls slide in with the revealed sidebar and sit at the same place relative to its top leading corner as in the shown sidebar

#### Scenario: System that can't move them during motion
- **WHEN** the sidebar hides, shows or is revealed on a macOS where the window controls can't follow it
- **THEN** the window controls are hidden while it moves, appear at their place once it stops, and Clair's log says once that they can't follow the sidebar on this macOS

### Requirement: Window controls in full screen
In full screen, the window's or a page's, the window controls SHALL be in the title bar macOS reveals while the pointer is at the top of the screen, with the sidebar shown or hidden. Over a page in full screen that title bar SHALL be opaque, in a colour of the system's. As the window leaves full screen with the sidebar hidden, they SHALL be hidden from the start.

#### Scenario: Window full screen with the sidebar hidden
- **WHEN** the window is in macOS full screen with the sidebar hidden and the user moves the pointer to the top of the screen
- **THEN** the title bar macOS reveals shows the window controls, over the top of the card

#### Scenario: Page full screen
- **WHEN** a video is in full screen and the user moves the pointer to the top of the screen
- **THEN** the title bar macOS reveals shows the window controls on an opaque bar, with none of the video behind them, and both go as the pointer leaves

#### Scenario: Leaving full screen
- **WHEN** the window leaves full screen with the sidebar hidden
- **THEN** no window controls show over the page, on the way or afterwards

### Requirement: New Incognito Window from the Dock with no windows
Clair's Dock menu SHALL offer New Incognito Window whether or not a window is open.

#### Scenario: No windows open
- **WHEN** the user closes every window, right-clicks Clair in the Dock and chooses New Incognito Window
- **THEN** an incognito window opens

### Requirement: Loading indicator
While the active tab loads a new document in its main frame (the state that shows stop), the window SHALL show Arc's loading indicator: a small capsule in the inset above the page card, centred on the card. As Arc's does, it SHALL run on time rather than on the load's progress: it pulses from the start of the load, then, if the load is still running after two pulses, widens into a track with a looping sweep.

#### Scenario: Loading a page
- **WHEN** the user opens a slow page in the active tab
- **THEN** a capsule pulses above the centre of the page card, widens into a sweeping track after about three seconds, and shrinks away once the page has loaded

#### Scenario: Sidebar hidden
- **WHEN** the sidebar is hidden and the active tab loads a page
- **THEN** the indicator shows above the centre of the card as it does with the sidebar shown

### Requirement: Loading indicator ends with the load
When the load ends, whether it finished, was stopped or failed, the loading indicator SHALL flash and shrink away, as Arc's does.

#### Scenario: Stopping a load
- **WHEN** the user clicks stop while a page loads
- **THEN** the indicator shrinks away

### Requirement: Loading indicator shows the active tab only
The loading indicator SHALL NOT show for frames loading on their own, same-document navigations or background tabs, nor in page full screen. Switching tabs SHALL show the newly active tab's state at once.

#### Scenario: Background tab loading
- **WHEN** a link opens in a background tab and loads there
- **THEN** the active tab's card shows no indicator

#### Scenario: Switching to a loading tab
- **WHEN** the user switches to a tab that is still loading
- **THEN** the indicator shows straight away

### Requirement: Windows restored at launch
With "When opening Clair, restore windows from previous session" (`settings-window`) off, as by default, Clair SHALL launch with one window on the Space last shown, on its tab last active, else on the most recently active open favorite, else with no tab (`spaces`, "A window with no tab") and the command bar open. With it on, Clair SHALL reopen each regular window, on the Space and tab it showed. Either way the Spaces' tabs come back in them, and incognito and guest windows SHALL NOT come back.

#### Scenario: Off, two windows
- **WHEN** the setting is off, and the user quits with one window showing "Work" and, last active, another showing "Travel", and relaunches
- **THEN** one window opens, showing "Travel" on the tab last active in it, with the command bar closed, and "Work" and "Travel" list the tabs they had and no other

#### Scenario: Off, an empty Space
- **WHEN** the setting is off, and the user quits with the window showing "Travel", which has no open tab, while no favorite's page is open, and relaunches
- **THEN** one window opens, showing "Travel" with no tab and the command bar open

#### Scenario: Off, an empty Space with an open favorite
- **WHEN** the setting is off, and the user quits with the window showing "Travel", which has no open tab, while the favorite "Mail" is open, and relaunches
- **THEN** one window opens, showing "Travel" on "Mail", with the command bar closed

#### Scenario: Off, the last Space another profile's
- **WHEN** the setting is off, and the user quits with the window showing "Work", a Space of a profile other than the one Clair starts with, on a tab "Docs", and relaunches
- **THEN** one window opens, showing "Work" on "Docs", with the command bar closed, even when that profile's tabs come back after the window has shown; once the user has typed in the command bar or shown a tab, the window stays where the user is

#### Scenario: On, two windows
- **WHEN** the setting is on, and the user quits with one window showing the tab "Docs" in "Work" and another showing "Maps" in "Travel", and relaunches
- **THEN** two windows open, one showing "Docs" in "Work" and the other "Maps" in "Travel"

#### Scenario: Never changed
- **WHEN** a user who never changed the setting quits with three windows open and relaunches
- **THEN** one window opens

#### Scenario: A blank window
- **WHEN** the user quits with a blank window open and relaunches
- **THEN** it comes back, or doesn't, as `blank-window`, "Blank windows after a relaunch", says, and its tabs are in no Space

### Requirement: A launch that opens a page
A launch that opens a page, such as a link from another app while Clair isn't running, SHALL show that page in its Space, as Arc does, in place of the tab the window showed or of no tab, whether windows are restored or not. The command bar SHALL stay closed.

#### Scenario: Off, launched by a link
- **WHEN** the setting is off, Clair isn't running, and the user opens a link from another app
- **THEN** Clair launches showing that page, with the command bar closed, and its Space lists no other new tab

#### Scenario: On, launched by a link
- **WHEN** the setting is on, and the user quits with a window showing the tab "Docs", then opens a link from another app
- **THEN** Clair launches showing that page, with "Docs" still listed

### Requirement: New tab pages aren't restored
A tab showing the new tab page when Clair quits SHALL NOT come back at the next launch, and a launch SHALL add no tab of its own. A restored window that showed one, or showed no tab, SHALL show its Space on the Space's most recently active restored tab; or, without one, on the profile's most recently active open favorite; or, with neither, with no tab and the command bar open. A window that held nothing else SHALL NOT come back.

#### Scenario: Two launches
- **WHEN** restoring windows is off, and the user launches Clair with no tabs, quits without opening a page, and launches again
- **THEN** the window shows no tab, and the Space lists none

#### Scenario: New tab pages left around
- **WHEN** the user quits with the tabs "Docs" and "Maps" in "Work" and a third tab opened on `chrome://newtab`, and relaunches
- **THEN** "Work" lists "Docs" and "Maps" and no third tab

#### Scenario: A restored window on a new tab page
- **WHEN** restoring windows is on, and the user quits with a window showing a tab opened on `chrome://newtab` in "Work", which also lists "Docs", and relaunches
- **THEN** the window comes back showing "Work" on "Docs", and "Work" lists "Docs" and no other tab

#### Scenario: A restored window on a new tab page in a Space with no other tab
- **WHEN** restoring windows is on, and the user quits with a window showing a tab opened on `chrome://newtab` in "Work", whose only other tabs are in "Home", while no favorite's page is open, and relaunches
- **THEN** the window comes back showing "Work" with no tab and the command bar open, and "Home" lists the tabs it had

### Requirement: Tabs always restored at launch
When Clair launches, it SHALL reopen the tabs that were open in regular windows when it quit: Today tabs, and pinned tabs and favorites whose pages were open (`pinned-tabs`). They SHALL come back until the user closes them or Clair closes them as idle (`tab-auto-close`), with no setting to start without them: `chrome://settings` SHALL NOT show Chromium's "On startup" section, and a startup choice an extension or a stored preference makes SHALL be ignored. Incognito tabs SHALL NOT come back.

#### Scenario: Quit and relaunch
- **WHEN** a user who never changed a setting quits Clair with several tabs open and launches it again
- **THEN** those tabs are open again

#### Scenario: No "On startup" section
- **WHEN** the user opens `chrome://settings`
- **THEN** it has no "On startup" section

#### Scenario: A startup choice made elsewhere
- **WHEN** Chromium's startup preference is stored as "Open the New Tab page", or an extension sets startup pages, and the user quits with tabs open and relaunches
- **THEN** those tabs are open again, and no startup page opens

#### Scenario: After a crash
- **WHEN** Clair crashes with tabs open and is launched again
- **THEN** the tabs reopen

#### Scenario: Open pins
- **WHEN** the user quits with a pinned tab and a favorite open, and relaunches
- **THEN** both are open again, and the pinned tabs and favorites that weren't open are listed, still not open

#### Scenario: Tabs idle past the chosen time
- **WHEN** "Automatically close unpinned tabs" is 24 hours, and the user quits with a Today tab last shown 20 hours earlier and relaunches 5 hours later
- **THEN** the tab is restored and then closes shortly after the launch, and the restored tabs that aren't idle for 24 hours, and the pinned tabs and favorites, stay open

#### Scenario: A blank window's tabs
- **WHEN** the setting to restore windows is off, and the user quits with tabs open in a blank window and relaunches
- **THEN** those tabs aren't open again (`blank-window`, "Blank windows after a relaunch")

### Requirement: Reopening with no window open
With no window open that isn't incognito, guest or blank, clicking the Dock icon, File › New Window (Cmd+N) and Restore Last Closed Tab (Cmd+Shift+T, but see `blank-window`) SHALL open one window as a launch with restoring windows off does ("Windows restored at launch"): on the Space last shown, on its tab last active, with the tabs the last window kept (`spaces`, "Closing a window keeps its tabs") in their Spaces, and with no tab when its Space has none to show.

#### Scenario: Dock icon
- **WHEN** the last window closes showing "Docs" in "Work", and the user clicks the Dock icon
- **THEN** one window opens showing "Work" on "Docs", with the command bar closed

#### Scenario: Cmd+N
- **WHEN** the last window closes showing "Docs" in "Work", and the user presses Cmd+N
- **THEN** one window opens showing "Work" on "Docs", and "Work" lists no other tab

#### Scenario: The window showed a pinned tab
- **WHEN** the last window closes showing the pinned tab "Spec" in "Work", which also lists the Today tab "Docs", and the user reopens it
- **THEN** the window shows "Work" on "Docs", and "Spec" is listed, not open

#### Scenario: Nothing kept in the Space
- **WHEN** the last window closes showing "Work", whose only open pages were pinned tabs, and the user reopens it
- **THEN** the window shows "Work" with no tab and the command bar open

#### Scenario: Cmd+Shift+T
- **WHEN** the user closes the tab "Old", then the last window, which lists "Docs", and presses Cmd+Shift+T twice
- **THEN** the first press opens the window with "Docs" and without "Old", and the second brings "Old" back, and "Docs" is listed once

#### Scenario: An incognito window is still open
- **WHEN** the last regular window closes while an incognito window is open, and the user presses Cmd+N
- **THEN** a regular window opens with the Today tabs the closed window kept

#### Scenario: Something closed in a blank window since
- **WHEN** the user closes the last regular window, then a tab of an open blank window, and presses Cmd+Shift+T twice
- **THEN** the first press brings the tab back in the blank window, and the second opens the regular window (`blank-window`, "Restoring with no regular window open")

### Requirement: A window opened for a page keeps the last window's tabs
With no window open that isn't incognito, guest or blank, anything else that opens a window for a page, such as a link from another app, a History item or New Tab, SHALL show that page as it does today, and the tabs the last window kept SHALL come back in their Spaces behind it, without taking the window from that page and without a second window.

#### Scenario: A link from another app
- **WHEN** the last window, which listed "Docs" in "Home", is closed, and the user opens a link from another app that a link rule sends to "Work"
- **THEN** one window opens showing "Work" on the link's page, and "Home" lists "Docs"

#### Scenario: Restoring windows is on
- **WHEN** "When opening Clair, restore windows from previous session" is on, the last window is closed, and the user opens a link from another app
- **THEN** one window opens, not two

### Requirement: Tabs restored after a quit with no window open
When Clair quit with no window open that isn't incognito, guest or blank, the next launch SHALL reopen the tabs the last window kept when it closed (`spaces`, "Closing a window keeps its tabs"): its Today tabs and Today splits, of every profile, and no pinned tab's or favorite's page. A later quit with a window open SHALL restore open pinned tabs and favorites as usual ("Tabs always restored at launch").

#### Scenario: Quit with no window open
- **WHEN** the user closes the last window, which listed the Today tab "Docs" and showed the open pinned tab "Spec", quits and relaunches
- **THEN** one window opens with "Docs" open, and "Spec" listed, not open

#### Scenario: Quit with no window open, tabs of two profiles
- **WHEN** the user closes the last window, which opened Today tabs in "Home" and in "Work", a Space of another profile, quits and relaunches
- **THEN** one window opens, and "Home" and "Work" list the Today tabs they had

#### Scenario: A later quit with a window open
- **WHEN** the user closes the last window, reopens it, opens the pinned tab "Spec", quits and relaunches
- **THEN** "Spec" is open again

### Requirement: Both pages of a split are visible
When the active tab is in a split, the page area SHALL show both tabs' pages in their panes (`split-view`), each resized with its pane, and both SHALL be reported to the page as visible. Selecting a tab outside the split SHALL report both as hidden.

#### Scenario: A split
- **WHEN** the window shows a split
- **THEN** both panes' pages report `document.visibilityState` as `visible`

#### Scenario: Leaving the split
- **WHEN** the user selects a tab outside the split
- **THEN** both of the split's pages report `document.visibilityState` as `hidden`

### Requirement: Find takes text from the page and the system
When text is selected in the page, Cmd+F SHALL put the selection, without the white space at its ends, in the find field, all selected, and show its matches without scrolling the page, when what is left is 1 to 250 UTF-16 code units long, Chromium's own limit, unless the field is open and holds text the user typed. Text that another app puts on the system's find pasteboard while the field is open SHALL replace the field's text.

#### Scenario: Cmd+F with text selected
- **WHEN** the user selects the word "clair" in a page that contains it three times and presses Cmd+F
- **THEN** the find field opens holding "clair", all selected, with its count out of 3, and the page doesn't scroll

#### Scenario: Cmd+F after typing in the field
- **WHEN** the find field is open, the user has typed "arc" in it, selects "clair" in the page and presses Cmd+F
- **THEN** the field still holds "arc", selected

#### Scenario: Cmd+F after emptying the field
- **WHEN** the find field is open, the user has typed "arc" in it and deleted it, selects "clair" in the page and presses Cmd+F
- **THEN** the field holds "clair", all selected

### Requirement: Find keeps the keyboard's place across tabs
Switching to a tab whose find field is open SHALL show the field and leave the keyboard where that tab had it: in the page, or in the field.

#### Scenario: Returning to a tab left with the keyboard in its page
- **WHEN** find is open in two tabs, the user clicks in the first tab's page, switches to the second tab and then back
- **THEN** the find field shows in the first tab, the keyboard is in its page, and typing doesn't change the field

#### Scenario: Returning to a tab left with the keyboard in find
- **WHEN** find is open in two tabs, the keyboard is in the first tab's find field, and the user switches to the second tab and then back
- **THEN** the keyboard is in the first tab's find field

### Requirement: Window contents follow the window's size
At every size the window can take, from its minimum up, the sidebar, the page and each control SHALL be laid out whole: none cut off by the window's edge, none overlapping another except what a requirement shows over the page (a revealed sidebar, a Peek, the command bar, find, a notice), and text cut short only with an ellipsis. While the window is resized, its contents SHALL follow in step, the page taking the change.

#### Scenario: Smallest window
- **WHEN** the user drags a window with the sidebar at its default width and the toolbar shown down to its smallest size
- **THEN** the sidebar keeps its width, the page card keeps its margins, and no control overlaps another or leaves the window

#### Scenario: Widening the window
- **WHEN** the user drags the trailing edge outwards of a window whose sidebar is at its chosen width
- **THEN** the sidebar keeps its width, and the page card widens with the window as it moves

#### Scenario: Smallest window with a split
- **WHEN** the window shows a split and the user drags it down to its smallest size
- **THEN** both panes keep their ratio and their headers, each header leaves controls out as `page-toolbar` and `split-view` describe, with no button cut or overlapping, and neither pane overlaps the sidebar or the other pane

#### Scenario: Revealed sidebar
- **WHEN** the sidebar is hidden and revealed over the page in a window at its smallest size
- **THEN** the sidebar lies over the page as `sidebar` describes, and the page keeps its size under it

#### Scenario: A longer language
- **WHEN** Clair runs in a language whose text is longer than English and shows a label beside controls in the sidebar or a header
- **THEN** the label takes the room the controls leave and is cut short with an ellipsis, and no control is pushed out of its row

### Requirement: The sidebar keeps its width in a narrow window
The docked sidebar SHALL keep its chosen width as the window narrows, down to the window's smallest size, 500 by 300 points: only the page SHALL shrink. A sidebar the smallest window has no room for beside the card's margins, one wider than 480 points, SHALL give up the rest and return to the chosen width as the window widens, and the chosen width SHALL stay the one new windows open with.

#### Scenario: Narrowing the window
- **WHEN** the sidebar is 400 points wide and the user drags the window down to its smallest size
- **THEN** the sidebar stays 400 points wide, and the page's card is 90 points wide

#### Scenario: Widest sidebar in the smallest window
- **WHEN** the sidebar is at its widest, 500 points, and the user drags the window down to its smallest size
- **THEN** the sidebar is 480 points wide, and the card's margins stay

#### Scenario: Widening again
- **WHEN** the user then widens that window until the sidebar's chosen width fits beside the page
- **THEN** the sidebar is back at its widest, and widening further widens only the page

#### Scenario: New window
- **WHEN** a small window had no room for all of the sidebar's width and the user opens a new window wide enough for it
- **THEN** the new window's sidebar has the chosen width, not the narrowed one

#### Scenario: Dragging the edge in a small window
- **WHEN** the user drags the sidebar's edge outwards in a window at its smallest size
- **THEN** the sidebar stops widening at 480 points

### Requirement: Top row follows the window controls
The sidebar's top-row buttons SHALL be vertically centred on the window controls, and the first of them SHALL start after the zoom button, wherever the system draws the window controls and whatever their size and spacing. The sidebar SHALL NOT narrow so far that the compact top row reaches the zoom button. While the toolbar shows, the top row SHALL hold no buttons, only the window controls; beside a developer mode page it SHALL hold what `developer-mode` says.

#### Scenario: Wherever the window controls are
- **WHEN** a native window opens with the sidebar shown and the toolbar off, wherever the system draws the window controls
- **THEN** the top-row buttons are centred on the window controls' centre line, and the hide-sidebar button starts after the zoom button, clear of it

#### Scenario: Narrowest sidebar
- **WHEN** the toolbar is off and the user drags the sidebar's edge as far left as it goes
- **THEN** the compact top row's back button starts after the zoom button

#### Scenario: Toolbar shown
- **WHEN** a native window opens with the sidebar and the toolbar shown
- **THEN** the sidebar's top row shows the window controls at their place and no buttons

#### Scenario: A developer mode page with the toolbar on
- **WHEN** the toolbar is on and a developer mode page shows beside the sidebar at its narrowest
- **THEN** the compact top row shows, centred on the window controls, and its back button starts after the zoom button

### Requirement: Chromium bubbles over a Peek
While a Peek shows its own toolbar (`page-toolbar`), Chromium's bubbles SHALL attach below their control in that toolbar, not in the tab's toolbar behind the Peek.

#### Scenario: Permission prompt from a Peek
- **WHEN** a Peek shows its toolbar and its page asks for the user's location
- **THEN** Chromium's permission prompt opens below the site-controls button in the Peek's toolbar, and choosing Allow grants the permission to the Peek's page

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

### Requirement: Loading indicator over the toolbar
In macOS full screen with the sidebar hidden, where the card fills the screen and the loading indicator lies over the toolbar, the indicator SHALL be black on a light toolbar and white on a dark one (`page-toolbar`, "Light and dark toolbars"). Elsewhere it SHALL be black in Light Mode and white in Dark Mode, as the inset it lies in.

#### Scenario: A dark page in full screen
- **WHEN** the window is in macOS full screen in Light Mode with the sidebar hidden, and a page with a black toolbar reloads
- **THEN** the loading indicator is white
