# tab-switcher Specification

## Purpose

Ctrl+Tab's switcher returns to recently used tabs, as in Arc: while Ctrl is held, a panel shows the window's five most recent tabs with previews of their pages, and releasing Ctrl shows the one selected.

## Requirements

### Requirement: Recent tabs
Each browser window SHALL keep its tabs in the order it last showed them, most recent first, across the Spaces of the profile it shows. Today tabs, pinned tabs and favorites SHALL count; a tab and its Peek SHALL be one entry, and so SHALL the two tabs of a split. A tab SHALL leave the list when its page closes. Choosing a tab another window holds SHALL take it, as clicking its row does (`spaces`).

#### Scenario: Most recent first
- **WHEN** the window shows "Mail", then "News", then "Docs"
- **THEN** its recent tabs are "Docs", "News" and "Mail", in that order

#### Scenario: Across Spaces
- **WHEN** the window shows "Mail" in "Work", then switches to "Home", which uses the same profile, and shows "Recipes"
- **THEN** its recent tabs are "Recipes" and then "Mail"

#### Scenario: A pinned tab's page closes
- **WHEN** the recent tabs are "Docs", the pinned tab "Mail" and "News", and the user closes "Mail" with Close and Keep Pinned
- **THEN** the recent tabs are "Docs" and "News"

#### Scenario: A favorite
- **WHEN** the window shows the favorite "Calendar" and then "Docs"
- **THEN** its recent tabs are "Docs" and then "Calendar"

### Requirement: Tabs opened in the background
A new tab that opens in the window in the background, as from a Cmd-clicked link or an extension, SHALL join the window's recent tabs right after the shown tab, so that the newest is second. A tab restored at launch, imported, or opened in another window SHALL join them only when the window shows it.

#### Scenario: Two links
- **WHEN** the window shows "Mail" and then "Docs", and the user Cmd-clicks a link to "News" and then one to "Recipes"
- **THEN** its recent tabs are "Docs", "Recipes", "News" and "Mail", in that order

#### Scenario: Opened in another window
- **WHEN** a link opens "News" in the background in another window
- **THEN** this window's recent tabs don't change

#### Scenario: Restored at launch
- **WHEN** Clair relaunches with "Docs" shown, and "Mail" is restored without the window showing it
- **THEN** "Mail" isn't among the window's recent tabs

### Requirement: Opening the switcher
Ctrl+Tab SHALL open the switcher over the window: a panel with a card for each of the window's five most recent tabs, or fewer when it has fewer, the shown tab first. The second card SHALL be selected, or the only one. Ctrl+Shift+Tab SHALL open it with the last card selected. With no recent tab, neither SHALL do anything, even when the window has shown tabs of another profile. The switcher SHALL open in incognito and guest windows too.

#### Scenario: Seven recent tabs
- **WHEN** the recent tabs are "BBC", "Example", "MDN", "Cat", "Hacker News", "GitHub" and "Apple", and the user presses Ctrl+Tab and keeps Ctrl held
- **THEN** the switcher shows "BBC", "Example", "MDN", "Cat" and "Hacker News", and "Example" is selected

#### Scenario: Backwards
- **WHEN** the user presses Ctrl+Shift+Tab instead
- **THEN** "Hacker News" is selected

#### Scenario: Two recent tabs
- **WHEN** the recent tabs are "Docs" and "Mail", and the user presses Ctrl+Tab and keeps Ctrl held
- **THEN** the switcher shows "Docs" and "Mail", and "Mail" is selected

#### Scenario: One tab
- **WHEN** the window has shown only "Docs" and the user presses Ctrl+Tab and keeps Ctrl held
- **THEN** the switcher shows "Docs" alone, selected, and releasing Ctrl leaves the window as it is

#### Scenario: One tab of the shown profile
- **WHEN** the window shows "Mail", then switches to "Studio", which uses another profile and whose only tab is "Invoices", and the user presses Ctrl+Tab and keeps Ctrl held
- **THEN** the switcher shows "Invoices" alone

