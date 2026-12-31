# browser-import Specification

## Purpose

Brings a user's Spaces, favorites, pinned and Today tabs, bookmarks, history and extensions from another browser on the same Mac into Clair, or from a file another copy of Clair exported, through Clair's own import dialog.

## Requirements

### Requirement: Import menu item
The Clair menu SHALL offer "Import from Another Browser…" after Clear Browsing Data…, where Chromium's "Import Bookmarks and Settings…" stood. Choosing it SHALL open the import dialog (`dialogs`) on the frontmost browser window, or on a new window when none is open. While the dialog shows on one window, choosing the item again SHALL bring that window forward rather than open a second dialog.

#### Scenario: Opening the dialog
- **WHEN** the user chooses Clair › Import from Another Browser…
- **THEN** the frontmost window dims and shows the import dialog's first step

#### Scenario: No window open
- **WHEN** no browser window is open and the user chooses the item
- **THEN** a window opens and shows the import dialog

#### Scenario: Already showing
- **WHEN** the dialog shows on one window, another window is frontmost, and the user chooses the item
- **THEN** the window with the dialog comes forward, and no second dialog opens

### Requirement: Choosing a browser
The first step SHALL be titled "Import from your old browser", with the message "Import everything you need from your old browser to hit the ground running with Clair.", and SHALL show a card for each source on this Mac, two per row, in the order Safari, Arc, Dia, Chrome, Clair, each with the app's icon, its name and a radio button. The first card SHALL be selected. Clicking a card SHALL select it. Its buttons SHALL be Cancel and Continue (`dialogs`, stepped dialogs).

#### Scenario: All present
- **WHEN** Arc, Dia and Chrome are installed and have data on this Mac, and the user opens the dialog
- **THEN** it shows Safari and Arc in the first row, Dia and Chrome in the second and Clair in the third, with Safari selected

#### Scenario: Continue
- **WHEN** the user selects Arc and presses Return
- **THEN** the dialog shows Arc's second step

### Requirement: Which sources show
Arc, Dia and Chrome SHALL show only while their app is installed, even if an uninstalled one left its data on this Mac. Then Arc SHALL show while its sidebar data is on this Mac, Dia while its profiles are, and Chrome while its user data folder is, whether or not the app is running. Chrome's presence SHALL be found without reading anything inside its folder, which macOS protects ("Access to protected data"). Safari and Clair SHALL always show. A source with nothing Clair can read SHALL NOT show.

#### Scenario: Arc never used
- **WHEN** Arc is installed but has never been opened, and Dia and Chrome aren't on this Mac
- **THEN** the first step shows Safari and Clair alone

#### Scenario: Browser uninstalled
- **WHEN** Chrome's user data folder is still on this Mac but Chrome isn't installed
- **THEN** the first step shows no Chrome card

#### Scenario: Source running
- **WHEN** Arc is running
- **THEN** Arc's card still shows, and its second step asks to quit Arc ("Quitting the source browser")

### Requirement: Access to protected data
For a source whose data macOS protects from other apps, Chrome, Continue on the first step SHALL open a macOS open panel on the source's user data folder, with the button "Allow Access", before anything in that folder is read. Allowing SHALL go on to the source's second step; cancelling SHALL leave the first step showing, with the source selected. Clair's Info.plist SHALL describe why it reads other apps' data (`NSAppDataUsageDescription`).

#### Scenario: Allowing access
- **WHEN** the user selects Chrome, presses Continue and clicks Allow Access in the panel
- **THEN** Chrome's second step shows its profiles

#### Scenario: Cancelling
- **WHEN** the user cancels the panel
- **THEN** the first step shows, with Chrome selected, and Clair has read nothing in Chrome's folder

#### Scenario: The panel's message
- **WHEN** the panel opens for Chrome
- **THEN** it shows Chrome's user data folder and says "Select “Allow Access” to let Clair access your Google Chrome data."

### Requirement: Choosing profiles
The second step SHALL be titled "Import from <browser>", with the message "Select the profiles you want to import.". Its left column SHALL list what the source brings, each with an icon, with no counts, or options but Clair's Settings. Its right column SHALL list the source's profiles, by their names in the source, each with a checkbox, all ticked, except Arc's own `__ARC_SYSTEM_PROFILE`. Once the step lists profiles, its default button SHALL be disabled while none is ticked.

#### Scenario: Before Safari's file
- **WHEN** Safari's second step shows before a file is chosen
- **THEN** its "Choose File…" button is enabled

#### Scenario: Safari's list
- **WHEN** the user has chosen Safari's export file
- **THEN** the step lists Bookmarks and History only, and the profile "Safari", ticked

#### Scenario: Chrome's list
- **WHEN** the user picks Chrome, allows access and continues
- **THEN** the step lists Pinned Tabs, Today Tabs, Bookmarks, History and Extensions, and each Chrome profile, ticked

#### Scenario: Dia profiles sharing data
- **WHEN** Dia's "Profile 2" and "Profile 3" share one data folder
- **THEN** one profile reads "Profile 2, Profile 3"

#### Scenario: Arc's own profile
- **WHEN** Arc's `Local State` lists "Your Arc", "Work" and `__ARC_SYSTEM_PROFILE`
- **THEN** the step lists "Your Arc" and "Work" only, since Arc keeps `__ARC_SYSTEM_PROFILE` for itself, with no Space

