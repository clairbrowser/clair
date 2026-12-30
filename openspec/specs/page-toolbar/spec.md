# page-toolbar Specification

## Purpose

Defines the toolbar that Clair shows above the page, on by default, in place of the browser controls in the sidebar: its preference and how it's changed, what it holds and where, how it moves the window, and where popups attach to its controls. It follows Arc's "Show as Toolbar" layout.

## Requirements

### Requirement: Toolbar preference
A preference, kept for the user across launches, SHALL choose between showing the toolbar above the page and keeping the browser controls in the sidebar, for every native window, incognito and guest windows included. It SHALL be on when no value is stored. A change SHALL apply to every open window at once, without relaunching Clair.

#### Scenario: Default
- **WHEN** Clair starts with no stored value for the preference and opens a window
- **THEN** the window shows the toolbar above the page

#### Scenario: Turned off with windows open
- **WHEN** two windows are open and the user turns the toolbar off in one of them
- **THEN** both windows show the browser controls in the sidebar instead, and a window opened afterwards does too

#### Scenario: Kept across launches
- **WHEN** the user turns the toolbar off, quits and relaunches Clair
- **THEN** the windows open without the toolbar

### Requirement: Toolbar placement
The toolbar SHALL sit inside the card, across its top, as tall as its controls need at the system's regular control size, with a line of about 5% black, or 8% white on a dark toolbar, at its bottom edge, over the page's top row. The page SHALL fill the card below the toolbar. The card's own frame SHALL be the same with the toolbar shown or not. It SHALL show in window full screen and hide while a page is in full screen.

#### Scenario: Toolbar shown
- **WHEN** a window shows the toolbar with the sidebar shown
- **THEN** the card has the frame it has without the toolbar, the toolbar spans its top edge to edge, and the page's viewport starts at the toolbar's bottom edge, its top row under the toolbar's line

#### Scenario: Page with a coloured header
- **WHEN** the active page starts with an orange header
- **THEN** the line below the toolbar darkens the page's top row slightly

#### Scenario: Page full screen
- **WHEN** a video on the page enters full screen
- **THEN** the toolbar is hidden and the video fills the screen, and the toolbar returns when full screen ends

### Requirement: Toolbar controls
The toolbar SHALL hold, from its leading edge, the sidebar toggle, back, forward and reload, and the host in the middle. At its trailing end it SHALL hold the split button (`split-view`) nearest the card's edge, as in Arc, then to its left the site-controls button, the pinned extensions and the permission indicators. Both groups SHALL be evenly spaced, alike, with the same margin from the card's edges, and every control SHALL be vertically centred in the toolbar.

#### Scenario: Leading controls
- **WHEN** a window shows the toolbar, with the sidebar shown or hidden
- **THEN** the sidebar toggle, back, forward and reload sit at the toolbar's leading end in that order, evenly spaced, in the same place relative to the card's leading edge

#### Scenario: Trailing controls
- **WHEN** the active tab shares the screen and two extensions are pinned
- **THEN** from the trailing end, the toolbar shows the split button, the site-controls button, the second and first pinned extensions and the screen-sharing indicator, in that order, evenly spaced, with the split button as far from the card's trailing edge as the sidebar toggle is from its leading edge

#### Scenario: A tab using the camera
- **WHEN** the active tab uses the camera, the microphone and the user's location, with the sidebar shown or hidden
- **THEN** the toolbar shows no indicator for any of them

### Requirement: Same controls in the toolbar or the sidebar
The toolbar's controls SHALL be the sidebar's browser controls, moved: its host is the URL field, and its toggle, back, forward, reload, indicators, pinned extensions and site-controls button are the sidebar's. Every requirement on those controls in other capabilities, including their behaviour, tooltips, VoiceOver labels, highlights, menus and what they act on while a Peek shows, SHALL apply wherever they show.

#### Scenario: History menu in the toolbar
- **WHEN** the toolbar is shown and the user right-clicks its back button after visiting two pages
- **THEN** the history menu opens under the button, as it does from the sidebar

#### Scenario: Reload in the toolbar
- **WHEN** the toolbar is shown and the active tab starts loading a page
- **THEN** the toolbar's reload shows as stop until loading ends, as the sidebar's does

