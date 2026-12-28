## MODIFIED Requirements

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

## ADDED Requirements

### Requirement: The toolbar takes the page's colour
The background of the toolbar, of each pane header of a split and of the Peek's toolbar SHALL be its page's colour: what the page shows in the 2 points across and 12 points down at its top-trailing corner, beside a scrollbar that always shows, once its load ends. It SHALL NOT follow the page as it scrolls. Over the new tab page it SHALL be that page's own colour. With no tab, or while a still shows, it SHALL be a fixed grey.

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
Until its page's colour is read, the toolbar SHALL keep the colour the tab last had while Clair runs, or the one a pinned tab's or favorite's page last had. Without one, it SHALL be white, or black while websites are shown dark.

#### Scenario: Loading another page
- **WHEN** a tab whose toolbar is dark blue goes to a page with a white top
- **THEN** the toolbar stays dark blue while the page loads, and turns white once it has loaded

#### Scenario: First page of a tab
- **WHEN** a link opens in a new tab in Light Mode, and its page has a black top
- **THEN** the toolbar is white until the page has loaded, then black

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
The toolbar's symbols, text, badges, fills under the pointer and line SHALL have the colours they have in Light Mode while the page's colour behind them is light, and those of Dark Mode while it isn't, whatever the Mac's appearance. A colour is light when its luminance (0.2126 of its red, 0.7152 of its green and 0.0722 of its blue, each from 0 to 1) is above 0.6. Over the new tab page and with no tab, they SHALL follow the window's appearance.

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