#### Scenario: None ticked
- **WHEN** the user unticks every profile
- **THEN** the default button is disabled

#### Scenario: Back
- **WHEN** the user clicks Back on Arc's second step
- **THEN** the first step shows, with Arc selected

#### Scenario: Arc's list
- **WHEN** the user picks Arc and continues
- **THEN** the step lists Spaces, Favorites, Pinned Tabs, Today Tabs, Bookmarks, History, Extensions and Link Rules

#### Scenario: Dia's list
- **WHEN** the user picks Dia and continues
- **THEN** the step lists Spaces, Favorites, Pinned Tabs, Today Tabs, Bookmarks, History, Extensions and Link Rules

### Requirement: The second step's buttons
The second step's buttons SHALL be Cancel, Back and Continue, or Import when no extensions step follows ("Choosing extensions"), as a stepped dialog's (`dialogs`).

#### Scenario: Extensions to pick
- **WHEN** Arc's ticked profiles have store extensions
- **THEN** the second step's default button reads Continue

### Requirement: Quitting the source browser
While Arc, Dia or Chrome is running, its second step SHALL say "Quit <browser> to import from it." and its default button SHALL read "Quit <browser>" in place of Continue or Import. Clicking it SHALL ask the browser to quit, as its own Quit command would, and once it has quit the button SHALL read Continue or Import as "The second step's buttons" says. If the browser is opened again before Import, the step SHALL ask again.

#### Scenario: Quitting Arc
- **WHEN** Arc is running, its ticked profiles have store extensions, and the user reaches Arc's second step
- **THEN** it says "Quit Arc to import from it." with a "Quit Arc" button, and clicking it quits Arc and turns the button back into Continue

#### Scenario: Quit cancelled
- **WHEN** Arc asks to confirm quitting and the user cancels there
- **THEN** Arc keeps running, and the button still reads "Quit Arc"

#### Scenario: Not running
- **WHEN** Chrome isn't running and the user reaches Chrome's second step
- **THEN** the default button reads Continue, or Import when Chrome's profiles have no store extensions

### Requirement: Where profiles go
Each ticked source profile SHALL import into the Clair profile of the same name (for Dia, the name of its first Dia profile), which the import SHALL create when Clair has none (in onboarding, see `onboarding`), so a repeat import reaches the profile an earlier one created. Safari's export SHALL import into Clair's profile when Clair has only one, and otherwise into the profile named "Safari". A profile the import creates and leaves with no Space SHALL get one Space named after it.

#### Scenario: New profile
- **WHEN** Clair has no profile "Work" and the user imports Arc's "Work"
- **THEN** a profile "Work" is created and holds the imported Spaces

#### Scenario: Profile of the same name
- **WHEN** Clair has a profile "Work" and the user imports Arc's "Work"
- **THEN** no new profile is created, and "Work" receives the import

#### Scenario: Safari with one profile
- **WHEN** Clair has only the profile "Personal" and the user imports Safari's export
- **THEN** "Personal" receives the bookmarks and history

#### Scenario: Safari with several profiles
- **WHEN** Clair has the profiles "Personal" and "Work" and the user imports Safari's export
- **THEN** a profile "Safari" is created, with one Space "Safari", and receives the bookmarks and history

#### Scenario: No Spaces
- **WHEN** a source profile with bookmarks and history but no Spaces is imported into a profile the import creates
- **THEN** the new profile has one Space named after it, and the bookmarks and history

### Requirement: Dia's keychain note
Dia's second step SHALL say, above its columns: "Choose Allow when your Mac asks to let Clair use “Dia Safe Storage” from your keychain." The keychain SHALL be asked only after the user clicks Import.

#### Scenario: Reading Dia's tabs
- **WHEN** the user clicks Import on Dia's last step
- **THEN** macOS asks to let Clair use "Dia Safe Storage", and once allowed, the import runs

#### Scenario: Access denied
- **WHEN** the user denies the keychain request
- **THEN** Dia's bookmarks, history and extensions are still imported, and its link rules aren't

### Requirement: Choosing extensions
When the ticked profiles have Chrome Web Store extensions ("Extensions from an import"), a step titled "Import your extensions" SHALL follow the second step, with the message "Pick the extensions to install. You can add more later from the Chrome Web Store.", listing each such extension once, by name, ticked unless it blocks ads ("Ad blocking extensions"). Only ticked extensions SHALL be installed. Without such extensions, the step SHALL NOT show.

#### Scenario: Ticked by default
- **WHEN** Arc's "Work" has Dark Reader and Bitwarden, and the user reaches the extensions step and clicks Import
- **THEN** both are installed

#### Scenario: Picking an extension
- **WHEN** Arc's "Work" has Dark Reader and Bitwarden, and the user unticks Bitwarden and clicks Import
- **THEN** Dark Reader is installed and Bitwarden isn't

#### Scenario: None ticked
- **WHEN** the user unticks every extension and clicks Import
- **THEN** everything else is imported, and no extension is installed

#### Scenario: Back
- **WHEN** the user unticks an extension, clicks Back on the extensions step, then Continue
- **THEN** Back shows the second step, with the profiles as they were ticked, and Continue shows the extensions step with that extension still unticked

#### Scenario: No store extensions
- **WHEN** the ticked profiles have no store extension
- **THEN** the second step's default button reads Import, and no extensions step shows