### Requirement: Peek covers the toolbar
While a Peek shows, the toolbar SHALL stay part of the parent page's card: it SHALL shrink and wash out with the parent page behind the Peek, as in Arc. A click on it SHALL close the Peek, as a click on the rest of the washed page does.

#### Scenario: Opening a Peek
- **WHEN** the toolbar is shown and a Peek opens over the active tab
- **THEN** the toolbar shrinks and washes out with the parent page, behind the Peek

#### Scenario: Clicking the washed toolbar
- **WHEN** a Peek shows and the user clicks the washed toolbar
- **THEN** the Peek closes, and nothing in the toolbar runs

### Requirement: The Peek's own toolbar
While the toolbar preference is on, a Peek SHALL have its own toolbar across the top of its card. It SHALL hold back, forward and reload at the same places relative to the Peek's leading edge as the tab's toolbar, and the link icon and host centred on the Peek, all acting on the Peek's page. It SHALL have no sidebar toggle, indicators or split button.

#### Scenario: Peek with the toolbar on
- **WHEN** the toolbar is shown and the user Shift+clicks a link to `iana.org`
- **THEN** the Peek's card starts with a toolbar showing back, forward, reload, `iana.org` centred on the Peek and the site-controls button, and the Peek's page is below it

#### Scenario: Going back in a Peek
- **WHEN** the user follows a link inside a Peek and clicks the Peek toolbar's back button
- **THEN** the Peek's page goes back, and the tab's page stays as it was

#### Scenario: Peek with the toolbar off
- **WHEN** the toolbar preference is off and a Peek opens
- **THEN** the Peek has no toolbar, and the sidebar's controls act on the Peek's page

### Requirement: Host in the toolbar
The toolbar SHALL show the active tab's host as the URL field shows it, centred on the card, with a link icon before it that copies the URL and shows "Copied Current URL" as Copy URL does. While the page is not secure, as without HTTPS or with a certificate error, the red not-secure icon SHALL show between the link icon and the host. Clicking the host SHALL open the command bar, centred in the window as usual.

#### Scenario: Centred host
- **WHEN** the toolbar is shown on `https://example.com/`
- **THEN** the text `example.com` is centred on the card, with the link icon before it

#### Scenario: Page that isn't secure
- **WHEN** the toolbar is shown on `http://example.com/`
- **THEN** the toolbar shows the link icon, the red not-secure icon and `example.com`, in that order, with the text centred on the card

#### Scenario: Hovering the host
- **WHEN** the pointer rests on the host
- **THEN** a rounded, darker background shows behind the host text, as in Arc

#### Scenario: Clicking the host
- **WHEN** the user clicks the host
- **THEN** the command bar opens in the middle of the window, holding the tab's full URL, all selected

#### Scenario: Copying from the link icon
- **WHEN** the user clicks the link icon before the host
- **THEN** the tab's URL is on the pasteboard, and the "Copied Current URL" popup shows

### Requirement: The host's tooltip
Resting the pointer on the toolbar's host SHALL show the page's whole URL, without a user name or password, in a tooltip that goes along with the pointer. The tooltip SHALL be as wide as Clair's others at most, over up to ten lines. The placeholder SHALL have none.

#### Scenario: Whole URL
- **WHEN** the toolbar shows `example.com` for `https://example.com/docs?page=2`, and the pointer rests on the host and then moves along it
- **THEN** a tooltip reads `https://example.com/docs?page=2` and moves with the pointer until it leaves the host

#### Scenario: A long URL
- **WHEN** the pointer rests on the host of a page whose URL is far longer than the toolbar
- **THEN** the tooltip shows the URL over several lines, on the screen

### Requirement: Full URL in the toolbar
While the full URL preference (`settings-window`, "Full URL toggle") and the toolbar preference are both on, the toolbar, a split's pane headers and the Peek's toolbar SHALL show a web page's full URL in place of its host, from its scheme to its fragment, without a user name or password. The host SHALL keep its colour and the rest SHALL be dimmed. The sidebar's URL field SHALL keep showing the host.

