# spaces Specification

## Purpose
Spaces separate a user's tabs into named sets, as in Arc. This covers creating, switching, editing, reordering and deleting Spaces, how tabs belong to a Space, and how Spaces come back after a relaunch.

## Requirements

### Requirement: Spaces
Clair SHALL keep an ordered list of Spaces. Each Space SHALL have a name and an optional icon, which is one emoji. There SHALL always be at least one Space. Spaces and their order SHALL persist across launches.

#### Scenario: First launch
- **WHEN** Clair launches with no stored Spaces
- **THEN** there is one Space, named "Home", and the window shows it

#### Scenario: Spaces persist
- **WHEN** the user creates the Spaces "Work" and "Travel", quits Clair and relaunches it
- **THEN** the Spaces "Home", "Work" and "Travel" exist in that order, each with its name and icon

### Requirement: Space header
Above the tab list, the sidebar SHALL show the current Space's icon, if it has one, and its name. Right-clicking the header SHALL open a menu offering Change Space Icon…, Remove Space Icon if it has one, Rename Space…, Set Profile (`profiles`), then between dividers New Folder (`tab-folders`), then Manage Spaces… and Delete Space. Hovering the header SHALL show a More button (…) at its end, at once, as in Arc, opening the same menu. An incognito, guest or blank window SHALL show no Space header.

#### Scenario: Header shows the Space
- **WHEN** a window shows the Space "Work", whose icon is 💼
- **THEN** the sidebar shows 💼 and "Work" above the "New Tab" row

#### Scenario: Header menu
- **WHEN** the user right-clicks the header of a Space with an icon
- **THEN** the menu lists Change Space Icon…, Remove Space Icon, Rename Space…, Set Profile, New Folder, Manage Spaces… and Delete Space, in that order

#### Scenario: Header menu of a Space without an icon
- **WHEN** the user right-clicks the header of a Space without an icon
- **THEN** the menu offers no Remove Space Icon

#### Scenario: Incognito window
- **WHEN** the user opens an incognito window
- **THEN** its sidebar shows "Incognito" and no Space header or Space switcher

### Requirement: The Space header's height
The Space header and the highlight it shows under the pointer SHALL be as tall as a tab row's pill.

#### Scenario: Under the pointer
- **WHEN** the Space has a pinned tab and the pointer moves from that tab's row onto the header
- **THEN** the header's highlight is as tall as the row's

### Requirement: Switching Spaces
A window SHALL show one Space at a time. The user SHALL be able to switch with the footer's Space switcher, with Spaces › Next Space (Opt+Cmd+Right) and Previous Space (Opt+Cmd+Left), with Spaces › the Space's name (Ctrl+1 to Ctrl+9 for the first nine), and with a swipe over the sidebar ("Swiping between Spaces"). Next and Previous SHALL wrap around at the ends of the list, as in Arc. Switching SHALL keep the window's frame, sidebar width and sidebar visibility.

#### Scenario: Switching from the footer
- **WHEN** a window shows "Home" and the user clicks "Work" in the footer's switcher
- **THEN** the sidebar shows "Work" and its tabs, and the card shows the tab last active in "Work" in this window

#### Scenario: Switching with the keyboard
- **WHEN** a window shows the first of three Spaces and the user presses Ctrl+3
- **THEN** the window shows the third Space

#### Scenario: At the end of the list
- **WHEN** a window shows the last of three Spaces and the user presses Opt+Cmd+Right
- **THEN** the window shows the first Space

#### Scenario: Switching while the command bar shows
- **WHEN** a window shows "Work" with no tab and the command bar open, as a new window does, and the user clicks "Home", where the window last showed "News", in the footer's switcher once
- **THEN** the command bar closes and the window shows "Home" on "News"

#### Scenario: Switching to another empty Space while the command bar shows
- **WHEN** a window shows "Work" with no tab and the command bar open, as a new window does, and the user clicks "Travel", which has no tabs, in the footer's switcher once
- **THEN** the window shows "Travel" with no tab, with its own command bar open

### Requirement: Switching animation
Switching Spaces SHALL slide the sidebar's content between the URL field and the footer sideways, with the new Space coming from the side it is on in the Space order, on a spring that doesn't bounce and is within 1 % of its end in about 0.2 seconds. The top row, URL field, footer and card SHALL not slide. With Reduce Motion on, the content SHALL change without sliding.

#### Scenario: Space to the right
- **WHEN** a window shows the first Space and the user switches to the second
- **THEN** the first Space's header and tabs slide out to the left while the second's slide in from the right, all but there in about 0.2 seconds

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user switches Spaces
- **THEN** the sidebar shows the new Space without a slide

### Requirement: Swiping between Spaces
Swiping sideways with two fingers over the sidebar, docked or revealed, SHALL move the Space's header and list with the fingers, half a point for each point they scroll, as in Arc, with the neighbouring Space's beside them: the next Space's from the right, the previous one's from the left. The top row, URL field, favorites, footer and card SHALL stay as they are until the switch. The gesture's first movement SHALL decide whether it scrolls the list or swipes, and it SHALL NOT do both.

#### Scenario: Following the fingers
- **WHEN** a window shows "Home", followed by "Work", and the user swipes 120 points left over the tab list without lifting
- **THEN** "Home"'s header and rows are 60 points further left, "Work"'s show in the room they left, and the page, the favorites and the switcher still show "Home"

#### Scenario: Changing direction
- **WHEN** a window shows the second of three Spaces, and the user swipes left and then, without lifting, right past where the swipe began
- **THEN** the third Space's rows leave to the right, and the first one's come in from the left

#### Scenario: Scrolling the list
- **WHEN** the user starts scrolling a long tab list down and then moves sideways without lifting
- **THEN** the list scrolls and the Space stays in place

#### Scenario: A collapsed pinned section
- **WHEN** the pinned section of "Work" is collapsed, that of "Home" isn't, and the user swipes from "Home" to "Work"
- **THEN** each shows its pinned section as it is in that Space throughout

### Requirement: Letting go of a swipe
When the fingers lift with the content past half the sidebar's width, or moving fast that way, the window SHALL switch to the neighbouring Space, its content going on from where it is, at the fingers' speed, on the switch's spring. Otherwise, or when they move fast the other way, the content SHALL spring back and nothing SHALL change. One swipe SHALL move one Space at most.

#### Scenario: Past halfway
- **WHEN** a window shows "Home", followed by "Work", and the user swipes left until the content is past half the sidebar's width, rests and lifts
- **THEN** "Work" slides the rest of the way in, and the card shows the tab "Work" last showed in this window

#### Scenario: A flick
- **WHEN** the user flicks left over a short distance
- **THEN** the window switches to the next Space

#### Scenario: Not far enough
- **WHEN** the user swipes left, rests with the content short of half the sidebar's width, and lifts
- **THEN** the content springs back, and the window still shows the same Space and tab