### Requirement: The extensions step's buttons
The extensions step's buttons SHALL be Cancel, Back and Import. Import SHALL install a ticked extension in each ticked profile that had it.

#### Scenario: An extension in one profile
- **WHEN** only Arc's "Work" has Dark Reader, "Work" and "Your Arc" are ticked, and the user clicks Import
- **THEN** Dark Reader is installed in Clair's "Work" alone

### Requirement: Ad blocking extensions
The extensions step SHALL show a small warning triangle beside each extension known to block ads, by its Chrome Web Store ID, with the tooltip and VoiceOver label "Clair already blocks ads", and SHALL leave it unticked at first. An ad blocker Clair doesn't know SHALL be listed as any other extension.

#### Scenario: An ad blocker among the extensions
- **WHEN** Arc's "Work" has Dark Reader and uBlock Origin Lite, and the user reaches the extensions step and clicks Import
- **THEN** uBlock Origin Lite showed a triangle and no tick, and only Dark Reader is installed

### Requirement: Asking before an ad blocker comes over
Ticking a marked extension SHALL leave it unticked and show a dialog titled "Clair already blocks ads", with the message "Adding another ad blocker can slow down or break pages.", the default button "Don't Import", and "Import Anyway" at the bottom leading corner. Return and Esc SHALL both choose "Don't Import". Unticking SHALL never ask.

#### Scenario: Don't Import
- **WHEN** the user ticks uBlock Origin Lite and presses Return, or Esc
- **THEN** the extensions step shows with uBlock Origin Lite unticked, and ticking it again shows the dialog again

### Requirement: After the ad blocker question
"Don't Import" SHALL leave the extension unticked, and ticking a marked extension again SHALL show the dialog again. "Import Anyway" SHALL tick the extension and let the user tick any marked extension without the dialog for the rest of that import.

#### Scenario: Import Anyway
- **WHEN** the user ticks uBlock Origin Lite, clicks "Import Anyway", and then ticks AdGuard
- **THEN** both are ticked, and no dialog showed for AdGuard

#### Scenario: A later import
- **WHEN** the user clicked "Import Anyway" in one import, and ticks an ad blocker in another
- **THEN** the dialog shows

#### Scenario: The old browser quits meanwhile
- **WHEN** the dialog shows in the import from the menu and the old browser quits
- **THEN** the dialog stays, and once it's answered the extensions step's button reads Import

### Requirement: Safari's export file
Safari's second step SHALL first say "Open Safari and follow these steps to import your bookmarks and history." and number the steps to export ("Open Safari.", "Choose File › Export Browsing Data to File…", "Click Download and save the file.", "Upload the .zip file to Clair."), above an area reading "Choose .zip file or drag it here", and its default button SHALL read "Choose File…". Once a valid file is chosen, the step SHALL show its columns and Import.

#### Scenario: Dropping the file
- **WHEN** the user drops Safari's export .zip on the area
- **THEN** the step lists Bookmarks and History, the "Safari" profile, and Import

#### Scenario: Wrong file
- **WHEN** the user chooses a file that isn't a Safari export
- **THEN** the area says the file isn't a Safari export, and the step still asks for one

#### Scenario: Partial export
- **WHEN** the user exported only bookmarks from Safari
- **THEN** the step accepts the file, and the import brings the bookmarks

#### Scenario: Choosing the file
- **WHEN** the user clicks the area or Choose File…
- **THEN** a file panel opens for the .zip or the folder it unpacks to

### Requirement: Importing and its summary
Import SHALL show the import's progress in the dialog, with no buttons, until everything is done, extension installs included, and then a summary titled "Import Complete" with a count of each item imported and of what was already in Clair, with one Done button that Return and Esc choose. Beneath the counts it SHALL list what failed ("What failed to come over").

#### Scenario: Summary
- **WHEN** an import from Arc finishes
- **THEN** the dialog shows how many Spaces, favorites, pinned tabs, Today tabs, bookmarks, history entries, extensions and link rules came over

#### Scenario: Unreadable data
- **WHEN** a source's sidebar data can't be read, for example after the source changed its format
- **THEN** everything else is imported, and the summary lists "Spaces and tabs" as failed

#### Scenario: Unreadable link rules
- **WHEN** a source's link rules can't be read
- **THEN** everything else is imported, and the summary shows a dash for link rules

### Requirement: What failed to come over
Under "Couldn't be imported", the summary SHALL list, once each, what failed: an extension by its name, a page Clair can't open by its address, a kind of item that couldn't be read or written with its profile ("History from “Work”"), and a profile that failed whole ("Everything from “Work”"). Without a failure, it SHALL show no list. A long list SHALL scroll. "Import Failed" SHALL show no list.

#### Scenario: An extension the store no longer has
- **WHEN** an import brings Dark Reader and an extension the Chrome Web Store no longer has, "Old Tool"
- **THEN** the summary counts 1 extension and lists "Old Tool" under "Couldn't be imported"

#### Scenario: One profile's history
- **WHEN** the history of "Work" can't be read and that of "Personal" comes over
- **THEN** the summary counts the history entries of "Personal" and lists "History from “Work”"

#### Scenario: Nothing failed
- **WHEN** everything comes over
- **THEN** the summary shows no "Couldn't be imported"