#### Scenario: Full URL
- **WHEN** the preference is on and the toolbar is shown on `https://www.example.com/docs?page=2`
- **THEN** the toolbar shows `https://www.example.com/docs?page=2`, centred on the card, with `https://www.` and `/docs?page=2` dimmed

#### Scenario: User name and password
- **WHEN** the preference is on and the page's URL is `https://user:secret@example.com/`
- **THEN** the toolbar shows `https://example.com/`

#### Scenario: Toolbar off
- **WHEN** the full URL preference is on, the toolbar is off, and the window shows a split
- **THEN** each pane's header shows its page's host

#### Scenario: New tab page
- **WHEN** the preference is on and the active tab shows the new tab page
- **THEN** the toolbar shows "Search or Enter URL…"

### Requirement: Full URL from the toolbar's menu
The toolbar's context menu SHALL offer "Show Full URL", as in Arc, reading "Hide Full URL" while the full URL preference is on. Choosing it SHALL change that preference, which Settings › Advanced shows too, for every open window at once.

#### Scenario: Showing it
- **WHEN** the toolbar shows a page's host and the user right-clicks it and chooses "Show Full URL"
- **THEN** every window's toolbar shows its page's full URL, the toggle in Settings › Advanced is on, and the menu's item reads "Hide Full URL"

#### Scenario: Hiding it
- **WHEN** the user then chooses "Hide Full URL"
- **THEN** every window's toolbar shows its page's host, and the toggle is off

### Requirement: A long URL in the toolbar
A full URL too long for the room between the toolbar's controls SHALL be cut at its end with an ellipsis. The toolbar SHALL leave a control out only when the URL's part up to the end of the host would come too close to it, in the order of "Toolbar in a narrow window".

#### Scenario: Long URL
- **WHEN** the preference is on, two extensions are pinned, and a page whose URL is longer than the toolbar shows in a wide window
- **THEN** the toolbar shows every control, and the URL with its end cut, centred on the card

#### Scenario: Narrow window
- **WHEN** that window is narrowed until the controls would touch the URL's host, and then widened again
- **THEN** the toolbar leaves controls out as it does for a host, with the host whole, and takes each back once there is room for it beside the host

### Requirement: Toolbar buttons always shown
The toolbar's buttons, the site-controls button included, SHALL always show, not only while the pointer is over the sidebar.

#### Scenario: Pointer over the page
- **WHEN** the toolbar is shown and the pointer is over the page
- **THEN** the site-controls button shows

### Requirement: Pinned extensions in the toolbar
The toolbar SHALL show the pinned extensions as a single row of icon tiles, in their pinned order, before the site-controls button, each with its badge and with a rounded highlight under the pointer, as in Arc. The toolbar SHALL show no tile while none is pinned.

#### Scenario: Pinned extension with a badge
- **WHEN** the toolbar is shown and a pinned extension sets its badge text to "1"
- **THEN** its tile in the toolbar shows a "1" badge at its bottom-trailing corner

#### Scenario: Pinned extension
- **WHEN** the toolbar is shown and the user clicks a pinned extension's tile whose action has a popup
- **THEN** the popup window opens at the card's top-trailing corner, over the toolbar, as `extensions` defines

### Requirement: Toolbar in a narrow window
When a control would come too close to the host centred on the card, the toolbar SHALL leave controls out on that side, as Arc does: at its trailing end the pinned extensions, starting with the one farthest from the site-controls button; at its leading end reload together with the link icon. The host SHALL stay centred, and SHALL be truncated only once the side that's too close has nothing left to leave out. Left-out extensions SHALL stay reachable from the Site Control Center.

#### Scenario: Leading side first
- **WHEN** two extensions are pinned, the sidebar is shown, and the window is narrowed until the leading group would touch the host while the trailing group still has room
- **THEN** the toolbar leaves out reload and the link icon, keeps both extensions, and shows the host whole, centred on the card

#### Scenario: One extension too many
- **WHEN** two extensions are pinned, the sidebar is shown, and the window is narrowed further, until the trailing group would touch the host
- **THEN** the toolbar leaves out the extension farther from the site-controls button and keeps the other, with the host still centred on the card

#### Scenario: Sidebar hidden
- **WHEN** two extensions are pinned and the user hides the sidebar of a window whose toolbar had left controls out, so that the card is wide enough for all of them again
- **THEN** the toolbar shows every control, with the host whole and centred on the card

