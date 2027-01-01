# Spec Delta

## Purpose

Keeps one sidebar on every Mac signed in to the same iCloud account: what syncs and what stays on each Mac, turning it on and off, how another Mac's changes apply, and what happens when iCloud can't be used.

## ADDED Requirements

### Requirement: Sync is off until turned on
Clair SHALL sync nothing, and SHALL make no request to iCloud, until the user turns on "Sync with iCloud" (`settings-window`) on that Mac. The choice SHALL be each Mac's own.

#### Scenario: A new user
- **WHEN** the user launches Clair for the first time and never turns sync on
- **THEN** nothing of Clair's is in their iCloud, and Clair has made no request to it

#### Scenario: A second Mac
- **WHEN** sync is on on one Mac and the user installs Clair on another with the same iCloud account
- **THEN** sync is off on the second Mac until they turn it on there

### Requirement: What syncs
While sync is on, Spaces, folders, pinned tabs, Today tabs, splits and favorites SHALL be the same on every Mac that syncs with the same iCloud account: their order and places, names, custom icons, addresses, page titles and page icons, and a Space's profile.

#### Scenario: A pinned tab in a folder
- **WHEN** the user pins a tab in the folder "Trip" of "Work" on one Mac and names it "Flights"
- **THEN** "Flights" shows in "Trip" on the other Mac, in the same place, with its icon

#### Scenario: A Today tab
- **WHEN** the user opens a page in a new tab of "Work" on one Mac
- **THEN** the other Mac lists the tab in "Work", at the same place

#### Scenario: A favorite
- **WHEN** the user adds a favorite to the profile "Personal" on one Mac
- **THEN** it shows among the favorites of "Personal" on the other Mac

#### Scenario: Reordering Spaces
- **WHEN** the user moves "Home" after "Work" on one Mac
- **THEN** the other Mac shows them in that order

#### Scenario: A split
- **WHEN** the user makes a split of two Today tabs on one Mac
- **THEN** the other Mac lists the two as one split

### Requirement: What never syncs
Sync SHALL NOT send history, bookmarks, cookies, logins, extensions, downloads, link rules, a profile's settings, or any of Clair's settings but the time for automatic closing ("The automatic closing time syncs").

#### Scenario: A signed-in site
- **WHEN** the user signs in to a site in a pinned tab on one Mac
- **THEN** the other Mac shows the pinned tab, and its page isn't signed in there

#### Scenario: An extension
- **WHEN** the user installs an extension on one Mac
- **THEN** the other Mac doesn't get it

#### Scenario: A setting
- **WHEN** the user moves the location bar to the sidebar on one Mac
- **THEN** the other Mac's location bar stays where it was

### Requirement: Tabs that stay on their Mac
Tabs of incognito, guest and blank windows, Peeks, unused new tab pages, and tabs, pinned tabs and favorites whose address isn't `http`, `https` or `chrome` SHALL stay on the Mac they are on.

#### Scenario: Incognito
- **WHEN** sync is on and the user opens tabs in an incognito window
- **THEN** nothing about them is sent to iCloud

#### Scenario: A file
- **WHEN** the user pins a tab showing a file on their disk
- **THEN** the pinned tab stays on that Mac, and the other Mac doesn't list it

#### Scenario: A synced tab opens a file
- **WHEN** a Today tab both Macs list opens a file on one Mac's disk
- **THEN** the other Mac keeps the tab with the last web address it had

### Requirement: What belongs to one Mac
Which windows are open, the Space and tab each shows, which pages are loaded, whether a folder is open or a pinned section collapsed, and the sidebar's width SHALL stay each Mac's own.

#### Scenario: Opening a folder
- **WHEN** the user opens a folder on one Mac
- **THEN** it stays closed on the other

#### Scenario: Switching Spaces
- **WHEN** the user switches to "Work" on one Mac
- **THEN** the other Mac's window keeps showing the Space it showed

### Requirement: Turning it on with nothing in iCloud
When the user turns sync on and iCloud has no sidebar of Clair's, Clair SHALL upload this Mac's without asking anything.