#### Scenario: Flicking back
- **WHEN** the user swipes left until the content is past half the sidebar's width, then flicks right before lifting
- **THEN** the content springs back, and the window still shows the same Space

#### Scenario: A long swipe
- **WHEN** a window shows the first of three Spaces and the user swipes left over five times the sidebar's width
- **THEN** the window shows the second Space

#### Scenario: A Space of another profile
- **WHEN** "Work" uses another profile than "Home", and the user swipes from "Home" to "Work"
- **THEN** the switch looks as between two Spaces of one profile, with the favorites changing as the fingers lift

### Requirement: Swiping past the first or last Space
A swipe SHALL NOT wrap around. Before the first Space and after the last, the content SHALL follow the fingers less and less, with nothing beside it, and SHALL spring back as they lift, however far or fast they went.

#### Scenario: After the last Space
- **WHEN** a window shows the last of three Spaces and the user swipes left over twice the sidebar's width and lifts
- **THEN** the content moves less than a quarter of the sidebar's width, springs back, and the window still shows the last Space

### Requirement: Where a swipe does nothing
A swipe SHALL do nothing in an incognito, guest or blank window, with one Space, or while the New Space form shows. Over the footer's switcher, while its strip has more Spaces than fit, it SHALL scroll the strip. A mouse wheel's sideways scroll and the momentum after a swipe SHALL NOT switch Spaces.

#### Scenario: One Space
- **WHEN** there is one Space and the user swipes over the sidebar
- **THEN** nothing moves

#### Scenario: A strip that scrolls
- **WHEN** there are more Spaces than the switcher's strip fits and the user swipes left over it
- **THEN** the strip scrolls, also at its end, and the window shows the same Space

#### Scenario: Over the page
- **WHEN** the user swipes right with two fingers over a page that has history
- **THEN** the page goes back, and the window shows the same Space

### Requirement: Swiping with Reduce Motion
With Reduce Motion on, nothing SHALL follow the fingers. The Space SHALL change at once as they lift, by the rules of "Letting go of a swipe".

#### Scenario: A swipe past halfway
- **WHEN** Reduce Motion is on, and the user swipes left over more than the sidebar's width and lifts
- **THEN** the sidebar stays still until the fingers lift, then shows the next Space without a slide

### Requirement: Showing a Space that has no tab here
A window SHALL show a tab of its Space or no tab ("A window with no tab"), never one made only to fill it. Switching to a Space, it SHALL show the tab it last showed in that Space, taking it from a window that shows it now, which keeps a still ("A tab shows in one window at a time"). With no such tab, a window Clair opened at launch or by reopening the last window (`browser-window`) SHALL show the Space's most recently active tab, taken the same way, and any other window SHALL show no tab.

#### Scenario: Empty Space
- **WHEN** the user switches to a Space that has no tabs
- **THEN** the window shows that Space with no tab and the command bar open, and the Space lists no tab

#### Scenario: New window
- **WHEN** the user presses Cmd+N in a window showing "Work"
- **THEN** a new window shows "Work" with no tab and the command bar open, "Work" lists the tabs it had and no other, and the first window still shows its tab

#### Scenario: The Space's tabs are elsewhere
- **WHEN** "Work" has two tabs, both opened in window A and neither showing there, and the user switches window B, which Clair opened at launch and which never showed "Work", to "Work"
- **THEN** B shows the more recently active of the two

#### Scenario: Every tab is showing elsewhere
- **WHEN** the only tab of "Work" is showing in window A, and the user switches window B, which Clair opened at launch and which never showed "Work", to "Work"
- **THEN** B shows the tab's live page, and A shows a faded still of it

#### Scenario: The most recent tab is showing elsewhere
- **WHEN** "Work" lists "Docs", its most recently active tab, which window A shows, and "Mail", which no window shows, and the user switches window B, which Clair opened at launch and which never showed "Work", to "Work"
- **THEN** B shows "Docs" and A a still of it, and "Mail" stays as it was

#### Scenario: Coming back to a Space
- **WHEN** window B showed "Mail" in "Work" and switched to "Home", window A then selected "Mail", and the user switches B back to "Work"
- **THEN** B shows "Mail" and A a still of it

#### Scenario: A new window switching Spaces
- **WHEN** the user presses Cmd+N in a window showing "Home", and switches the new window to "Work", which lists "Docs"
- **THEN** the command bar closes, the new window shows "Work" with no tab, and the first window is unchanged

#### Scenario: A new window coming back to a Space
- **WHEN** the user selects "Docs" in a new window showing "Work", switches it to "Home", where it never showed a tab, and back to "Work"
- **THEN** the new window shows "Home" with no tab, and then "Work" on "Docs"

### Requirement: Creating a Space
Spaces › New Space… and the footer's plus menu SHALL replace the sidebar's content with a form, as in Arc: a name field with an icon button, a profile popup (`profiles`), "Create Space" and "Cancel". "Create Space" SHALL be disabled until a name is typed. Creating SHALL add the Space after the last one and show it in the window. Cancel or Esc SHALL return to the Space shown before, creating nothing.

#### Scenario: Creating a Space
- **WHEN** the user opens the form, types "Work" and clicks "Create Space"
- **THEN** a Space "Work" is last in the switcher, and the window shows it with no tab and the command bar open

#### Scenario: No name
- **WHEN** the form's name field is empty
- **THEN** "Create Space" is disabled

#### Scenario: Cancelling
- **WHEN** the user types a name and presses Esc
- **THEN** the sidebar shows the earlier Space again and no Space is created

### Requirement: The New Space form's motion
The New Space form SHALL slide in from the right as the Space's header and list leave to the left, as a switch between Spaces slides. Cancel or Esc SHALL slide it out to the right as it fades, over 0.12 seconds, while the Space comes back from the left. A Space made in it, or another Space chosen meanwhile, SHALL show as a switch between Spaces does, and the form SHALL go at once. With Reduce Motion on, the form SHALL come and go at once.

#### Scenario: Opening the form
- **WHEN** the user chooses New Space…
- **THEN** the Space's header and tabs slide out to the left while the form slides in from the right, all but there in about 0.2 seconds

#### Scenario: Cancelling
- **WHEN** the form shows and the user presses Esc
- **THEN** the form slides out to the right and fades while the Space's header and tabs slide in from the left

#### Scenario: Cancelling as the form comes in
- **WHEN** the user presses Esc before the form has finished sliding in
- **THEN** the form and the Space go back from where they are, without a jump

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user opens the form and cancels it
- **THEN** each shows at once, without a slide or a fade

### Requirement: The New Space form in a narrow sidebar
In a sidebar 227 points wide or narrower, the form's Profile row SHALL lose its glyph, and its label SHALL start 16 points into the row. At 190 points and under, the row SHALL be 60 points tall with the profile popup below its label, as wide as the row but for 8 points on each side.