### Requirement: A dash for a kind that failed whole
When something of a kind of item failed, and nothing of that kind came over or was already in Clair, the summary SHALL show a dash in place of its count, as "– History".

#### Scenario: No history
- **WHEN** an import's history can't be read, and it has no other
- **THEN** the summary shows "– History" in the history's place, and not "0 history entries"

#### Scenario: A source without any
- **WHEN** a source has no bookmarks
- **THEN** the summary shows "0 bookmarks"

### Requirement: What isn't a failure
The summary SHALL NOT list what no import brings: extensions from outside the Chrome Web Store, themes, apps, and sidebar items Clair has no place for, such as Arc's Easels. An extension the destination already has SHALL NOT be listed either.

#### Scenario: An unpacked extension
- **WHEN** a source profile has an extension loaded unpacked
- **THEN** the summary doesn't mention it

### Requirement: Counting extensions
The summary SHALL count each extension once, however many Clair profiles it was installed in, as the extensions step lists it once.

#### Scenario: An extension in several profiles
- **WHEN** Arc's "Work" and "Home" both have uBlock Origin Lite, "Home" also has Dark Reader, and both extensions are ticked
- **THEN** uBlock Origin Lite is installed in both Clair profiles, and the summary counts 2 extensions

### Requirement: A failed import
When nothing came over because the import, or each of its profiles, couldn't run, the summary SHALL be titled "Import Failed" and say "Clair couldn't import your data from <browser>. Try again." in place of the counts, with the same Done button.

#### Scenario: Failed import
- **WHEN** the import can't run, for example because Safari's export was deleted after it was chosen
- **THEN** the dialog shows "Import Failed" and "Clair couldn't import your data from Safari. Try again.", with Done

### Requirement: Spaces from an import
Each Space of an Arc or Dia profile SHALL come over as a Space of the Clair profile it imports into ("Where profiles go"), after the existing Spaces, with its name and, from Arc, its emoji icon. Each of Dia's "profiles" SHALL be a Space, and each Chrome profile SHALL be one Space named after it. A Space whose name matches one in that Clair profile SHALL merge into it. Colours and themes SHALL NOT come over.

#### Scenario: Arc Spaces
- **WHEN** Arc's "Your Arc" has the Spaces "Space 1" and "Space 2" with 😀, and Clair has a profile "Your Arc" with the Space "Home"
- **THEN** "Your Arc" gains "Space 1" and "Space 2" with 😀, after "Home"

#### Scenario: Dia profiles sharing data
- **WHEN** Dia's "Profile 2" and "Profile 3" share one data folder, and Clair has no profile "Profile 2"
- **THEN** one new profile, "Profile 2", holds two Spaces, "Profile 2" and "Profile 3"

#### Scenario: Same name
- **WHEN** Clair's "Your Arc" already has a Space "Space 1" and Arc's "Your Arc" brings a "Space 1"
- **THEN** no second "Space 1" is made, and Arc's pins and tabs join the existing one

### Requirement: Pinned tabs and folders from an import
A Space's pinned tabs, folders and pinned splits SHALL come over at the end of its pinned section, in the source's order, each pinned tab with its pinned URL, title and custom name, and folders closed. Arc's pinned URL SHALL be the URL Arc keeps for the pin. Folders SHALL keep their nesting, up to the 7 deep folders allow (`tab-folders`). A deeper folder, unless it holds only folders, SHALL come over right after the seventh, named with its path from there, such as "G / H".

#### Scenario: Nested folder
- **WHEN** Arc's "Space 1" has the folder "Parent Folder" holding a split and the folder "Child Folder" with "RENAMED TAB"
- **THEN** Clair's "Space 1" shows "Parent Folder" holding the split, then, in it, the folder "Child Folder" holding the pinned tab named "RENAMED TAB"

#### Scenario: Deeper nesting
- **WHEN** Dia's group "A" holds only the group "B", which holds "C" with one tab
- **THEN** Clair shows "A" holding "B", "B" holding "C", and "C" holding the tab

#### Scenario: As deep as the source goes
- **WHEN** Arc's "Space 1" has folders nested seven deep, "A" to "G", each with a tab
- **THEN** Clair's "Space 1" has "A" to "G" nested the same way, each with its tab

#### Scenario: A deeper folder holding only folders
- **WHEN** a source's folder "G", the seventh deep, holds only "H", "H" holds only "I", and "I" holds one tab
- **THEN** "G" comes over, and right after it the folder "G / H / I" holding the tab, without a folder "G / H"

#### Scenario: Deeper than Clair allows
- **WHEN** a source's folder "G", the seventh deep, holds the folder "H" with one tab
- **THEN** "G" comes over in the sixth folder, and right after it there the folder "G / H" holding the tab

### Requirement: Today tabs from an import
A Space's Today tabs from Arc, Dia or Chrome SHALL come over below the Space's existing Today tabs, in the source's order, without loading their pages until selected. Dia's and Chrome's open tabs of every window SHALL come over, window by window.

#### Scenario: Unloaded
- **WHEN** an import brings 20 Today tabs
- **THEN** they show in the sidebar with their titles, and only a selected one loads its page

