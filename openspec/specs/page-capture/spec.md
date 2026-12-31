# page-capture Specification

## Purpose

Defines Capture Full Page, after Arc's: the pages it works on, the picture of the whole page it takes, what the user sees while it does, and how the picture opens in Preview.

## Requirements

### Requirement: Capture Full Page in the File menu
The File menu SHALL offer "Capture Full Page" right after Share, with no shortcut, as in Arc. It SHALL capture the page of the key browser window's active tab, or its Peek's while one shows.

#### Scenario: The item's place
- **WHEN** the user opens the File menu in a browser window
- **THEN** "Capture Full Page" comes right after Share, and before the divider above Print…

#### Scenario: A Peek
- **WHEN** a Peek shows over the active tab's page and the user chooses File › Capture Full Page
- **THEN** the picture is of the Peek's page

### Requirement: Pages that can be captured
Capture Full Page SHALL be offered for any page the active tab shows, but for the new tab page, a PDF, a crashed page and a tab whose first page hasn't loaded. Where it isn't offered, or while a capture is running in any window, the menu item SHALL be disabled.

#### Scenario: New tab page
- **WHEN** the active tab shows the new tab page and the user opens the File menu
- **THEN** "Capture Full Page" is disabled

#### Scenario: No tab
- **WHEN** the window has no tab and the user opens the File menu
- **THEN** "Capture Full Page" is disabled

#### Scenario: A PDF
- **WHEN** the active tab shows a PDF
- **THEN** "Capture Full Page" is disabled, and the Site Control Center has no capture button

#### Scenario: Before the first page
- **WHEN** a new tab is still waiting for a slow server's first answer
- **THEN** "Capture Full Page" is disabled until the page shows, and the tab keeps its address

#### Scenario: One at a time
- **WHEN** a capture is running and the user opens the File menu
- **THEN** "Capture Full Page" is disabled until it ends

### Requirement: The whole page is captured
The picture SHALL show the page's full height, at the width it's laid out at in the window, or its full width where it reaches past the window's edge, without the window's own scroll bars, and with its video frames, canvases and frames from other sites as they are at that moment. The page SHALL NOT be laid out at another size for it. An area that scrolls inside the page SHALL show the part it's scrolled to.

#### Scenario: A page taller than the window
- **WHEN** the user captures a page 5,000 points tall in a window 800 points tall
- **THEN** the picture is 5,000 points tall and holds the page from top to bottom

#### Scenario: The page isn't resized
- **WHEN** a page listens for changes of its window's size and the user captures it
- **THEN** it hears of none

#### Scenario: Frames, video and canvas
- **WHEN** the user captures a page with a frame from another site, a paused video and a WebGL canvas
- **THEN** the picture shows all three as the page does

### Requirement: The picture is taken from the page's top
The picture SHALL look as the page does when it's scrolled to its top, wherever the user has scrolled. A header fixed to the window SHALL show once, at the top of the picture.

#### Scenario: A fixed header
- **WHEN** a page has a fixed header, and the user scrolls to its middle and captures it
- **THEN** the header shows at the top of the picture, and nowhere else

#### Scenario: Sticky headings
- **WHEN** a page's section headings stick to the top as it scrolls, and the user captures it from the middle
- **THEN** each heading shows at the start of its own section

### Requirement: Content that loads on scroll
Before taking the picture, Clair SHALL scroll the page from its top to the bottom it had when the capture started, so that content the page loads or reveals on scroll is in the picture. This SHALL take at most 8 seconds; the picture SHALL then be taken with what has loaded.

#### Scenario: Lazy images
- **WHEN** the user captures an article whose images load as they come near the window, from its top
- **THEN** the picture shows the images further down too

#### Scenario: A page that never ends
- **WHEN** the user captures a feed that adds posts whenever its bottom is reached
- **THEN** the picture is taken within the time limit, with the posts loaded by then

### Requirement: The page stays still for the user
While a capture runs, the card SHALL show a picture of the page as it was when the capture started, at full strength, and the user SHALL NOT see the page scroll. The page SHALL take no clicks, keys, pasted text or scrolling from the user meanwhile, and find SHALL be closed. Once it ends, however it ends, the page SHALL be where the user had scrolled it, and take input again.

#### Scenario: Back in place
- **WHEN** the user has scrolled 3,000 points down and captures the page
- **THEN** they see it stay there throughout, and it's still scrolled 3,000 points down afterwards

#### Scenario: Scrolling during a capture
- **WHEN** a capture runs and the user scrolls over the page
- **THEN** nothing moves, and scrolling works again once the capture ends