#### Scenario: A wide sidebar
- **WHEN** the sidebar is 228 points wide and the New Space form shows
- **THEN** the Profile row shows its glyph, its label and the popup in one line

#### Scenario: A narrower sidebar
- **WHEN** the sidebar is 227 points wide
- **THEN** the row shows its label and the popup in one line, without the glyph

#### Scenario: The narrowest sidebar
- **WHEN** the sidebar is 164 points wide
- **THEN** the popup is below the label and as wide as the row but for its margins, and the row is 60 points tall

### Requirement: The New Space form's icon button under the pointer
While the New Space form has no icon, the dashed square of its icon button SHALL fill, black in Light Mode and white in Dark Mode at 18 %, while the pointer is on the button.

#### Scenario: Hovering
- **WHEN** the pointer moves onto the form's icon button before an icon is chosen
- **THEN** the dashed square fills, and it empties when the pointer leaves

#### Scenario: With an icon
- **WHEN** the form's icon is 📚 and the pointer moves onto the button
- **THEN** the button shows 📚 with no fill

### Requirement: Editing a Space with the sidebar hidden
The New Space form, the name field that Rename Space… opens and the emoji picker that Change Space Icon… opens SHALL reveal a hidden sidebar over the page rather than dock it, and it SHALL stay out wherever the pointer goes while they're up. It SHALL then go in if the pointer is outside it.

#### Scenario: The form
- **WHEN** the sidebar is hidden and the user chooses Spaces › New Space…, moves the pointer over the page, then presses Esc
- **THEN** the sidebar slides in over the page with the form in it and the keyboard in its name field, stays while the form is up, and slides out again once it's cancelled

#### Scenario: The name field
- **WHEN** the sidebar is hidden, the user chooses Rename Space… in the Spaces menu, moves the pointer over the page, types "Research" and presses Return
- **THEN** the sidebar slides in over the page with the name's text selected and the keyboard in its field, stays while the name is edited, and slides out again with the Space named "Research"

#### Scenario: The icon picker
- **WHEN** the hidden sidebar is revealed, the user chooses Change Space Icon… in the Space header's menu and moves the pointer over the page
- **THEN** the sidebar stays revealed until the picker closes

#### Scenario: New windows
- **WHEN** the user has made a Space with the sidebar hidden and opens a new window
- **THEN** the new window's sidebar is hidden too

### Requirement: Renaming a Space
Rename Space… SHALL turn the header's name into a field with its text selected. Return, "Done" and the keyboard leaving the field, as with a click elsewhere or Tab, SHALL each keep a non-empty name and close the field. Esc SHALL discard the edit. The name SHALL go to the Space the edit began on, whichever Space the window shows as it ends.

#### Scenario: Renaming
- **WHEN** the user chooses Rename Space…, types "Research" and presses Return
- **THEN** the header and the Spaces menu show "Research"

#### Scenario: A click elsewhere
- **WHEN** the user chooses Rename Space…, types "Research" and clicks the page
- **THEN** the field closes and the header shows "Research"

#### Scenario: Another Space during the edit
- **WHEN** a window shows "Home", the user chooses Rename Space…, types "House" and presses Opt+Cmd+Right
- **THEN** the window shows the next Space, whose name is unchanged, and "Home" is now "House"

#### Scenario: Empty name
- **WHEN** the user clears the name and presses Return
- **THEN** the Space keeps its earlier name

### Requirement: Space icon
Change Space Icon…, and the icon buttons in the New Space form and Manage Spaces, SHALL open macOS's emoji picker, and the emoji the user chooses SHALL become the Space's icon. Choosing an icon SHALL show no text field: typing SHALL NOT change the icon, and only one emoji SHALL be kept. Delete while choosing, or Remove Space Icon, SHALL remove the icon. The header SHALL show the icon before the name, and the switcher SHALL show a Space's icon, or a dot for a Space without one.

#### Scenario: Choosing an icon
- **WHEN** the user chooses Change Space Icon… and picks 📚 in the emoji picker
- **THEN** the header and the Space's item in the switcher show 📚

#### Scenario: Replacing an icon
- **WHEN** a Space's icon is 📚 and the user picks ✈️
- **THEN** the Space's icon is ✈️ alone

#### Scenario: Typing a letter
- **WHEN** the user types "a" while choosing an icon
- **THEN** the Space's icon doesn't change

#### Scenario: Removing the icon
- **WHEN** the user chooses Change Space Icon… and presses Delete
- **THEN** the header shows the name alone, and the switcher shows a dot for the Space

#### Scenario: Remove Space Icon
- **WHEN** a Space's icon is 📚 and the user chooses Remove Space Icon in the header's menu
- **THEN** the header shows the name alone, and the switcher shows a dot for the Space

### Requirement: Reordering Spaces
The user SHALL be able to reorder Spaces by dragging a Space's item in the footer's switcher to another place in it. The new order SHALL show at once in every window's switcher and in the Spaces menu, and Ctrl+1 to Ctrl+9 and Next and Previous Space SHALL follow it. Esc during the drag SHALL cancel it, as it does for the sidebar's other drags: the item SHALL go back to its place and the order SHALL NOT change.

#### Scenario: Dragging a Space
- **WHEN** the Spaces are "Home", "Work" and "Travel", and the user drags "Travel" before "Home" in the switcher
- **THEN** the switcher and the Spaces menu show "Travel", "Home", "Work", and Ctrl+1 shows "Travel"

#### Scenario: Esc during the drag
- **WHEN** the Spaces are "Home", "Work" and "Travel", and the user drags "Travel" before "Home" in the switcher, presses Esc and lets go
- **THEN** "Travel" goes back to its place, and the order stays "Home", "Work", "Travel"

#### Scenario: The order persists
- **WHEN** the user reorders Spaces, quits Clair and relaunches it
- **THEN** the Spaces are in the new order

### Requirement: Deleting a Space
Delete Space SHALL be disabled for the only Space. Deleting a Space with no tabs, no pinned tabs and no folders SHALL happen at once. Otherwise Clair SHALL first ask for confirmation in a dialog, saying that its tabs will close; on confirmation its tabs SHALL close in every window and its pinned tabs and folders SHALL be removed. Each window that showed the Space SHALL then show the Space before it, or the one after when it was first.

#### Scenario: The only Space
- **WHEN** there is one Space and the user opens its header's menu
- **THEN** Delete Space is disabled

#### Scenario: Space with tabs
- **WHEN** the user deletes the second of three Spaces, which has two tabs, and confirms
- **THEN** the two tabs close, the Space leaves the switcher, and the window shows the first Space

#### Scenario: Cancelled
- **WHEN** the user cancels the confirmation
- **THEN** the Space and its tabs are untouched