#### Scenario: The first Mac
- **WHEN** iCloud has no sidebar of Clair's and the user turns sync on
- **THEN** no question shows, the sidebar stays as it is, and the status becomes "Up to date" once it's uploaded

### Requirement: Turning it on with a sidebar in iCloud
When iCloud already has a sidebar of Clair's, turning sync on SHALL show a dialog titled "Which sidebar do you want to use?" with "Use iCloud's", "Replace with This Mac's" and Cancel. It SHALL say that the sidebar not chosen is replaced, and that Clair backs up the sidebar of each Mac where that happens. Clair SHALL NOT combine the two.

#### Scenario: Using iCloud's
- **WHEN** this Mac has the Space "Home", iCloud has "Work" and "Travel", and the user chooses "Use iCloud's"
- **THEN** this Mac shows "Work" and "Travel" with their tabs and favorites, and "Home" is gone

#### Scenario: Replacing iCloud's
- **WHEN** the user chooses "Replace with This Mac's"
- **THEN** this Mac's sidebar stays as it is, iCloud has it in place of the earlier one, and every other Mac that syncs shows it

#### Scenario: Cancel
- **WHEN** the user presses Esc in the dialog
- **THEN** sync stays off, and neither sidebar changes

#### Scenario: Turning it on again
- **WHEN** the user turns sync off and later on again on the same Mac
- **THEN** the dialog shows

### Requirement: Replacing iCloud's sidebar is all or nothing
Until this Mac's sidebar has been uploaded whole, iCloud's earlier one SHALL stay in use, and the other Macs SHALL keep showing it.

#### Scenario: The connection drops
- **WHEN** the user chooses "Replace with This Mac's" and the connection drops halfway
- **THEN** the other Macs keep the earlier sidebar, and this Mac finishes the upload once it's online

### Requirement: A backup before a sidebar is replaced
Before replacing a Mac's sidebar, when the user chooses "Use iCloud's" or when another Mac replaced iCloud's, Clair SHALL back up the Mac's own (`sidebar-backup`). When it can't, the sidebar SHALL stay as it is, and the status SHALL say so.

#### Scenario: Getting the sidebar back
- **WHEN** the user chose "Use iCloud's", turns sync off and restores the backup made before it
- **THEN** this Mac's sidebar is as it was before, and iCloud's stays

#### Scenario: Another Mac replaced it
- **WHEN** the user chooses "Replace with This Mac's" on one Mac
- **THEN** the other Mac backs up its sidebar, then shows the new one

#### Scenario: No room for the backup
- **WHEN** the disk is full and the user chooses "Use iCloud's"
- **THEN** this Mac's sidebar doesn't change, sync stays off, and the status says the sidebar couldn't be backed up

### Requirement: Pointing to the backup
For seven days after sync replaced a Mac's sidebar, while that backup exists, the "Sync with iCloud" card SHALL show "Your earlier sidebar was backed up." with a "Restore…" button that opens the Restore Sidebar dialog (`sidebar-backup`) with that backup selected.

#### Scenario: Restore
- **WHEN** sync replaced this Mac's sidebar yesterday and the user clicks "Restore…"
- **THEN** the Restore Sidebar dialog shows with the backup from before the replacement selected

#### Scenario: A week later
- **WHEN** eight days have passed
- **THEN** the card doesn't show the line, and Restore Sidebar… still lists the backup

### Requirement: Changes arrive by themselves
While Clair runs with sync on, and the Mac is online, a change on one Mac SHALL reach the others without the user doing anything. Clair SHALL also ask iCloud for changes at launch, when the Mac wakes, and when Clair becomes the active app.

#### Scenario: Both Macs open
- **WHEN** Clair runs on two Macs that are online and the user pins a tab on one
- **THEN** the pinned tab shows on the other, usually within a minute, with no relaunch

#### Scenario: Waking a Mac
- **WHEN** a Mac slept while the user changed the sidebar on another, and the user wakes it
- **THEN** it shows the changes once it's online