### Requirement: Chrome's tabs
Chrome's tabs SHALL come from the session Chrome saved last, in each profile's Space: its pinned tabs, of every window, at the end of the pinned section, each pinned at the URL it shows, and its other tabs as Today tabs. Chrome's split tabs SHALL come over as splits (`browser-import`, "Splits from an import"). Chrome's tab groups SHALL NOT come over as groups: their tabs come over in place.

#### Scenario: Chrome's windows
- **WHEN** Chrome's "Person 1" has a window with the pinned tab Gmail and the tabs A and B, and another window with C, and Clair has no profile "Person 1"
- **THEN** the new profile "Person 1"'s Space "Person 1" has Gmail pinned, and A, B and C as Today tabs, in that order

#### Scenario: A Chrome split
- **WHEN** Chrome's window has the tabs Docs and Mail in a split, Docs taking 60% of the width
- **THEN** Clair's Today tabs hold a split of Docs and Mail, Docs leading at 60%

#### Scenario: A tab group
- **WHEN** Chrome's tabs D and E are in the group "Trip"
- **THEN** D and E come over as Today tabs in their place, with no group

### Requirement: Favorites from an import
Arc's and Dia's favorites SHALL be added after the destination profile's own favorites, in the source's order. Dia's favorites of every Space using a profile SHALL go to that profile's favorites, in Space order. A bookmarks bar, Chrome's or Safari's Favorites, SHALL NOT become favorites: it comes over as bookmarks ("Bookmarks from an import").

#### Scenario: Arc favorites
- **WHEN** Arc's "Your Arc" has the favorites example.com and wiktionary.org, and Clair's "Your Arc" has favorites of its own
- **THEN** Clair's "Your Arc" shows them after its own favorites

#### Scenario: Safari's Favorites bar
- **WHEN** Safari's Favorites hold Apple, then the folder "News"
- **THEN** Clair's favorites don't change, and the Bookmarks menu lists Apple and the "News" folder

### Requirement: Splits from an import
A split of two panes SHALL come over as a Clair split (`split-view`) of the same pages, in pane order and with the source's ratio, as a Today tab, pinned tab or favorite, wherever it was. A split stacked top to bottom SHALL come over side by side. A split of three or more panes SHALL come over as separate tabs, one after another in pane order, in its place.

#### Scenario: Two panes
- **WHEN** Arc's Today section has a split of Hacker News and Engadget at 0.5
- **THEN** Clair's Today tabs hold a split of the same pages, equal width

#### Scenario: Stacked
- **WHEN** Arc has a split of Dog over Cat
- **THEN** Clair shows a split with Dog leading and Cat trailing

#### Scenario: Three panes
- **WHEN** Arc's Today section has a split of Africa, Europe and Asia
- **THEN** Clair's Today tabs hold Africa, Europe and Asia as three tabs, in that order, in the split's place

### Requirement: Bookmarks from an import
A source profile's bookmarks SHALL come over as they are, with no folder added around them, keeping their folders and order: the contents of its bookmarks bar, then its other bookmarks, after what the destination profile's Other Bookmarks already holds, as Clair empties its own Bookmarks Bar (`bookmarks`). None SHALL land in the Bookmarks Bar. Safari's Reading List SHALL NOT come over.

#### Scenario: Arc bookmarks
- **WHEN** Arc's "Work" has "Google" in its bookmarks bar and "Docs" in Other Bookmarks, and Clair has no profile "Work"
- **THEN** the new profile "Work"'s Bookmarks menu lists "Google" then "Docs", and no Bookmarks Bar notice shows

### Requirement: History from an import
A source profile's history SHALL come over into the destination profile's history, with each page's URL, title, visit count and last visit, so History and the command bar's suggestions offer it. Safari's history SHALL come from its export. A page SHALL gain no visit when the destination profile's history already has it visited at the source's last visit or later; otherwise its newer visit SHALL be added to the existing page.

#### Scenario: Importing history again
- **WHEN** the user imports Arc's history twice into the same profile
- **THEN** the second import adds no visit the first added

#### Scenario: A newer visit
- **WHEN** Clair last visited a page a month ago and Arc visited it yesterday
- **THEN** the import adds yesterday's visit to that page in Clair's history

#### Scenario: History after import
- **WHEN** the user imports Arc's history and types part of a page's title in the command bar
- **THEN** the command bar suggests that page from history

### Requirement: Extensions from an import
Each Chrome Web Store extension the user ticked ("Choosing extensions") SHALL be installed from the store in the Clair profile its source profile imports into, without a prompt per extension, keeping whether it was turned on and whether it was pinned. One already installed there SHALL be skipped. One not from the store, a theme or an app SHALL NOT be offered.

#### Scenario: Store extension
- **WHEN** Arc's "Work" has Dark Reader from the store, turned on and pinned, and the user ticks it
- **THEN** Dark Reader installs in Clair's "Work" without asking, turned on and pinned

#### Scenario: Unpacked extension
- **WHEN** a source profile has an extension loaded unpacked
- **THEN** it isn't offered or installed

### Requirement: An extension from a Clair export is the one shown
A Clair export may come from someone else. An extension from one SHALL install only when the Chrome Web Store's extension has the name the extensions step showed. Otherwise it SHALL NOT install, not even for a moment, and SHALL be listed as failed ("What failed to come over").

#### Scenario: Another extension's ID
- **WHEN** a file lists "Dark Reader" with another extension's ID, and the user leaves it ticked and imports
- **THEN** the other extension isn't installed, and the summary lists "Dark Reader" under "Couldn't be imported"