#### Scenario: Pasting during a capture
- **WHEN** a text field in the page has the keyboard, a capture runs and the user presses Cmd+V
- **THEN** nothing is pasted, and the field has the keyboard again once the capture ends

#### Scenario: Another window takes the tab
- **WHEN** a capture runs and the user closes its window, or selects its tab in another one
- **THEN** the window that has the tab now covers the page and shows the notice, and the picture opens as usual

#### Scenario: Another tab meanwhile
- **WHEN** a capture runs and the user switches to another tab
- **THEN** that tab shows and works as usual, and the capture goes on

### Requirement: Saying that a capture runs
When a capture starts, the notice popup SHALL say "Capturing Page…", and SHALL stay until the capture ends, however long that takes, unless a newer notice replaces it. The user SHALL NOT be able to dismiss it.

#### Scenario: A long page
- **WHEN** the user captures a page that takes 9 seconds
- **THEN** "Capturing Page…" shows at the card's top-trailing corner all that time, and hides as the picture opens

### Requirement: The picture's resolution
The picture SHALL have the screen's resolution, two pixels a point on a Retina display, and SHALL open at the page's own size. A picture that would have more than 160 million pixels SHALL be made at a lower resolution that keeps it within that, and SHALL still hold the whole page.

#### Scenario: Retina
- **WHEN** the user captures a page 1,400 by 5,000 points on a Retina display
- **THEN** the picture has 2,800 by 10,000 pixels

#### Scenario: A very tall page
- **WHEN** the user captures a page 1,400 by 60,000 points on a Retina display
- **THEN** the picture holds the whole page, in at most 160 million pixels

### Requirement: The picture opens in Preview
A finished capture SHALL open in Preview, in front, as a PNG named after the page's title, with the date and time. The file SHALL be in the user's temporary folder, readable by that user alone, and Clair SHALL NOT delete it once Preview has it. This SHALL be the same in incognito windows.

#### Scenario: Copying it
- **WHEN** a capture opens in Preview and the user presses Cmd+C
- **THEN** the whole picture is on the pasteboard

#### Scenario: The name
- **WHEN** the user captures a page titled "Q3 / Q4 Plan" on December 30, 2026 at 15:09:12
- **THEN** Preview's window is titled "Q3 - Q4 Plan 2026-12-30 at 15.09.12.png"

#### Scenario: A page with no title
- **WHEN** the user captures a page of `https://example.com/` that has no title
- **THEN** the file is named after its host, "example.com"

### Requirement: The picture is unsaved until the user saves it
Preview SHALL treat the picture as a document that was never saved: closing its window SHALL ask whether to save it, and saving it SHALL ask for a name and a place. Choosing not to save SHALL delete the temporary file.

#### Scenario: Closing without saving
- **WHEN** a capture shows in Preview and the user closes its window
- **THEN** Preview asks whether to save it, with its name filled in

#### Scenario: Not keeping it
- **WHEN** Preview asks and the user chooses Don't Save
- **THEN** the window closes, and the temporary file is gone

#### Scenario: Saving
- **WHEN** a capture shows in Preview and the user presses Cmd+S
- **THEN** a save dialog asks for its name and place

### Requirement: A save dialog without Preview
When Preview isn't there or can't open the picture, Clair SHALL show a save dialog on the window, with the picture's name filled in. Saving SHALL put the picture in the chosen place. When that fails, Clair SHALL say why and ask again, and a file the picture was to replace SHALL stay. Cancelling SHALL discard the picture.

#### Scenario: Preview can't open it
- **WHEN** a capture is finished and macOS reports that Preview couldn't open it
- **THEN** a save dialog shows on the window, and Save puts the PNG where the user chose

#### Scenario: The chosen place is full
- **WHEN** the user chooses to replace a file on a disk with no room for the picture
- **THEN** Clair says it couldn't be saved and asks again, and the file is as it was

### Requirement: A capture that fails
When a page can't be captured, or its picture can't be written, the notice popup SHALL say "Couldn't Capture Page", and nothing else SHALL open. The same SHALL happen when the page goes to another address during the capture, Back and Forward within the page included, but not when the page changes its own address as it's scrolled. Closing the tab SHALL end its capture without a notice.

#### Scenario: The page crashes
- **WHEN** a capture runs and the page's process crashes
- **THEN** "Couldn't Capture Page" shows at the card's top-trailing corner, and the crashed page shows as usual

#### Scenario: The page goes elsewhere
- **WHEN** a capture runs and the page loads another address
- **THEN** the new page shows and takes input, and "Couldn't Capture Page" shows

#### Scenario: Closing the tab
- **WHEN** a capture runs and the user closes the tab
- **THEN** the tab closes, and no notice, picture or dialog shows