#### Scenario: Changes made offline
- **WHEN** the user closes two tabs with no connection and quits Clair, then launches it online
- **THEN** the two tabs close on the other Mac

### Requirement: Another Mac's changes don't disturb a window
Applying another Mac's changes SHALL NOT load a page, show a dialog, take the focus, open or bring forward a window, or change the tab or Space a window shows, except where the Space it shows is gone ("A Space removed on another Mac") or its whole sidebar is replaced.

#### Scenario: A new tab from another Mac
- **WHEN** another Mac opens a tab
- **THEN** it joins this Mac's list without its page loading, and its page loads once the user selects it

#### Scenario: Typing meanwhile
- **WHEN** the user is typing in a page as ten changes arrive
- **THEN** the typing goes on in the same page

### Requirement: A tab's address follows the last Mac to browse in it
When the user goes to another page in a Today tab, the other Macs SHALL open the tab at that page when they load it. A Mac that has the tab's page loaded SHALL keep its own page. A page that changes its title or address by itself SHALL NOT be sent each time it does.

#### Scenario: A tab not loaded here
- **WHEN** the user follows a link in a Today tab on one Mac, and then selects the tab on the other, where it isn't loaded
- **THEN** the other Mac opens the page the link led to

#### Scenario: A tab loaded here
- **WHEN** both Macs have the same Today tab loaded and the user follows a link on one
- **THEN** the other Mac's page stays as it is

#### Scenario: A title that counts
- **WHEN** a page changes its title every second to count unread messages
- **THEN** Clair doesn't send a change to iCloud each time

### Requirement: A pinned tab syncs its pinned page
A pinned tab and a favorite SHALL sync their pinned URL, not the page they are at. Opening one, or browsing in it, SHALL change nothing on another Mac.

#### Scenario: Navigated away
- **WHEN** the user follows a link in a pinned tab on one Mac
- **THEN** the other Mac's pinned tab stays at its pinned URL

### Requirement: Closing and removing reach every Mac
Closing a Today tab, or removing a pinned tab, favorite, split or folder, on one Mac SHALL close or remove it on the others, with its page, without asking before leaving the page. Each page closed this way SHALL come back with Restore Last Closed Tab.

#### Scenario: Closing a Today tab
- **WHEN** the user closes a Today tab on one Mac, and the other lists it but no window there shows it
- **THEN** it leaves the other Mac's list too

#### Scenario: Clear
- **WHEN** the user clicks Clear on one Mac
- **THEN** the tabs it closed close on the other Mac

#### Scenario: Bringing it back on the other Mac
- **WHEN** a Today tab closed here because another Mac closed it, and the user chooses Restore Last Closed Tab
- **THEN** the tab comes back in its Space, on both Macs

### Requirement: A tab in use stays until it's left
A tab that another Mac closed or removed SHALL stay, with its row, while a window here shows it or its Peek, while either plays sound or uses the camera, microphone or screen capture, and while its page would ask before being left. It SHALL close once none of these holds. Changing the item here meanwhile, such as by pinning, moving or renaming it, SHALL keep it, on every Mac.

#### Scenario: Reading the page
- **WHEN** the user is reading a Today tab here and closes it on the other Mac
- **THEN** it stays here until they select another tab, and then closes

#### Scenario: A form half filled in
- **WHEN** another Mac closes a tab whose page here would ask before being left
- **THEN** the tab stays, with no dialog

#### Scenario: Pinning it meanwhile
- **WHEN** the user pins that tab here before leaving it
- **THEN** it stays as a pinned tab, and shows as one on the other Mac

### Requirement: A Space removed on another Mac
When another Mac deletes a Space, it SHALL go here with its tabs, pinned tabs and folders, and a window showing it SHALL show another Space, as when it's deleted here (`spaces`). Tabs in use SHALL stay, moved to the top of the first Space's Today tabs. Something another Mac put in the Space before hearing that it was deleted SHALL show in the first Space. The last Space SHALL never go.

#### Scenario: The Space a window shows
- **WHEN** a window here shows "Travel" with the tab "Map", and the user deletes "Travel" on the other Mac
- **THEN** the window shows the Space before it, and "Map" stays in the first Space while it's in use

