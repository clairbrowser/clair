# Spec Delta

## ADDED Requirements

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

## MODIFIED Requirements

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

### Requirement: Import privacy
Before Import, an import SHALL read only what finding sources and listing their profiles and store extensions needs, a chosen export file, and a protected source's folder only once allowed. It SHALL read only from this Mac, never change a source's files or keychain items, and request nothing but Chrome Web Store downloads and the pages a new profile window's selected Today tab or split shows. Its temporary copies SHALL be readable by the user alone and deleted when it ends.

#### Scenario: Before Import
- **WHEN** the user opens the dialog, picks Dia and clicks Back
- **THEN** no keychain request shows, and Clair has read only Dia's profile names and store extensions, not its tabs.db or history

#### Scenario: After the import
- **WHEN** an import from Dia ends
- **THEN** Dia's files and its keychain item are unchanged, and no decrypted copy of its data remains