#### Scenario: Space with pinned tabs only
- **WHEN** the user deletes a Space whose only tabs are two pinned tabs, none open, and confirms
- **THEN** the pinned tabs are removed with the Space, and the profile's favorites stay

#### Scenario: Space with an empty folder only
- **WHEN** the user deletes a Space whose only item is an empty folder
- **THEN** Clair asks for confirmation, and on confirmation the folder is removed with the Space

### Requirement: Manage Spaces dialog
Manage Spaces…, in the Spaces menu and the Space header's menu, SHALL open a dialog on the window, with every Space in order on the left, each with its icon, name and number of tabs, and the selected Space's name, icon and profile popup (`profiles`) on the right. It SHALL open with the window's Space selected, and "Done" or Esc SHALL close it.

#### Scenario: Opening
- **WHEN** a window shows "Work" and the user chooses Manage Spaces…
- **THEN** the dialog lists every Space in order with "Work" selected, and shows its name, icon and profile

#### Scenario: Closing
- **WHEN** the user clicks "Done"
- **THEN** the dialog closes and the window shows the Space it showed before, unless that Space was removed

### Requirement: Editing Spaces in the dialog
In the Manage Spaces dialog the user SHALL be able to add a Space, remove the selected one, drag Spaces to reorder them, and edit the selected Space's name and icon. Each change SHALL apply at once, in every window. Removing a Space SHALL follow the same rules and confirmation as Delete Space.

#### Scenario: Reordering
- **WHEN** the user drags the last Space to the top of the list
- **THEN** it is first in the list and in every window's switcher

#### Scenario: Renaming
- **WHEN** the user changes the selected Space's name to "Research"
- **THEN** its row, the sidebar's header and the Spaces menu show "Research"

#### Scenario: Adding
- **WHEN** the user clicks Add
- **THEN** a new Space is last in the list, selected, with its name field focused

#### Scenario: Removing a Space with tabs
- **WHEN** the user selects a Space with tabs and clicks Remove
- **THEN** the dialog asks for confirmation in place of its list, and on confirmation the Space leaves the list

#### Scenario: The only Space
- **WHEN** there is one Space
- **THEN** Remove is disabled

### Requirement: Tabs belong to a Space
Every tab outside incognito, guest and blank windows SHALL belong to exactly one Space, except a favorite's tab, which belongs to its profile (`favorites`). A new tab outside them SHALL join the Space its window shows, whether it comes from Cmd+T, a link, an extension or another app.

#### Scenario: New tab
- **WHEN** a window shows "Work" and the user opens a tab with Cmd+T
- **THEN** the tab is listed in "Work" and in no other Space

#### Scenario: Link opened in a new tab
- **WHEN** the user Cmd-clicks a link in a tab of "Work"
- **THEN** the new tab is listed in "Work"

#### Scenario: A favorite's tab
- **WHEN** the user opens the favorite "Mail" in "Work" and switches to "Home", which uses the same profile
- **THEN** "Mail" is in neither Space's list, and its tile shows in both

### Requirement: Moving a tab to another Space
Choosing a Space in Move to › in a tab row's context menu SHALL put a Today tab at the top of that Space's list and a pinned tab at the end of its pinned section. Moving the active tab SHALL switch the window to that Space, showing the tab; moving another tab SHALL leave the window as it is and show "Tab was moved to" and the Space's name, in the popup Copy URL uses. Within a profile the tab SHALL keep its page; across profiles, `profiles` applies.

#### Scenario: Moving the active tab
- **WHEN** a window shows "Home" on a tab, and the user moves that tab to "Research"
- **THEN** the window shows "Research" with the tab first in its list and active, and "Home" no longer lists it

#### Scenario: Moving a tab
- **WHEN** a window shows "Home" on the tab "Docs", and the user moves the tab "Maps", which has a half-filled form, to "Research", which uses the same profile
- **THEN** the window keeps showing "Docs" in "Home", "Maps" is first in "Research" with the form as it was, and a notice says "Tab was moved to Research"

#### Scenario: One Space
- **WHEN** there is one Space
- **THEN** Move to lists no Space, only Favorites

#### Scenario: Moving a pinned tab
- **WHEN** "Research" has two pinned tabs, and the user moves the pinned tab "Mail" from "Home" to "Research"
- **THEN** "Mail" is the third pinned tab of "Research", with its pinned URL and name, and "Home" no longer lists it

### Requirement: What Move to lists
Move to › in the menu of a Today tab, a pinned tab, a split of either or a selection of them SHALL list Favorites first, beside a star, which makes them favorites (`favorites`), then, with more than one Space, a divider and every other Space. Incognito, guest and blank windows SHALL offer no Move to ›.

#### Scenario: Several Spaces
- **WHEN** a window shows "Home", there are also "Work" and "Research", and the user opens Move to in a tab's menu
- **THEN** it lists Favorites beside a star, a divider, "Work" and "Research"

#### Scenario: One Space
- **WHEN** there is one Space and the user opens Move to in a tab's menu
- **THEN** it lists Favorites alone, with no divider

### Requirement: Tab chosen after a close
When the user closes the active tab, the window SHALL show the tab it was selected from, if the Space still lists it; else the row above; else the row below, among every row the sidebar lists, one another window shows included. With no tab to show, the window SHALL stay on the Space with no tab and the command bar open ("A window with no tab"), never on another Space's tab.

#### Scenario: Back to where the user came from
- **WHEN** the rows are E, D, C, B, A, and the user selects A, then C, then closes C
- **THEN** A is active

#### Scenario: The row above
- **WHEN** a close has just made E active in the rows F, E, B, and the user closes E
- **THEN** F, the row above, is active

#### Scenario: The top row
- **WHEN** the top row is active, wasn't selected from another tab, and the user closes it
- **THEN** the row below is active

#### Scenario: The Space's last tab
- **WHEN** the user closes the only tab of "Work" while "Home" has tabs and no favorite's page is open
- **THEN** the window keeps showing "Work", with no tab and the command bar open, "Work" lists no tab, and no tab of "Home" is shown or moved

#### Scenario: Closing an empty Space's new tab page
- **WHEN** the only tab of "Work" is on its new tab page, as one opened on `chrome://newtab`, no favorite's page is open, "Home" has tabs, and the user closes it
- **THEN** the window keeps showing "Work", with no tab and the command bar open

#### Scenario: A tab that went back to its new tab page
- **WHEN** the only tab of "Work" was opened on `chrome://newtab` and loaded `example.com`, and the user goes back to the new tab page and closes the tab
- **THEN** the window keeps showing "Work", with no tab and the command bar open

#### Scenario: A new tab page that is loading another page
- **WHEN** the only tab of "Work" is on its new tab page, the user presses Cmd+L, enters `example.com` and closes the tab before the page has loaded
- **THEN** the window keeps showing "Work", with no tab