#### Scenario: Left-out extension
- **WHEN** the toolbar has left out a pinned extension and the user opens the Site Control Center
- **THEN** the extension's tile is in its grid and runs its action

### Requirement: Sidebar toggle leads the toolbar
While the toolbar shows, the sidebar toggle SHALL be its first control, with the sidebar shown or hidden. The sidebar's top row SHALL then hold only the window controls. Over a developer mode page, where the developer bar shows instead, `developer-mode` SHALL say where the toggle is. The toggle's tooltip SHALL read "Hide sidebar" while the sidebar is shown and "Show sidebar" while it's hidden, with ⌘S.

#### Scenario: Sidebar shown
- **WHEN** a window shows the toolbar and the sidebar
- **THEN** the sidebar's top row shows only the window controls, and the toggle leads the toolbar

#### Scenario: Hiding from the toolbar
- **WHEN** the user clicks the toolbar's sidebar toggle
- **THEN** the sidebar hides, the card grows towards the leading edge, and the toggle stays first in the toolbar

#### Scenario: Going to a developer mode page
- **WHEN** the toolbar and the sidebar are shown and the user goes from a regular page to `http://localhost:3000/`
- **THEN** the toggle moves to the sidebar's top row, and back into the toolbar as the user returns to the regular page

### Requirement: Revealed sidebar over the toolbar
While the toolbar shows, the hidden sidebar revealed over the page SHALL cover the toolbar's leading end, toggle included, as in Dia. Its top row SHALL hold only the window controls, with no sidebar toggle. Cmd+S and View › Show Sidebar SHALL dock it.

#### Scenario: Revealing
- **WHEN** the toolbar is shown, the sidebar is hidden, and the pointer rests on the window's leading edge
- **THEN** the sidebar slides in over the toolbar's leading end, and its top row shows the window controls and no toggle

#### Scenario: Docking
- **WHEN** the sidebar is revealed over the toolbar and the user presses Cmd+S
- **THEN** the sidebar docks, and the toolbar's toggle shows again at its leading end

### Requirement: Moving the window from the toolbar
Dragging the toolbar's blank areas SHALL move the window, whatever the window dragging preference, and double-clicking them SHALL act as a double-click on a title bar, zooming the window by default, as in Arc. Its controls SHALL take presses as buttons.

#### Scenario: Dragging the toolbar
- **WHEN** the user drags from blank space in the toolbar between reload and the host
- **THEN** the window moves with the pointer

#### Scenario: Preference off
- **WHEN** the window dragging preference is off and the user drags from blank space in the toolbar
- **THEN** the window moves with the pointer

#### Scenario: Double-click
- **WHEN** the user double-clicks blank space in the toolbar
- **THEN** the window zooms

#### Scenario: Clicking reload
- **WHEN** the user presses reload in the toolbar and moves the pointer slightly before releasing
- **THEN** the page reloads and the window doesn't move

### Requirement: Page-top strip below the toolbar
While the toolbar shows, the strip at the top of the page that moves the window (`browser-window`) SHALL start at the page's top edge below the toolbar and end 60 points below the card's top, so it's 28 points tall under a 32-point toolbar. It SHALL NOT reach into the toolbar.

#### Scenario: Below the toolbar
- **WHEN** the toolbar is shown, the window dragging preference is on, and the user drags from empty space 20 points below the toolbar's line
- **THEN** the window moves with the pointer

#### Scenario: Below the strip
- **WHEN** the toolbar is shown and the user drags from empty space 35 points below the toolbar's line
- **THEN** the drag reaches the page and the window stays in place

### Requirement: Turning the toolbar on and off
View SHALL offer "Hide Toolbar", reading "Show Toolbar" while the toolbar is off, with ⇧⌘D, as in Arc. While the toolbar shows, right-clicking it, on its host or a blank area, SHALL open a menu with Copy URL, "Show Full URL" and "Hide Toolbar". While it's off, the sidebar's URL field SHALL have one with Copy URL and "Show as Toolbar", and a split's pane headers only Copy URL. The toolbar's buttons SHALL keep their own menus. Each of the "Toolbar" items SHALL change the toolbar preference.