#### Scenario: Two names for one extension
- **WHEN** a file gives one extension's ID the name "Dark Reader" in one profile and its real name in another
- **THEN** the step lists "Dark Reader", and the extension is installed in neither profile

#### Scenario: Renamed since the export
- **WHEN** an extension's maker renamed it after the export
- **THEN** it isn't installed, and the summary lists it by the name in the export

### Requirement: Link rules from an import
An import from Arc or Dia SHALL bring the source's link rules whose Space comes over from a ticked profile ("Spaces from an import"), each opening links in the Clair Space its source Space imported into. They SHALL follow Clair's existing rules, in the source's order, so Clair's own rules keep winning. A rule whose Space belongs to an unticked profile, or whose text Clair wouldn't accept for its match option (`link-rules`), SHALL NOT come over.

#### Scenario: Rules after Clair's own
- **WHEN** Clair has a rule opening URLs containing `meet.google` in Home, and Dia's rules open URLs containing `d1.example` in Profile 1, then domains matching `d3.example` in Work
- **THEN** the Link Rules dialog lists Clair's rule, then the `d1.example` rule opening in Clair's Space "Profile 1", then the `d3.example` rule opening in "Work"

#### Scenario: Unticked profile
- **WHEN** Arc's rule opens URLs containing `example.com` in Space 3 of Arc's profile "Work", and the user imports Arc with "Work" unticked
- **THEN** no rule for `example.com` comes over

#### Scenario: A text Clair doesn't accept
- **WHEN** Arc has a route "URL contains `?utm_source=email`, open in Space 1", which isn't a valid domain or URL
- **THEN** no rule for it comes over, and the rest of the import goes on

#### Scenario: A merged Space
- **WHEN** Clair's profile "Your Arc" already has a Space "Space 1", and Arc's rule opens URLs containing `example.com` in its "Space 1"
- **THEN** the imported rule opens links in Clair's existing "Space 1"

### Requirement: Arc's routes
An Arc route SHALL come over when it opens links in a specific Space and its only condition is that the URL contains a text, as a "URLs containing" rule with that text. A route that opens in the most recent Space or in Little Arc, one with any other condition, and Arc's default destination SHALL NOT come over, since Clair opens a link that matches no rule in the most recent window.

#### Scenario: A route to a Space
- **WHEN** Arc has a route "URL contains `a1.example`, open in Space 1"
- **THEN** Clair has a rule opening URLs containing `a1.example` in Space 1

#### Scenario: Most recent Space and Little Arc
- **WHEN** Arc has the routes "URL contains `meet.google.com`, open in Most Recent Space" and "URL contains `a7.example`, open in Little Arc"
- **THEN** neither comes over

### Requirement: Dia's rules
Each of Dia's rules SHALL come over with its own match option ("URLs containing", "URLs starting with" or "domains matching") and text. A Dia rule opening links in one of the Dia "profiles" that share a data folder SHALL open them in the Space that "profile" became.

#### Scenario: Each option
- **WHEN** Dia's rules open URLs containing `d1.example` in Profile 1, URLs starting with `https://d2.example/start` in Work, and domains matching `d3.example` in Your Chrome
- **THEN** Clair has the same three rules, with the same options and texts, opening in its Spaces "Profile 1", "Work" and "Your Chrome"

#### Scenario: Profiles sharing data
- **WHEN** Dia's "Profile 2" and "Profile 3" share one data folder, and Dia's rules open URLs containing `d4.example` in Profile 2 and `d5.example` in Profile 3
- **THEN** Clair's profile "Profile 2" holds the Spaces "Profile 2" and "Profile 3", and the rules open links in each

### Requirement: Link rules imported again
A link rule whose match option and text Clair already has SHALL be skipped, whichever Space either opens links in, and counted in the summary as already in Clair.

#### Scenario: A rule Clair already has
- **WHEN** Clair has a rule opening URLs containing `example.com` in Personal, and Dia brings one opening URLs containing `example.com` in Work
- **THEN** Clair keeps its own rule, opening in Personal, and the summary counts Dia's as already in Clair

#### Scenario: Second import
- **WHEN** the user imports Dia's rules twice
- **THEN** the second import adds no rule, and its summary counts each as already in Clair

### Requirement: Importing again
Importing from the same source again SHALL NOT duplicate what came over before. A favorite, pinned tab or Today tab whose URL already shows in the same place, the same favorites, Space section or folder, a split when a split there holds both its URLs, and a bookmark whose URL is already in the same folder SHALL be skipped and counted in the summary as already in Clair. A folder or a bookmarks folder whose name matches one in the same place SHALL merge into it.

#### Scenario: Second import
- **WHEN** the user imports Arc's profiles twice, so the second import merges into the profiles the first created
- **THEN** the second import adds nothing that the first brought, and its summary says those items were already in Clair

#### Scenario: Nested folders twice
- **WHEN** Arc's "Space 1" has "Parent" holding "Child" with one tab, and the user imports it twice
- **THEN** Clair's "Space 1" has one "Parent" holding one "Child" with one tab

### Requirement: Import privacy
Before Import, an import SHALL read only what finding sources and listing their profiles and store extensions needs, a chosen export file, and a protected source's folder only once allowed. It SHALL read only from this Mac, never change a source's files or keychain items, and request nothing but Chrome Web Store downloads and the pages a new profile window's selected Today tab or split shows. Its temporary copies SHALL be readable by the user alone and deleted when it ends.