#### Scenario: Staying on a page that asks
- **WHEN** the user closes the active tab, its page asks whether to leave, and the user cancels
- **THEN** the tab stays active, the command bar stays closed, and closing it again still returns to the tab the user selected it from

#### Scenario: Leaving a page that asks
- **WHEN** the rows are B, P, A, the user selects A, then P, closes P, and confirms leaving its page
- **THEN** A is active, and the window shows the same Space

#### Scenario: The row above lives in another window
- **WHEN** the user closes the active tab, and the row above it was opened in another window and isn't showing there
- **THEN** this window shows the row above

#### Scenario: The next tab is showing in another window
- **WHEN** the user closes the active tab, and the row above it is showing in another window
- **THEN** this window shows the row above, and the other window shows its still

### Requirement: Closing another window's tab
When the user closes a tab that another window shows, that window SHALL show its next tab as for a close of its own, among the tabs no other window shows, so it never takes the tab the user is looking at.

#### Scenario: Closing the other window's tab
- **WHEN** window A shows "Notes", window B shows "Docs", the row below "Notes", and "Other" below it, and the user closes "Docs" from A
- **THEN** B shows "Other", and A keeps showing "Notes"

### Requirement: Tab commands follow the Space
Tabs › Next Tab (Opt+Cmd+Down), Previous Tab (Opt+Cmd+Up), Cmd+1 to Cmd+9 and Close Tabs Below SHALL act on the rows the sidebar lists, pinned tabs first and then Today tabs, in its order, whichever window holds them, and never on a tab of another Space or on favorites. Selecting a pinned tab whose page isn't open SHALL open it. Ctrl+Shift+PageDown and Ctrl+Shift+PageUp SHALL move the active row one row down or up within its section, stopping at its ends. Ctrl+Tab follows `tab-switcher`.

#### Scenario: Moving a row with the keyboard
- **WHEN** a window shows "Work", whose rows are X, Y and Z, Z is active, and the user presses Ctrl+Shift+PageUp
- **THEN** the rows are X, Z and Y, and Z is still active

#### Scenario: Cmd+number
- **WHEN** a window shows "Work", whose rows are X, Y and Z, and the user presses Cmd+2
- **THEN** Y is active

#### Scenario: Next tab at the Space's end
- **WHEN** the last row of the Space is active and the user presses Opt+Cmd+Down
- **THEN** the first row of the same Space is active

#### Scenario: Cmd+number on a tab from another window
- **WHEN** a window shows "Work", whose rows are X, Y and Z, Y was opened in another window, and the user presses Cmd+2
- **THEN** this window shows Y

#### Scenario: Cmd+number with pinned tabs and favorites
- **WHEN** the profile has three favorites, "Work" has the pinned tabs P and Q, Q isn't open, and the Today tabs X and Y, and the user presses Cmd+2
- **THEN** Q opens at its pinned URL and is active

#### Scenario: Moving a row stops at its section
- **WHEN** the first Today tab is active and the user presses Ctrl+Shift+PageUp
- **THEN** nothing moves, and the tab stays unpinned

### Requirement: Spaces restored after a relaunch
After Clair quits and relaunches, each restored tab SHALL return to its Space at its place in the Space's order, whichever windows come back (`browser-window`, "Windows restored at launch"). A tab whose Space no longer exists SHALL join the Space its window shows.

#### Scenario: Relaunch
- **WHEN** the user quits with a window showing "Work", which has three tabs, while "Home" has two, and relaunches
- **THEN** the window shows "Work", listing its three tabs in order, and switching to "Home" lists its two

#### Scenario: Two windows, not restored
- **WHEN** the user quits with two windows open, which opened tabs of "Work" between them, and relaunches with restoring windows off (`browser-window`)
- **THEN** the one window lists every one of those tabs in "Work", in order

#### Scenario: Reopen Closed Tab
- **WHEN** the user closes a tab of "Work", switches to "Home" and chooses Restore Last Closed Tab
- **THEN** the tab comes back in "Work", and the window shows "Work"

#### Scenario: Reopening a tab of a deleted Space
- **WHEN** the user closes a tab of "Work", deletes "Work", and chooses Restore Last Closed Tab in a window showing "Home"
- **THEN** the tab comes back in "Home"

### Requirement: One tab list for every window
Every window showing a Space SHALL list the same tabs for it, in the same order, whichever window they were opened in. A change made in one window, such as opening, closing or reordering a tab, SHALL show in the others at once.

#### Scenario: Two windows on one Space
- **WHEN** two windows show "Home" and the user opens a tab in the first
- **THEN** the second window's sidebar lists the new tab at the top too

#### Scenario: Reordering
- **WHEN** the user drags a tab to the bottom of the list in one window
- **THEN** it is at the bottom of the list in the other window

#### Scenario: New window
- **WHEN** the user presses Cmd+N in a window showing "Work", which has three tabs
- **THEN** the new window shows no tab, and its sidebar lists the three tabs and no other

### Requirement: A tab shows in one window at a time
Selecting a tab that another window shows SHALL show its live page in this window, without reloading it. The other window SHALL keep the tab's row highlighted and show a faded still of the page as it was at that moment, with an empty URL field and with back, forward and reload disabled. Focusing that window, by any click in it, SHALL bring the live page back to it and leave the still in the window it came from.

#### Scenario: Taking a tab
- **WHEN** window A shows the tab "Docs" and the user selects "Docs" in window B
- **THEN** B shows the live page, and A shows a faded still of it with "Docs" still highlighted

#### Scenario: Taking it back
- **WHEN** the user then clicks anywhere in window A
- **THEN** A shows the live page and B shows the faded still

#### Scenario: The still doesn't update
- **WHEN** the page changes while window A shows its still
- **THEN** A's still stays as it was

#### Scenario: A tab no window shows
- **WHEN** the user selects a tab that was opened in another window and isn't showing there
- **THEN** this window shows its page as it was, and the other window is unchanged

### Requirement: A tab goes back to its still
When the window that took a tab shows another tab, and no window shows the taken tab, the window showing a still of it SHALL show its live page again, without being focused, as in Arc.

#### Scenario: Giving it back
- **WHEN** window A shows a still of "Docs", which window B took, and the user selects another tab in B
- **THEN** A shows the live page of "Docs" again, and B shows the other tab

### Requirement: A window that loses its tab shows no tab
When the tab a window shows a still of is closed, the window SHALL show no tab in the Space it shows ("A window with no tab"), with the command bar open. A click in a window showing a still first takes its tab back, as for any click in it; the user then selects another tab or Space there as usual.

#### Scenario: The still's tab closes
- **WHEN** window A shows a still of "Docs" and the user closes "Docs" in window B
- **THEN** A shows no tab, with the command bar open, and the Space lists no new tab