### Requirement: Moving the selection
While the switcher is open, Tab SHALL select the next card and Shift+Tab the previous one, Ctrl still held, wrapping from the last card to the first and from the first to the last. Right Arrow and Shift+` SHALL select the next card too, and Left Arrow and ` the previous one, where ` is the key above Tab. Ctrl+Tab and Ctrl+Shift+Tab SHALL reach the switcher before the page or any field in the window.

#### Scenario: Stepping
- **WHEN** the switcher shows five cards with the second selected, and the user presses Tab
- **THEN** the third card is selected

#### Scenario: Wrapping
- **WHEN** the last card is selected and the user presses Tab
- **THEN** the first card, the shown tab, is selected

#### Scenario: Arrows and `
- **WHEN** the switcher shows five cards with the second selected, and the user presses Right Arrow, then ` and then Left Arrow, Ctrl still held
- **THEN** the third card is selected, then the second, and then the first

#### Scenario: In a text field
- **WHEN** the focus is in a page's text area and the user presses Ctrl+Tab
- **THEN** the switcher opens, and the text area gets no keystroke

### Requirement: Choosing a tab
Releasing Ctrl, or pressing Return or Enter with Ctrl still held, SHALL close the switcher and show the selected tab, as clicking its row or tile does, and a tab of another Space of the same profile SHALL first switch the window to that Space. A quick Ctrl+Tab, released at once, SHALL therefore show the previous tab, or the newest one opened in the background since the window showed its tab. Choosing the card of the tab the window shows SHALL leave the window as it is.

#### Scenario: Releasing Ctrl
- **WHEN** the switcher has "MDN" selected and the user releases Ctrl
- **THEN** the switcher closes and the window shows "MDN"

#### Scenario: Return
- **WHEN** the switcher has "MDN" selected and the user presses Return with Ctrl held
- **THEN** the switcher closes and the window shows "MDN", and releasing Ctrl then changes nothing

#### Scenario: A quick Ctrl+Tab
- **WHEN** the window shows "Docs", which it showed after "Mail", and the user presses and releases Ctrl+Tab
- **THEN** the window shows "Mail"

#### Scenario: A quick Ctrl+Tab after opening a link in the background
- **WHEN** the window shows "Docs", which it showed after "Mail", and the user Cmd-clicks a link to "News" and then presses and releases Ctrl+Tab
- **THEN** the window shows "News"

#### Scenario: Another Space
- **WHEN** the window shows "Work", the switcher has "Recipes" of "Home" selected, and the user releases Ctrl
- **THEN** the window shows "Home" with "Recipes" active

### Requirement: Cancelling the switcher
Esc SHALL close the switcher without switching tabs, even while Ctrl is still held. So SHALL a click outside the panel, with either button, which then does what it does without the switcher, the window losing key status, and the shown tab closing by itself.

#### Scenario: Esc
- **WHEN** the switcher has "Example" selected and the user presses Esc, then releases Ctrl
- **THEN** the switcher closes and the window keeps showing the tab it showed

#### Scenario: A click outside
- **WHEN** the switcher is open and the user clicks the page beside the panel, Ctrl held
- **THEN** the switcher closes, the window keeps its tab, and the page gets the click

#### Scenario: Switching apps
- **WHEN** the switcher is open and another app becomes active
- **THEN** the switcher closes and the window keeps its tab

### Requirement: Choosing a card with the pointer
While the panel shows, clicking a card SHALL close the switcher and show that card's tab, as releasing Ctrl on it does. Ctrl is still held then, since releasing it closes the panel.

#### Scenario: Clicking a card
- **WHEN** the switcher shows "BBC", "Example", "MDN", "Cat" and "Hacker News", "Example" is selected, and the user clicks "Cat" with Ctrl held
- **THEN** the switcher closes and the window shows "Cat", and releasing Ctrl then changes nothing

### Requirement: Pointing at a card
While the panel shows, moving the pointer onto a card SHALL highlight it, so that releasing Ctrl shows its tab. A pointer that rests over a card as the panel appears, or as a card closes, SHALL highlight nothing until it moves. The keys SHALL keep their place: the next one that moves the selection SHALL go on from the card the keys last selected.

#### Scenario: Releasing Ctrl over a card
- **WHEN** the switcher shows "BBC", "Example", "MDN", "Cat" and "Hacker News", "Example" is selected, and the user moves the pointer onto "Cat" and releases Ctrl
- **THEN** the window shows "Cat"

#### Scenario: A pointer at rest
- **WHEN** the panel appears with "Example" selected and the card of "Cat" under the pointer, which doesn't move
- **THEN** "Example" stays selected

#### Scenario: Tab after pointing
- **WHEN** Tab selected "Example", the second card, the user points at the fourth, and then presses Tab
- **THEN** the third card is selected

### Requirement: Closing a tab from the switcher
While the switcher is open, W with Ctrl held, alone or with Cmd, SHALL close the highlighted card's tab as closing its row does: both tabs of a split, and a pinned tab's or favorite's page, whose pin stays. Holding W down SHALL close one tab. A page that asks before it closes SHALL close the switcher as it asks.

#### Scenario: A pinned tab
- **WHEN** the card of the pinned tab "Mail" is selected and the user presses W with Ctrl held
- **THEN** its page closes, "Mail" stays pinned, and its card leaves the switcher

### Requirement: The switcher stays open as a card's tab closes
As a card's tab closes, its card SHALL go at once, the next recent tab SHALL fill the row, and the highlight SHALL stay in its place, or move to the last card when the card closed was the last. With no card left, the switcher SHALL close.

#### Scenario: The next tab fills the row
- **WHEN** the recent tabs are "BBC", "Example", "MDN", "Cat", "Hacker News" and "GitHub", "Example" is selected, and the user presses W with Ctrl held
- **THEN** "Example" closes, the switcher shows "BBC", "MDN", "Cat", "Hacker News" and "GitHub", and "MDN" is selected

#### Scenario: The shown tab
- **WHEN** the window shows "BBC", the first card, selected, and the user presses W with Ctrl held
- **THEN** "BBC" closes, the window shows the tab it shows after any close, and the switcher stays open without the card of "BBC"

#### Scenario: The last card
- **WHEN** the switcher shows "Docs" alone and the user presses W with Ctrl held
- **THEN** "Docs" closes, and so does the switcher

### Requirement: The cards slide as one closes
When a card's tab closes while the panel shows, what is on the later cards SHALL slide one place left into theirs in 0.22 s, fast at first, cut off at the panel's edge, while the highlight stays still. With Reduce Motion on, it SHALL be in its new place at once.

#### Scenario: The highlight stays still
- **WHEN** the second of five cards is selected and its tab closes
- **THEN** the third card's preview, favicon and title slide into the second place, under a highlight that doesn't move

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user closes a card's tab
- **THEN** the later cards are in their new places at once

### Requirement: A quick Ctrl+Tab shows no panel
The panel SHALL appear only once Ctrl has been held for 100 ms after Ctrl+Tab or Ctrl+Shift+Tab, or at once when a key moves the selection within that time. Releasing Ctrl before the panel appears SHALL show the selected tab without the panel ever appearing.

#### Scenario: A quick tap
- **WHEN** the window shows "Docs", which it showed after "Mail", and the user presses Ctrl+Tab and releases Ctrl within 100 ms
- **THEN** the window shows "Mail", and no panel appeared

#### Scenario: Holding Ctrl
- **WHEN** the window has a recent tab, and the user presses Ctrl+Tab, keeps Ctrl held and presses nothing else
- **THEN** the panel appears 100 ms after the press

#### Scenario: Two quick Tabs
- **WHEN** the window has three or more recent tabs, and the user presses Ctrl+Tab and, within 100 ms, Tab again, Ctrl still held
- **THEN** the panel appears at once, with the third card selected

### Requirement: Switcher panel
The panel SHALL lie over the window, centred on it and kept on its screen at least about 40 points from the screen's left and right edges, and SHALL hold its cards in one row, from left to right: cards 182 by 158 points side by side, 15 points from the panel's sides and 16 from its top and bottom, in a rounded panel with a shadow. It SHALL appear, move its selection and close with no animation.

#### Scenario: Five cards
- **WHEN** the switcher shows five cards
- **THEN** the panel is 940 by 190 points, centred on the window

#### Scenario: A window at the screen's edge
- **WHEN** the switcher shows five cards over a window about 963 points wide at the screen's left edge
- **THEN** the panel's left edge is about 40 points from the screen's, about 29 points right of the window's centre

#### Scenario: No animation
- **WHEN** the user presses Ctrl+Tab and holds Ctrl for at least 100 ms, pressing no other key
- **THEN** the panel shows at its full size and opacity in a single frame, 100 ms after the press

### Requirement: Cards
Each card SHALL show a preview of its tab's page, 158 by 105 points with rounded corners and a soft shadow, filled from the page's top, and below it, from its leading edge, the tab's favicon and title or custom name, on one line, cut short with an ellipsis. A split's card SHALL show both pages, in pane order, and both favicons with no title.

#### Scenario: A renamed tab
- **WHEN** the tab "Mail" has the custom name "Inbox" and its card shows
- **THEN** the card reads "Inbox"

#### Scenario: A split
- **WHEN** the recent tabs include a split of "News" and "Docs"
- **THEN** one card shows both pages, "News" on the left, and the favicons of "News" and "Docs" below

### Requirement: A split's thumbnails
A split's card SHALL show each page as a thumbnail of its own, with rounded corners of about 4.5 points, in a frame that takes the preview's place, as in Arc: 4 points in from the frame's edges and about 4 points apart. The frame SHALL be #161616 in Dark Mode and a light grey, #D1D1D1, in Light Mode, selected or not. Each thumbnail SHALL be as wide as its pane's share of the split.

#### Scenario: Equal panes
- **WHEN** the card of a split with equal panes shows
- **THEN** its two thumbnails are equally wide, with the frame showing around and between them

#### Scenario: Unequal panes
- **WHEN** the leading pane of a split takes 70 % of its width and the split's card shows
- **THEN** the leading thumbnail takes 70 % of the width the two thumbnails share

#### Scenario: One page has no preview
- **WHEN** one page of a split has no preview yet and the split's card shows
- **THEN** its thumbnail is blank, and both thumbnails keep their widths

#### Scenario: A very narrow pane has no preview
- **WHEN** a pane's thumbnail is blank and narrower than a favicon
- **THEN** it keeps its width and shows nothing, and the pane's favicon is centred below it

### Requirement: What a split's thumbnail shows
A split's thumbnail SHALL show its page from the top, filling the thumbnail without distortion and without being enlarged past the size the page was shown at. A page wider in shape than its thumbnail SHALL lose its two sides equally. This SHALL hold for a split the window shows and for one it doesn't.

#### Scenario: A narrow pane in the background
- **WHEN** the window last showed a split whose panes are narrower in shape than their thumbnails, now shows another tab, and the split's card shows
- **THEN** each thumbnail shows its page's full width, from the page's top

#### Scenario: A pane wider than its thumbnail
- **WHEN** a split's page is wider in shape than its thumbnail
- **THEN** the thumbnail shows the middle of the page's top

#### Scenario: On a Retina display
- **WHEN** a split's card shows on a display with two pixels to a point
- **THEN** each thumbnail is as sharp as a single tab's preview

### Requirement: A split's favicons
A split's card SHALL show each page's favicon centred below that page's thumbnail, as in Arc, at the height of a single tab's favicon.

#### Scenario: Two favicons
- **WHEN** the card of a split of "News", on the left, and "Docs" shows
- **THEN** the favicon of "News" is centred below the left thumbnail, and the favicon of "Docs" below the right one

### Requirement: A preview's corners and shadow
Every card's preview, a split's frame included, SHALL have rounded corners of about 6.5 points and cast a soft black shadow, selected or not, as in Arc: 3 points down with a blur radius of 7 points, at 15 % in Light Mode and 40 % in Dark Mode.

#### Scenario: The appearance changes
- **WHEN** the system changes from Light Mode to Dark Mode and the switcher shows
- **THEN** each preview's shadow is at 40 %

### Requirement: The selected card
The selected card SHALL show a rounded highlight in the window's accent colour around its preview and label, and a darker title. Every card's title SHALL have the same font weight, so that no text shifts as the selection moves.

#### Scenario: Moving the selection
- **WHEN** the panel shows and the user presses Tab with Ctrl held
- **THEN** the highlight and the darker title move to the next card, and no title's text changes its width

### Requirement: Page previews
A card's preview SHALL show the page as it was when the window last showed it, and the shown tab's card the page as it is. A tab with no preview yet SHALL show a blank preview, without its favicon in it. A crashed tab's card SHALL show a blank preview too.

#### Scenario: A background tab
- **WHEN** the user scrolls "News" to its comments, shows "Docs", and presses Ctrl+Tab
- **THEN** the card of "News" shows its comments

#### Scenario: No preview yet
- **WHEN** a tab restored at launch has never been shown and its card shows
- **THEN** the card shows a blank preview, with the tab's favicon and title below it

### Requirement: A favicon on a card
A card's favicons SHALL have rounded corners of about 3.5 points. A favicon that is a glyph of one near-black colour in Dark Mode, or of one near-white colour in Light Mode, on a clear background, SHALL be drawn in white at 92 % or black at 85 % instead, so that it shows on the panel.

#### Scenario: A black glyph in Dark Mode
- **WHEN** Dark Mode is on and the card of a page whose favicon is a black glyph on a clear background shows
- **THEN** the glyph is white

#### Scenario: A coloured favicon
- **WHEN** a page's favicon has colours, or fills its square
- **THEN** its card shows it in its own colours

### Requirement: A page without a favicon in the switcher
Where a card shows the favicon of a page that has none, it SHALL show a rounded square of the favicon's size in its place, black at 10 % in Light Mode and white at 14 % in Dark Mode, 16 points across with 4.5-point corners.

#### Scenario: Below the preview
- **WHEN** a page without a favicon has a card
- **THEN** the card shows the square before the title, and the title starts where it does on the other cards

#### Scenario: A blank preview
- **WHEN** a page with neither a preview nor a favicon has a card
- **THEN** the card's preview is blank, and the square is below it

### Requirement: Recording dot on a card
While the panel shows, the card of a tab whose page used the camera, the microphone or both, or was shared, when the switcher opened SHALL show a recording dot, selected or not, as in Arc: a 20-point white disc with a soft shadow, holding a 14-point red core, the same in Light and Dark Mode. Its centre SHALL be 4 points in from the leading and top edges of the card's preview, over the preview. The preview, favicons and title SHALL keep their places. Screen capture and location SHALL show no dot.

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
A split's card SHALL show one recording dot, at the top-left corner of the card's preview, when either of its pages or both use the camera or the microphone or are shared, whichever pane records.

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
VoiceOver SHALL read "This tab is using your camera or microphone", or "This tab is being shared" for one that's shared, in Clair's language, after the title of a card that shows the recording dot, as part of the card's one element. The card's dot SHALL have no tooltip.

#### Scenario: A recording card
- **WHEN** VoiceOver reads the card of "Meeting", which shows the recording dot
- **THEN** it reads "Meeting" and then "This tab is using your camera or microphone"

#### Scenario: A card without the dot
- **WHEN** VoiceOver reads the card of "Docs", which doesn't record
- **THEN** it reads the title alone

### Requirement: Recents and the other tab commands
Next Tab (Opt+Cmd+Down), Previous Tab (Opt+Cmd+Up) and Cmd+1 to Cmd+9 SHALL keep stepping through the sidebar's rows as `spaces` defines, and showing a tab with them SHALL make it the most recent.

#### Scenario: Next Tab
- **WHEN** the window shows "Mail", the next row is "News", and the user presses Opt+Cmd+Down and then Ctrl+Tab
- **THEN** the window shows "News" and then "Mail"

### Requirement: Recent tabs stay in the shown profile
A window's recent tabs SHALL be only those of the profile of the Space it shows, as in Arc: the tabs and pinned tabs of every Space that uses it, and its favorites. Each profile's order SHALL be kept while the window shows another profile.

#### Scenario: Another profile
- **WHEN** the window shows "Mail" and the favorite "Calendar", then switches to "Studio", which uses another profile, and shows "Invoices" and then "Clients" there
- **THEN** its recent tabs are "Clients" and then "Invoices"

#### Scenario: Back to a profile
- **WHEN** the window shows "Mail" and then "Docs" in "Work", switches to "Studio", which uses another profile, shows "Invoices", and switches back to "Work", which shows "Docs"
- **THEN** its recent tabs are "Docs" and then "Mail"