#### Scenario: Before Import
- **WHEN** the user opens the dialog, picks Dia and clicks Back
- **THEN** no keychain request shows, and Clair has read only Dia's profile names and store extensions, not its tabs.db or history

#### Scenario: After the import
- **WHEN** an import from Dia ends
- **THEN** Dia's files and its keychain item are unchanged, and no decrypted copy of its data remains

### Requirement: Chromium's import menu item hidden
The Clair menu SHALL NOT show Chromium's "Import Bookmarks and Settings…", so "Import from Another Browser…" is its only import item.

#### Scenario: Clair menu
- **WHEN** the user opens the Clair menu
- **THEN** it shows "Import from Another Browser…" and not "Import Bookmarks and Settings…"

### Requirement: Today tabs imported with no window open
When an import runs while no browser window is open, as in onboarding (`onboarding`), its Today tabs SHALL be kept, and SHALL be added to their Spaces, as "Today tabs from an import" says, when the first browser window opens. Kept tabs SHALL survive Clair quitting before a window opens, and importing again meanwhile SHALL NOT keep a second copy of one.

#### Scenario: An import in onboarding
- **WHEN** an import in onboarding brings a Space with 20 Today tabs, and the user then clicks Get Started
- **THEN** the first browser window shows them in that Space's Today section, unloaded

#### Scenario: Quitting before a window opens
- **WHEN** an import in onboarding brings 20 Today tabs, the user quits, and on the next launch skips the import and clicks Get Started
- **THEN** the first browser window shows the 20 tabs

#### Scenario: Importing twice before a window opens
- **WHEN** the user imports the same Arc profile in onboarding, quits, imports it again on the next launch and clicks Get Started
- **THEN** each Today tab shows once

### Requirement: Counting Today tabs kept for the first window
A Today tab or split SHALL be kept for the first window only if it passes the checks an import with a window open makes of it. The summary SHALL count each kept one as imported. One that fails a check SHALL NOT be kept or counted, and the summary SHALL list it ("What failed to come over"). When a counted tab shows is for "Kept Today tabs that can't be added yet" to say.

#### Scenario: Kept tabs are counted
- **WHEN** an import in onboarding brings a Space with 20 Today tabs Clair can open, each with its own URL
- **THEN** the summary counts 20 Today tabs

#### Scenario: A tab Clair can't open
- **WHEN** an import in onboarding brings a Today tab whose URL is `javascript:alert(1)` beside 19 others
- **THEN** the summary counts 19 Today tabs and lists the other as failed, and the first browser window shows the 19

### Requirement: Kept Today tabs that can't be added yet
A kept Today tab SHALL stay kept until it is added to its Space or found already showing there, and SHALL NOT be added after that. When the first browser window opens and a profile's kept tabs can't be added, as when the profile fails to load, they SHALL stay kept and SHALL be added the next time a window opens for that profile. A kept tab SHALL be dropped only when its profile or its Space no longer exists.

#### Scenario: A profile that fails to load
- **WHEN** an import in onboarding kept 5 Today tabs for the profile "Work", and "Work" fails to load when the first browser window opens
- **THEN** the 5 tabs stay kept, and show in their Space the next time a window opens for "Work"

#### Scenario: A kept tab the user closes later
- **WHEN** a kept Today tab was added to its Space in the first browser window, and the user closes it and relaunches Clair
- **THEN** the tab doesn't come back

#### Scenario: A profile deleted meanwhile
- **WHEN** kept Today tabs belong to a profile that no longer exists when a browser window opens
- **THEN** those tabs are dropped, and the other profiles' kept tabs are added

### Requirement: Folders from an import before nesting
Folders that an earlier version of Clair imported flat, named with their path, such as "Parent / Child", SHALL stay as they are. Importing the same source again SHALL bring their folders over nested, with their tabs, beside them.

#### Scenario: Importing again after the update
- **WHEN** an earlier version of Clair imported "Child" as the folder "Parent / Child", and the user imports the same Arc data again
- **THEN** "Parent / Child" stays with its tab, and "Parent" now holds "Child" with that tab too

### Requirement: Clair's export file
Clair's second step SHALL first say how to get the file ("The steps for Clair's file") above an area reading "Choose .zip file or drag it here", and its default button SHALL read "Choose File…". The area and the button SHALL open a file panel for the .zip or the folder it unpacks to. Once a valid file is chosen, the step SHALL show its columns, with the profiles the file holds.

#### Scenario: Dropping the file
- **WHEN** the user drops an export holding "Personal" and "Work" on the area
- **THEN** the step lists both profiles, ticked, and what the file brings

#### Scenario: An unpacked export
- **WHEN** the user chooses the folder an export was unpacked to
- **THEN** the step lists its profiles, as for the .zip

#### Scenario: Clair is running
- **WHEN** the user reaches Clair's second step
- **THEN** it doesn't ask to quit Clair

### Requirement: The steps for Clair's file
Until a file is chosen, Clair's second step SHALL say "Follow these steps to bring your data from another Mac, or from a file you saved earlier." and number the steps: "On the Mac with your data, open Clair.", "Choose Clair › Export Clair Data… and save the file." and "Move the .zip file to this Mac and add it below.".