#### Scenario: Menu bar
- **WHEN** the toolbar is shown and the user presses ⇧⌘D
- **THEN** the toolbar hides, the sidebar shows the browser controls, and View's item reads "Show Toolbar"

#### Scenario: Toolbar's context menu
- **WHEN** the toolbar is shown and the user right-clicks its host, or blank space in it
- **THEN** the menu offers Copy URL, "Show Full URL" and "Hide Toolbar", in that order

#### Scenario: A pane header with the toolbar off
- **WHEN** the toolbar is off, the window shows a split, and the user right-clicks a pane header's host
- **THEN** the menu offers Copy URL only

#### Scenario: A button's own menu
- **WHEN** the toolbar is shown and the user right-clicks its back button
- **THEN** the history menu opens, not the toolbar's menu

#### Scenario: Sidebar's URL field
- **WHEN** the toolbar is off and the user right-clicks the sidebar's URL field and chooses "Show as Toolbar"
- **THEN** the toolbar shows in every open window

### Requirement: Overlays below the toolbar
While the toolbar shows, views placed at the top of the card, namely find in page, the "Copied Current URL" popup and other notices, and infobars, SHALL sit below the toolbar, keeping their place relative to the page's top.

#### Scenario: Find in page
- **WHEN** the toolbar is shown and the user presses Cmd+F
- **THEN** the find field opens at the top-trailing corner of the page, below the toolbar

#### Scenario: Copy URL
- **WHEN** the toolbar is shown and the user presses Shift+Cmd+C
- **THEN** the "Copied Current URL" popup shows below the toolbar, at the page's top-trailing corner

### Requirement: Popups attach to the toolbar
While the toolbar shows, popups opened from its controls SHALL attach below them, with the sidebar shown, hidden or revealed. These are the Site Control Center, Chromium's permission prompts and page info, and the history menus. Extension popups open at the card's top-trailing corner instead (`extensions`). Chromium's bubbles SHALL fall back to the card's top-leading corner only while a page is in full screen.

#### Scenario: Permission prompt
- **WHEN** the toolbar is shown, the sidebar is hidden, and a page asks for the user's location
- **THEN** Chromium's permission prompt opens below the toolbar's site-controls button, and choosing Allow grants the permission

#### Scenario: Site Control Center
- **WHEN** the user clicks the toolbar's site-controls button
- **THEN** the Site Control Center opens below the button with its arrow pointing up at it

### Requirement: Extensions and site controls in the Peek's toolbar
At its trailing end, the Peek's toolbar SHALL hold the site-controls button, as far from the Peek's edge as back is from the leading edge, then to its left the pinned extensions, as the tab's toolbar shows them. They SHALL act on the Peek's page. When a control would come too close to the host, the Peek's toolbar SHALL leave controls out as the tab's toolbar does ("Toolbar in a narrow window").

#### Scenario: Pinned extensions in a Peek
- **WHEN** two extensions are pinned, the toolbar is shown and a Peek opens
- **THEN** from the trailing end, the Peek's toolbar shows the site-controls button, then the second and first pinned extensions

#### Scenario: Running an extension on a Peek's page
- **WHEN** the user clicks a pinned extension's tile in the Peek's toolbar
- **THEN** its action runs on the Peek's page, not the parent's, and the Peek stays open

#### Scenario: Site controls in a Peek
- **WHEN** the user clicks the site-controls button in the Peek's toolbar
- **THEN** the Site Control Center opens below that button, for the Peek's page

### Requirement: The toolbar with no tab
In a window with no tab (`spaces`, "A window with no tab"), the toolbar SHALL show "Search or Enter URL…" where the page's host goes, which a click opens the command bar from, empty (`command-bar`), and no button that copies the URL. Its other controls SHALL stay in their places; back, forward, reload, the site-controls button and the split button SHALL be dimmed and inert.

#### Scenario: No tab
- **WHEN** the toolbar is shown and the window shows no tab
- **THEN** the toolbar reads "Search or Enter URL…" with no button that copies the URL, and back, forward, reload, the site-controls button and the split button are dimmed and do nothing

#### Scenario: A tab shows
- **WHEN** the user then selects the tab "Docs"
- **THEN** the toolbar shows its host, and the site-controls button and the split button work again