#### Scenario: Moving on
- **WHEN** window A shows a still of "Docs", the user clicks another tab's row in A, then clicks it again
- **THEN** the first click shows "Docs" live in A and leaves B a still of it, as in Arc, and the second shows the other tab in A and "Docs" live in B again

### Requirement: Closing a window keeps its tabs
Closing a window that isn't incognito, guest or blank while another such window is open SHALL keep its tabs, which stay listed in their Spaces in the remaining windows. Closing the last such window SHALL close its pages, each with its usual leave-page confirmation, and keep its Today tabs and Today splits for the window that opens next (`browser-window`, "Reopening with no window open"). Pinned tabs and favorites whose pages were open SHALL come back not open, as in Arc.

#### Scenario: Another window is open
- **WHEN** two windows are open and the user closes the one showing the tab "Docs"
- **THEN** "Docs" is still listed in the other window, and selecting it shows the page without reloading it

#### Scenario: The last window
- **WHEN** one window is open, with the Today tabs "Docs" and "Maps" in "Work", and the user closes it and clicks Clair's Dock icon
- **THEN** a window opens showing "Work", which lists "Docs" and "Maps" in the order they had

#### Scenario: Open pinned tabs and favorites
- **WHEN** the last window closes while the pinned tab "Spec" and the favorite "Mail" are open, and the user reopens the window
- **THEN** "Spec" is listed and "Mail" has its tile, neither is open, and selecting either opens it at its pinned URL

#### Scenario: Tabs of two profiles
- **WHEN** the last window, which opened Today tabs in "Home" and in "Work", a Space of another profile, is closed and reopened
- **THEN** "Home" and "Work" list the Today tabs they had, each loaded in its profile

#### Scenario: Closing an emptied Space's new tab page
- **WHEN** the only tab of "Work" is on its new tab page, "Home" lists "Docs", and the user presses Cmd+W twice, which closes the tab and then the window, and reopens it
- **THEN** the window shows "Work" with no tab and the command bar open, and "Home" lists "Docs"

#### Scenario: Quitting isn't a window close
- **WHEN** the user quits with a window open, in which the pinned tab "Spec" is open, and relaunches
- **THEN** "Spec" is open again (`browser-window`, "Tabs always restored at launch")

### Requirement: Staying keeps every tab of the window
A window whose close the user cancels, by staying on a page that asks before it's left, SHALL keep every tab it had, of every profile, with its page as it was: no tab SHALL close or reload before every page that asks has agreed.

#### Scenario: Staying on a page that asks
- **WHEN** the last window opened tabs in "Home" and in "Work", a Space of another profile, a page in "Home" asks before it's left, and the user closes the window and chooses to stay
- **THEN** the window stays open, and every tab of "Home" and "Work" is still listed with its page as it was, none reloaded

### Requirement: Closing a window keeps the Space last shown
Closing a window SHALL leave the Space last shown as it was when the user closed it, whichever order its tabs close in, and the sidebar SHALL NOT show another Space while they close. A page that asks before it's left SHALL still show its tab, in its Space, while it asks; if the user stays, the window SHALL stay on that tab and its Space SHALL be the Space last shown.

#### Scenario: The last window of several Spaces
- **WHEN** the last window shows "Work", "Home" and "Travel" also have tabs, and the user closes the window and reopens it
- **THEN** the sidebar shows no other Space while the window closes, and the reopened window shows "Work"

#### Scenario: Quitting after the window closed
- **WHEN** the last window shows "Work" while "Travel", the last Space in the switcher, has tabs, and the user closes the window, quits and relaunches
- **THEN** Clair launches showing "Work"

#### Scenario: A page that asks in another Space
- **WHEN** the window shows "Work", a page in "Home" asks before it's left, and the user closes the window
- **THEN** the window shows that page's tab in "Home" with the confirmation over it

#### Scenario: Staying after the Space changed
- **WHEN** the user then chooses to stay
- **THEN** the window stays on that tab in "Home", and a new window opens on "Home"

#### Scenario: Leaving after the Space changed
- **WHEN** the user instead chooses to leave, and reopens the window
- **THEN** the window shows "Work"

### Requirement: A Peek moves with its tab
When a tab with a Peek moves to another window, by being selected there or because its window closed, its Peek SHALL move with it and stay open, as in Arc, with its page as it was. A window showing a still of that tab SHALL show the tab's own page in the still, without the Peek, and SHALL NOT show the Peek's badge on the tab's row.

#### Scenario: Tab with a Peek taken by another window
- **WHEN** window A shows a tab with a Peek and the user selects that tab in window B
- **THEN** B shows the tab with its Peek, without reloading either page

#### Scenario: The still of a tab with a Peek
- **WHEN** window A shows a tab with a Peek and the user selects that tab in window B
- **THEN** A shows a faded still of the tab's page with no Peek over it, and the tab's row in A has no Peek badge

#### Scenario: Peek's window closes
- **WHEN** two windows are open and the user closes the one showing a tab with a Peek
- **THEN** the tab's row in the other window still shows the Peek's badge, and selecting it shows the tab with its Peek

### Requirement: Stills end with the session
After a relaunch with session restore, no window SHALL show a still, and no tab SHALL be listed twice.

#### Scenario: Relaunch with a still showing
- **WHEN** the user quits while a window shows a still of a tab, and relaunches
- **THEN** that window shows no still, on another tab of its Space or with no tab, and the tab is listed once

### Requirement: The next tab among pinned tabs and favorites
For the tab chosen after a close, a favorite the user came from SHALL count as the tab it was selected from, and pinned tabs whose page isn't open SHALL be passed over as rows. With no other open row, the window SHALL show the profile's most recently active open favorite, and closing a favorite SHALL show the Space's first open row, else another open favorite. A close SHALL NOT open a page that isn't open. With no tab to show, the window SHALL show no tab in the Space.

#### Scenario: A closed pinned tab above
- **WHEN** the rows are the pinned tab M, whose page isn't open, then the Today tabs T and U, U wasn't selected from another tab, and the user closes T
- **THEN** U is active, and M stays closed

#### Scenario: Back to a favorite
- **WHEN** the user selects the Today tab T from the open favorite "Mail", then closes T
- **THEN** "Mail" shows

#### Scenario: The last Today tab with an open pinned tab
- **WHEN** the rows are the open pinned tab P, the pinned tab M, whose page isn't open, and the Today tab T, and the user closes T
- **THEN** P is active, and M stays closed

#### Scenario: The Space's only open tab is a pinned tab
- **WHEN** the pinned tab "Mail" is the Space's only open tab, the Space has no Today tabs, no favorite's page is open, and the user chooses Close and Keep Pinned
- **THEN** the window stays on the Space, with no tab and the command bar open, and "Mail" keeps its row