#### Scenario: A new Mac
- **WHEN** a new user chooses Clair in onboarding's import and clicks Continue
- **THEN** the step shows the three numbered steps above the area that takes the file

### Requirement: What a Clair export's step lists
Clair's second step SHALL list only the kinds of item the chosen file holds, in the order Spaces, Favorites, Pinned Tabs, Today Tabs, Bookmarks, History, Extensions, Link Rules, Settings.

#### Scenario: An export without history
- **WHEN** the user chooses an export made with History unticked
- **THEN** the step doesn't list History

### Requirement: A file that isn't a Clair export
When the chosen file isn't a Clair export, or is damaged, the area SHALL say "This file isn't a Clair export. Choose the .zip Clair saved, or the folder it unpacks to.", and the step SHALL still ask for a file.

#### Scenario: Safari's file
- **WHEN** the user chooses a Safari export on Clair's step
- **THEN** the area says the file isn't a Clair export

### Requirement: An export from a newer Clair
When the chosen file has a format newer than this Clair reads, the area SHALL say "A newer version of Clair made this file. Update Clair, then try again.", and nothing of the file SHALL be imported.

#### Scenario: A newer format
- **WHEN** the user chooses an export whose format this Clair doesn't know
- **THEN** the area says to update Clair, and the step still asks for a file

### Requirement: Settings from a Clair export
Clair's second step SHALL show Settings with a checkbox, ticked at first, when the file holds settings. In an import from the menu, it SHALL read "Replaces your current settings" beneath. While it's ticked, the import SHALL give each setting the file holds its value there, at once, with no relaunch. While it's unticked, no setting SHALL change.

#### Scenario: Settings ticked
- **WHEN** the file has the location bar in the sidebar, Clair has it in the toolbar, and the user imports with Settings ticked
- **THEN** every window shows its address in the sidebar, and Settings › General shows Sidebar chosen

#### Scenario: Settings unticked
- **WHEN** the user unticks Settings and imports
- **THEN** the Spaces, tabs and bookmarks come over, and every setting is as it was

#### Scenario: A failed import
- **WHEN** an import with Settings ticked ends with "Import Failed"
- **THEN** every setting is as it was

### Requirement: Sites' own choices from a Clair export
With Settings ticked, the sites the file has a choice for (ad blocking off, developer mode, Suggest Opening in Safari) SHALL be added to the user's. A site only the user has a choice for SHALL keep it, and a site both have one for SHALL take the file's.

#### Scenario: Different sites
- **WHEN** Clair has ad blocking off for a.example, the file has it off for b.example, and the user imports with Settings ticked
- **THEN** ad blocking is off for both

### Requirement: Settings in the summary
The summary of an import that applied settings SHALL list "Settings", with no count, after the other items.

#### Scenario: Summary with settings
- **WHEN** an import from a Clair export with Settings ticked finishes
- **THEN** the summary ends its list of imported items with "Settings"

### Requirement: The sidebar from a Clair export
A Clair export's Spaces, favorites, pinned tabs, folders, splits, Today tabs and link rules SHALL come over as Arc's do ("Spaces from an import", "Favorites from an import", "Today tabs from an import", "Link rules from an import"), each Space with its emoji icon.

#### Scenario: Another Mac
- **WHEN** the user imports into a new Clair an export with the Spaces "Home" and "Work", each with pinned tabs, a folder and Today tabs
- **THEN** both Spaces show the same pinned tabs, folder and Today tabs, the folder closed and the tabs unloaded

#### Scenario: Importing twice
- **WHEN** the user imports the same export twice
- **THEN** the second import adds nothing, and its summary says those items were already in Clair

### Requirement: The order of Spaces from a Clair export
The Spaces a Clair export creates SHALL follow the existing ones in the order they had, whichever profiles they use.

#### Scenario: Profiles that alternate
- **WHEN** the export's Spaces are "Home" using "Personal", "Office" using "Work" and "Travel" using "Personal", in that order, and a new user imports it in onboarding
- **THEN** Clair's Spaces are "Home", "Office" and "Travel", in that order

#### Scenario: Unticked profile
- **WHEN** the user imports that export with "Work" unticked
- **THEN** "Home" is followed by "Travel"

### Requirement: Custom icons and split names from a Clair export
A tab, pinned tab or favorite from a Clair export SHALL have its custom icon (`tab-icons`), and a split its name (`split-view`), as it has its custom name. An item skipped because Clair already has it SHALL keep Clair's own.

#### Scenario: A pinned tab's icon
- **WHEN** the export has the pinned tab "Docs" with the icon 📚, and Clair doesn't have it
- **THEN** the imported pinned tab shows 📚

#### Scenario: A named split
- **WHEN** the export has a pinned split named "Trip"
- **THEN** the imported split is named "Trip"

#### Scenario: Already in Clair
- **WHEN** Clair has the pinned tab "Docs" with the icon 📗 in the same place, and the export has it with 📚
- **THEN** it still shows 📗

### Requirement: Page icons from a Clair export
Pinned tabs, favorites, Today tabs and bookmarks from a Clair export SHALL show their page's icon before the page is loaded, when the exporting Clair had it.

#### Scenario: Offline
- **WHEN** the user imports an export while offline
- **THEN** its pinned tabs show their sites' icons