### Requirement: The toolbar takes the page's colour
The background of the toolbar, of each pane header of a split and of the Peek's toolbar SHALL be its page's colour: what the page shows in the 2 points across and 12 points down at its top-trailing corner, beside a scrollbar that always shows, once its load ends. It SHALL NOT follow the page as it scrolls. Over the new tab page it SHALL be that page's own colour. With no tab, or while a still shows, it SHALL be a fixed grey, light in Light Mode and dark in Dark Mode.

#### Scenario: Page with an orange header
- **WHEN** the active page starts with an orange header across its width and its load ends
- **THEN** the toolbar is that orange

#### Scenario: Two panes
- **WHEN** a split shows a page with a black top beside one with a white top
- **THEN** the first pane's header is black and the other's white

#### Scenario: A Peek
- **WHEN** a Peek opens on a page with a dark red top, over a white page
- **THEN** the Peek's toolbar turns dark red once its page has loaded, and the toolbar behind it stays white

### Requirement: The toolbar before a page's colour is read
Until its page's colour is read, the toolbar SHALL keep the colour the tab last had while Clair runs, or the one a pinned tab's or favorite's page last had. Without one, it SHALL be white in a tab opened since the launch, or black while websites are shown dark, and otherwise, as in a tab restored after a relaunch or a pinned tab opened for the first time since, the fixed grey it has with no tab.

#### Scenario: Loading another page
- **WHEN** a tab whose toolbar is dark blue goes to a page with a white top
- **THEN** the toolbar stays dark blue while the page loads, and turns white once it has loaded

#### Scenario: First page of a tab
- **WHEN** a link opens in a new tab in Light Mode, and its page has a black top
- **THEN** the toolbar is white until the page has loaded, then black

#### Scenario: A restored tab
- **WHEN** the user relaunches Clair in Light Mode, and the tab restored shows a page with a black top
- **THEN** the toolbar is light grey until the page has loaded, then black

### Requirement: Pages read out of turn
A page that loaded out of sight SHALL have its colour read once it shows. The pages shown SHALL have theirs read again after the Mac goes between Light and Dark Mode, and the others once they show.

#### Scenario: Loaded in the background
- **WHEN** a page with a green top loads in a background tab and the user then selects the tab
- **THEN** the toolbar turns green

#### Scenario: Dark Mode
- **WHEN** the active page is white in Light Mode and black in Dark Mode, and the Mac goes to Dark Mode
- **THEN** the toolbar turns black with no reload

### Requirement: The toolbar's colour fades
When the colour of the page a toolbar shows changes, the toolbar's background SHALL fade to it in 0.18 seconds, easing in and out. It SHALL change at once when the toolbar shows another tab, and with Reduce Motion on.

#### Scenario: A page loads
- **WHEN** the active tab's page finishes loading and has another colour than the last
- **THEN** the toolbar fades to the new colour

#### Scenario: Another tab
- **WHEN** the user goes from a tab with a white page to one with a black page
- **THEN** the toolbar is black at once

### Requirement: Light and dark toolbars
The toolbar's symbols, text, badges, fills under the pointer and line SHALL have the colours they have in Light Mode while the page's colour behind them is light, and those of Dark Mode while it isn't, whatever the Mac's appearance. A colour is light when its luminance (0.2126 of its red, 0.7152 of its green and 0.0722 of its blue, each from 0 to 1) is above 0.6. Over the new tab page and on the fixed grey, they SHALL follow the window's appearance.

#### Scenario: A light page in Dark Mode
- **WHEN** the Mac is in Dark Mode and the active page has a white top
- **THEN** the toolbar is white with dark symbols and text

#### Scenario: A dark page in Light Mode
- **WHEN** the Mac is in Light Mode and the active page has a black top
- **THEN** the toolbar is black with light symbols and text

### Requirement: What opens from a toolbar follows the window
Menus, popovers and tooltips opened from the toolbar SHALL be light or dark as the window is, whatever the toolbar's colour.

#### Scenario: A menu from a dark toolbar
- **WHEN** the Mac is in Light Mode, the active page has a black top, and the user opens the split button's menu
- **THEN** the menu is light