#### Scenario: A tab added offline
- **WHEN** one Mac deletes "Travel" while another, offline, pins a tab in it, and the second comes online
- **THEN** the pinned tab shows in the first Space on both

#### Scenario: Two Spaces deleted at once
- **WHEN** there are two Spaces, and two offline Macs each delete a different one
- **THEN** once both are online, both show the same one Space

### Requirement: Changes to different items all survive
Changes that two Macs made to different items before hearing of each other, or to different properties of one item, SHALL all survive. An item's place, which is its Space or profile, its folder and its position, SHALL count as one property. Where both changed the same property, every Mac SHALL end with the change that reached iCloud last. An item that one Mac removed and another changed SHALL be removed, except as "A tab in use stays until it's left" says.

#### Scenario: Two different tabs
- **WHEN** two offline Macs each pin another tab, and both come online
- **THEN** both show both pinned tabs

#### Scenario: Renamed here, moved there
- **WHEN** one offline Mac renames a pinned tab and another moves it to a folder
- **THEN** once both are online, both show it in the folder with the new name

#### Scenario: Renamed twice
- **WHEN** two offline Macs give the same pinned tab different names, and both come online
- **THEN** both show the same name, that of the Mac whose change reached iCloud last

#### Scenario: Removed and renamed
- **WHEN** one Mac removes a favorite while another, offline, renames it
- **THEN** once both are online, neither shows it

### Requirement: Only what the user removed is removed
Clair SHALL remove an item from iCloud only because it was closed, removed or deleted on a Mac. An item that is missing on a Mac for another reason, such as a crash or a damaged file, SHALL come back from iCloud.

#### Scenario: A lost file
- **WHEN** Clair's saved pinned tabs on one Mac are lost, and Clair launches there with sync on
- **THEN** the pinned tabs come back from iCloud, and the other Mac keeps them

### Requirement: Profiles are matched between Macs
A synced Space or favorite SHALL use the profile of the same name on each Mac. When a Mac first syncs, a profile in iCloud with no profile of its name here SHALL be this Mac's default profile if it's the other Mac's and neither has been matched, and otherwise a new profile with its name. From then on, renaming a profile that syncs SHALL rename it on every Mac.

#### Scenario: The same name
- **WHEN** both Macs have a profile "Work", and the user turns sync on on the second and uses iCloud's sidebar
- **THEN** the Spaces of "Work" open there with that Mac's own "Work" logins and history

#### Scenario: No such profile
- **WHEN** iCloud has a Space using "Client" and this Mac has no such profile
- **THEN** Clair adds a profile "Client" here, empty but for its favorites

#### Scenario: Default profiles with different names
- **WHEN** the default profile is named "Personal" on one Mac and "Home" on the other, and the second starts to use iCloud's sidebar
- **THEN** the Spaces of "Personal" use the second Mac's default profile, which is then named "Personal"

#### Scenario: Renaming
- **WHEN** the user renames "Work" to "Office" on one Mac
- **THEN** the profile is named "Office" on the other

### Requirement: Removing a profile stays on its Mac
Removing a profile on one Mac SHALL remove its favorites on the others, and SHALL NOT delete the other Macs' profile or its history, logins or extensions.

#### Scenario: Removing
- **WHEN** the user removes "Client", which no Space uses, on one Mac
- **THEN** the other Mac still lists "Client" in Settings › Profiles with its history and logins, and it has no favorites

### Requirement: The automatic closing time syncs
The choice for "Automatically close unpinned tabs" (`settings-window`) SHALL be the same on every Mac that syncs. A Mac that starts using iCloud's sidebar SHALL take its time too.

#### Scenario: A new Mac
- **WHEN** the time is "7 days" in iCloud and "3 days" here, and the user chooses "Use iCloud's"
- **THEN** it's "7 days" here

#### Scenario: Changing it
- **WHEN** the user chooses "Off" on one Mac
- **THEN** the other Mac's menu shows "Off"