#### Scenario: Only pinned tabs that aren't open
- **WHEN** the Space's only open tab is the Today tab T, its pinned tabs' pages aren't open, no favorite's page is open, and the user closes T
- **THEN** the window stays on the Space, with no tab, the Space lists no Today tab, and no pinned tab's page opens

#### Scenario: The Space's last tab with an open favorite
- **WHEN** the favorite "Mail" is open, the Space's only tab T wasn't selected from another tab, and the user closes T
- **THEN** "Mail" shows, and the command bar stays closed

#### Scenario: A favorite with another favorite open
- **WHEN** the favorites "Mail" and "Calendar" are open, the Space has no open row, and the user closes "Mail"
- **THEN** "Calendar" shows, and the command bar stays closed

#### Scenario: The last open favorite
- **WHEN** the favorite "Mail" is the only open tab the window could show, and the user closes it
- **THEN** the window stays on the Space, with no tab and the command bar open

#### Scenario: A new tab page with an open favorite
- **WHEN** the only tab of "Work" is on its new tab page, the favorite "Mail" is open, and the user closes that tab
- **THEN** "Mail" shows, and the window stays open

#### Scenario: A pinned tab on the new tab page
- **WHEN** the Space's only open tab is a pinned tab showing the new tab page, no favorite's page is open, and the user closes it
- **THEN** the window stays on the Space, with no tab and the command bar open

### Requirement: Tab commands and folders
The rows the tab commands act on SHALL include the tabs of open folders, at every depth, in the sidebar's order, and SHALL leave out the tabs a closed folder doesn't list (`tab-folders`). Ctrl+Shift+PageDown and Ctrl+Shift+PageUp SHALL move a folder's tab within its folder, past a folder in it as past one tab, stopping at its ends.

#### Scenario: A closed folder
- **WHEN** "Work" has the pinned tab P, then the closed folder "Docs" holding S, whose page isn't open, then the Today tab X, P is active, and the user presses Opt+Cmd+Down
- **THEN** X is active, and S stays closed

#### Scenario: An open folder
- **WHEN** "Docs" is open instead, and the user presses Cmd+2
- **THEN** S is active

#### Scenario: Moving a folder's tab
- **WHEN** S is the first of the two tabs in "Docs", S is active, and the user presses Ctrl+Shift+PageUp
- **THEN** nothing moves

#### Scenario: A nested folder
- **WHEN** "Work" has the open folder "Docs", which holds S and then the open folder "Drafts" holding T, S is active, and the user presses Opt+Cmd+Down
- **THEN** T is active

#### Scenario: An open folder in a closed one
- **WHEN** "Docs" is closed instead, and doesn't list T, though its page is open
- **THEN** Opt+Cmd+Down passes over T

#### Scenario: Moving past a nested folder
- **WHEN** "Docs" holds S and then the folder "Drafts", S is active, and the user presses Ctrl+Shift+PageDown
- **THEN** S is after "Drafts" in "Docs", outside "Drafts"

### Requirement: A tab closed by its page or an extension
When a page closes its own tab, as with `window.close()`, or an extension closes it, and the window shows that tab, the window SHALL first show the tab a close by the user would: a row of the same Space, an open favorite, or else no tab. Such a close SHALL NOT change the window's Space and SHALL NOT close the window. A page that asks before leaving SHALL keep its tab active until the user answers.

#### Scenario: A page closes its tab
- **WHEN** "Work" lists T above U, "Home" has tabs, T is active and wasn't selected from another tab, and T's page calls `window.close()`
- **THEN** U is active and the window still shows "Work"

#### Scenario: A page closes the Space's last tab
- **WHEN** T is the only tab of "Work", "Home" has tabs, no favorite's page is open, and T's page calls `window.close()`
- **THEN** the window keeps showing "Work", with no tab, and no tab of "Home" is shown

#### Scenario: An extension closes the Space's new tab page
- **WHEN** the only tab of "Work" is on its new tab page, "Home" has tabs, and an extension removes that tab
- **THEN** the window stays open on "Work", with no tab

#### Scenario: A page that asks before leaving
- **WHEN** the active tab's page asks before leaving, an extension removes the tab, and the user chooses to stay
- **THEN** the tab stays active, and the command bar stays closed

#### Scenario: A pane of the shown split
- **WHEN** the window shows a split of T and U, and T's page calls `window.close()`
- **THEN** U shows by itself, in the same Space

### Requirement: Number shortcuts for Spaces and tabs
The number keys with one of Ctrl and Cmd SHALL show the first nine Spaces, and with the other SHALL select tabs: 1 to 8 the row of that number, and 9 the last row. Which is which SHALL follow the "Shortcut for Spaces" preference (`settings-window`): Ctrl for Spaces and Cmd for tabs unless the user chose Cmd for Spaces. A change SHALL apply to every open window at once.

#### Scenario: The default
- **WHEN** no value is stored for the preference, a window shows the first of three Spaces, and the user presses Ctrl+3 and then Cmd+2
- **THEN** the window shows the third Space, and then its second row is active

#### Scenario: Cmd for Spaces
- **WHEN** the preference is Cmd, a window shows the first of three Spaces, and the user presses Cmd+3
- **THEN** the window shows the third Space, and its active tab is the one the Space shows, not its third row

#### Scenario: Ctrl for tabs
- **WHEN** the preference is Cmd, a window shows "Work", whose rows are X, Y and Z, and the user presses Ctrl+2
- **THEN** Y is active, and the window still shows "Work"

#### Scenario: The last tab
- **WHEN** the preference is Cmd, a window shows "Work", whose rows are X, Y and Z, X is active, and the user presses Ctrl+9
- **THEN** Z is active

#### Scenario: Changing it while a window is open
- **WHEN** a window shows the first of three Spaces, the user chooses "Command (⌘1–9)" in Settings, and then presses Cmd+2 in the window
- **THEN** the window shows the second Space, without a relaunch

#### Scenario: More than nine Spaces
- **WHEN** the preference is Cmd and there are ten Spaces
- **THEN** no number key shows the tenth Space

### Requirement: Number shortcuts come before the page
A number shortcut that has a Space to show or a row to select SHALL act whatever the page does with the key, and the page SHALL NOT receive it. This SHALL hold for the Spaces' and the tabs' shortcut alike, whichever modifier the preference gives each. A number with no Space or row to act on SHALL go to the page as any other key, as SHALL the Spaces' numbers in a window without Spaces. A page that holds the keyboard lock in full screen SHALL still receive every key.

#### Scenario: A page that uses the Spaces' key
- **WHEN** the preference is Ctrl, a window shows the first of three Spaces, its page handles Ctrl+2 and prevents its default, and the user presses Ctrl+2 with the page focused
- **THEN** the window shows the second Space, and the page receives no key event for it