### Requirement: Turning it off
Turning sync off SHALL stop it on this Mac at once, without asking. This Mac's sidebar, iCloud's, and the other Macs' sync SHALL stay as they are.

#### Scenario: Turning it off
- **WHEN** the user turns sync off and then closes a tab
- **THEN** the tab stays on the other Mac

### Requirement: Deleting iCloud's copy
While sync is on, the card SHALL have a "Delete from iCloud…" button. It SHALL ask in a dialog that says every Mac keeps its own sidebar and stops syncing. Confirming SHALL delete everything Clair keeps in iCloud and turn sync off here, and on the other Macs as they hear of it. Only a click SHALL confirm.

#### Scenario: Deleting
- **WHEN** the user clicks "Delete from iCloud…" and confirms
- **THEN** iCloud has nothing of Clair's, sync is off, and this Mac's sidebar is as it was

#### Scenario: The other Mac
- **WHEN** another Mac that synced hears of it
- **THEN** its sync turns off, its sidebar stays, and its card says that iCloud's copy was deleted

#### Scenario: Offline
- **WHEN** the Mac is offline and the user confirms
- **THEN** nothing is deleted, sync stays on, and the status says Clair couldn't reach iCloud

### Requirement: The status line
The card SHALL say how the sync stands: that it's syncing, that it's up to date, or what keeps it from syncing and, where the user can do something, what. A problem SHALL show only there: no dialog or notice SHALL show in a browser window.

#### Scenario: Offline
- **WHEN** sync is on and the Mac goes offline
- **THEN** the status says changes will sync once the Mac is online, and it says "Up to date" again after that

#### Scenario: iCloud is full
- **WHEN** the user's iCloud storage is full
- **THEN** the status says so, changes here keep working, and they sync once there is room

#### Scenario: Signed out
- **WHEN** the user isn't signed in to iCloud and turns sync on
- **THEN** sync stays off, and the card says to sign in to iCloud in System Settings

### Requirement: Another iCloud account
When the Mac's iCloud account changes to another, Clair SHALL turn sync off, keep this Mac's sidebar, send nothing to the new account, and say so in the card. Signing out SHALL pause sync, and signing in again to the same account SHALL resume it.

#### Scenario: Another account
- **WHEN** sync is on and the user signs out of iCloud and in with another account
- **THEN** sync is off, this Mac's sidebar stays, and nothing of it is in the new account's iCloud

#### Scenario: The same account
- **WHEN** the user signs out of iCloud, closes a tab, and signs in again with the same account
- **THEN** sync goes on, and the tab closes on the other Mac

### Requirement: What iCloud can read
Addresses, titles, names, icons and places SHALL be sent only to the user's private iCloud database, in its encrypted fields. Clair SHALL send nothing about sync to any server but Apple's.

#### Scenario: A record in iCloud
- **WHEN** a synced pinned tab's record is looked at in Apple's CloudKit Console
- **THEN** its address, title and name don't show

### Requirement: Different versions of Clair
A Clair SHALL leave alone what it doesn't know in an item that a newer one synced, and SHALL send it back unchanged. When a newer Clair changed the data in a way an older one would damage, the older one SHALL stop syncing, keep its sidebar, and ask for an update in the status line.

#### Scenario: A property from a newer version
- **WHEN** a newer Clair gives pinned tabs a property this one doesn't know, and the user renames such a pinned tab here
- **THEN** the other Mac shows the new name, and the property is still there

#### Scenario: A format too new
- **WHEN** iCloud's sidebar has a format newer than this Clair can read
- **THEN** nothing changes here or in iCloud, and the status asks to update Clair

### Requirement: A copy of Clair that can't use iCloud
In a Clair that isn't signed for iCloud, as one built locally, the switch SHALL be off and disabled, and the card SHALL say that this copy of Clair can't use iCloud. Clair SHALL launch and work as usual.

#### Scenario: A local build
- **WHEN** a developer runs a Clair signed ad hoc and opens Settings
- **THEN** "Sync with iCloud" is off and disabled, and says why