#### Scenario: A page that uses the tabs' key
- **WHEN** the preference is Ctrl, a window shows "Work", whose rows are X, Y and Z, X is active, its page handles Cmd+2 and prevents its default, and the user presses Cmd+2 with the page focused
- **THEN** Y is active, and X's page receives no key event for it

#### Scenario: Cmd chosen for Spaces
- **WHEN** the preference is Cmd, a window shows the first of three Spaces, whose rows are X, Y and Z, its page handles Cmd+2 and Ctrl+3 and prevents their defaults, and the user presses Cmd+2, comes back, and presses Ctrl+3, each with the page focused
- **THEN** the window shows the second Space and then, back in the first, Z is active, and the page receives neither key

#### Scenario: The last tab
- **WHEN** the preference is Ctrl, a window's rows are X, Y and Z, X is active, its page handles Cmd+9, and the user presses Cmd+9 with the page focused
- **THEN** Z is active, and the page doesn't receive the key

#### Scenario: A number past the last Space
- **WHEN** the preference is Ctrl, there are three Spaces, the page handles Ctrl+5, and the user presses Ctrl+5 with the page focused
- **THEN** the page receives the key, and the window shows the same Space

#### Scenario: A number past the last row
- **WHEN** the preference is Ctrl, a window's rows are X, Y and Z, the page handles Cmd+5, and the user presses Cmd+5 with the page focused
- **THEN** the page receives the key, and the active tab stays the same

#### Scenario: A window without Spaces
- **WHEN** the preference is Ctrl, an incognito window's page handles Ctrl+2, and the user presses Ctrl+2 with the page focused
- **THEN** the page receives the key

#### Scenario: Keyboard lock
- **WHEN** a page in full screen holds the keyboard lock and the user presses Ctrl+2 and then Cmd+2
- **THEN** the page receives both keys, and neither the Space nor the active tab changes

### Requirement: Named number shortcuts mean the chosen keys
Where a requirement of any capability names Ctrl+1 to Ctrl+9 for Spaces, or Cmd+1 to Cmd+9 for tabs, it SHALL mean the keys the "Shortcut for Spaces" preference gives Spaces or tabs, which are those keys by default. The Spaces menu SHALL show the keys in use beside each of the first nine Spaces, and they SHALL work before the menu is first opened.

#### Scenario: The menu's keys follow the preference
- **WHEN** the user chooses "Command (⌘1–9)" in Settings and opens the Spaces menu
- **THEN** the second Space's item shows ⌘2

#### Scenario: Reordering with Cmd chosen
- **WHEN** the preference is Cmd, the Spaces are "Home", "Work" and "Travel", the user drags "Travel" before "Home" in the switcher, and presses Cmd+1
- **THEN** the window shows "Travel"

#### Scenario: A tab and its Peek with Cmd chosen
- **WHEN** the preference is Cmd, the second tab has a Peek, and the user presses Ctrl+2
- **THEN** the second tab is active and shows its Peek, as `peek` says of Cmd+2 by default

### Requirement: A window with no tab
A window with no tab to show SHALL show none: no row highlighted, and the logo and shortcuts in the page area (`new-tab-page`). The Space's list SHALL gain no tab until the user opens a page, and the window SHALL leave none there when it closes or shows a tab. Incognito, guest and blank windows SHALL do the same with their own tabs.

#### Scenario: Opening a page
- **WHEN** a window shows "Work" with no tab, and the user types `example.com` in its command bar and presses Return
- **THEN** a tab opens `https://example.com/` at the top of "Work", and it is active

#### Scenario: Dismissing the command bar
- **WHEN** a window shows "Work" with no tab and the user presses Esc
- **THEN** the command bar closes, the window still shows no tab, and "Work" lists no new tab

#### Scenario: Selecting a tab
- **WHEN** a window shows "Work" with no tab and the user clicks the row "Docs"
- **THEN** the window shows "Docs", and "Work" lists the tabs it listed before

#### Scenario: Other windows
- **WHEN** window A shows "Work" and the user presses Cmd+N
- **THEN** A's sidebar lists no new row

#### Scenario: A new window closed unused
- **WHEN** a window shows "Work", and the user presses Cmd+N and closes the new window without opening a page
- **THEN** "Work" lists the tabs it listed before

#### Scenario: An incognito window
- **WHEN** the user opens an incognito window
- **THEN** it shows no tab, with the command bar open, and its sidebar lists no tab

#### Scenario: An incognito window's last tab
- **WHEN** an incognito window lists one tab and the user closes it
- **THEN** the window stays open, with no tab and the command bar open

### Requirement: The command bar opens by itself with no tab
The command bar SHALL open by itself, for a new tab (`command-bar`), when a window opens with no tab, when a close leaves it with none, and when it switches to a Space that lists no tab, where opening one is what the user does next. A Space switch SHALL otherwise close the command bar, and SHALL leave it closed on a Space that lists tabs, also when the window shows none of them.

#### Scenario: A Space that lists no tab
- **WHEN** a window switches to a Space that lists no tab
- **THEN** the window shows no tab, with the command bar open

#### Scenario: A Space whose tabs the window never showed
- **WHEN** a new window switches to "Work", which lists "Docs" and which it never showed
- **THEN** the window shows no tab, with the command bar closed

#### Scenario: A close that leaves none
- **WHEN** the user closes the only tab a window could show
- **THEN** the window shows no tab, with the command bar open

### Requirement: What a new window shows
A window that isn't incognito, guest or blank, opened while another such window is open, SHALL show the Space of the window it was opened from, or the Space last shown when that window is incognito, guest or blank, with no tab and the command bar open. With none open, it SHALL open as `browser-window`, "Reopening with no window open", says.

#### Scenario: From a window
- **WHEN** a window shows "Work", and the user presses Cmd+N in it
- **THEN** the new window shows "Work" with no tab and the command bar open

### Requirement: Commands in a window with no tab
In a window with no tab, Close Tab SHALL close the window. The commands that act on the shown tab or its page, such as Reload, Back, Forward, Find, Print, Copy URL and the developer tools, SHALL do nothing, and their menu items SHALL be disabled. Commands that need no tab, such as New Tab, New Window, switching Spaces and selecting a row, SHALL work as in any window.

#### Scenario: Close Tab
- **WHEN** a window shows "Work" with no tab, "Home" has tabs, and the user presses Cmd+W
- **THEN** the window closes

#### Scenario: Closing the last tab, then the window
- **WHEN** the user closes the only tab of "Work" and presses Cmd+W again
- **THEN** the first press leaves the window with no tab, and the second closes the window

#### Scenario: Reload
- **WHEN** a window shows no tab and the user presses Cmd+R
- **THEN** nothing happens, and View › Reload This Page is disabled

#### Scenario: A tab's number shortcut
- **WHEN** a window shows "Work" with no tab, "Work" lists "Docs" first, and the user presses Cmd+1
- **THEN** the window shows "Docs"
