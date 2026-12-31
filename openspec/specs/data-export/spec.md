# data-export Specification

## Purpose

Saves a user's Clair, its Spaces, tabs, bookmarks, history, extension list and settings, to a file that Clair's import reads back on this Mac or another.

## Requirements

### Requirement: Export menu item
The Clair menu SHALL offer "Export Clair Data…" directly after "Import from Another Browser…". Choosing it SHALL open the export dialog (`dialogs`) on the frontmost browser window, or on a new window when none is open. While the dialog shows on one window, choosing the item again SHALL bring that window forward rather than open a second dialog.

#### Scenario: Opening the dialog
- **WHEN** the user chooses Clair › Export Clair Data…
- **THEN** the frontmost window dims and shows the export dialog

#### Scenario: No window open
- **WHEN** no browser window is open and the user chooses the item
- **THEN** a window opens and shows the export dialog

#### Scenario: Already showing
- **WHEN** the dialog shows on one window, another window is frontmost, and the user chooses the item
- **THEN** the window with the dialog comes forward, and no second dialog opens

### Requirement: The export dialog
The dialog SHALL be titled "Export your Clair data", with the message "Save your Spaces, tabs, bookmarks and settings to a file you can import into Clair on any Mac.". It SHALL list Clair's profiles, each with a checkbox, and a "History" checkbox, all ticked. Its buttons SHALL be Cancel and "Export…", which SHALL be disabled while no profile is ticked.

#### Scenario: Two profiles
- **WHEN** Clair has the profiles "Personal" and "Work" and the user opens the dialog
- **THEN** it lists both, ticked, and History, ticked

#### Scenario: None ticked
- **WHEN** the user unticks every profile
- **THEN** "Export…" is disabled

### Requirement: The export's privacy note
The export dialog SHALL say "The file isn't encrypted, so keep it somewhere safe. Passwords and sign-ins aren't included.".

#### Scenario: Before exporting
- **WHEN** the export dialog opens
- **THEN** the note shows before the user can choose where to save the file

### Requirement: Saving the file
"Export…" SHALL open a save panel that proposes the name "Clair Export <year>-<month>-<day>.zip", with the Mac's date. Saving SHALL start the export. Cancelling the panel SHALL return to the dialog with its checkboxes as they were.

#### Scenario: The name
- **WHEN** the user clicks "Export…" on 31 December 2026
- **THEN** the panel proposes "Clair Export 2026-12-31.zip"

#### Scenario: Cancelling the panel
- **WHEN** the user unticks "Work", clicks "Export…" and cancels the panel
- **THEN** the dialog shows, "Work" is still unticked, and no file was written

### Requirement: Progress and the end of an export
The dialog SHALL show the export's progress, with no buttons, and then "Export Complete" with the file's name, a Done button that Return and Esc choose, and "Show in Finder" at the bottom leading corner, which SHALL select the file in the Finder and close the dialog.

#### Scenario: Show in Finder
- **WHEN** an export finishes and the user clicks "Show in Finder"
- **THEN** the Finder shows the file selected, and the dialog closes

### Requirement: A failed export
When an export can't be completed, the dialog SHALL be titled "Export Failed" and say why ("What a failed export says"), with Done. A profile whose data can't be read SHALL fail the export, so that no file looks complete when it isn't. A failed export SHALL leave no partial file, and SHALL leave a file it was to replace as it was.

#### Scenario: No space left
- **WHEN** the disk fills up while the file is written over an earlier export
- **THEN** the dialog shows "Export Failed", and the earlier export is unchanged

#### Scenario: A profile that can't be read
- **WHEN** "Work" is ticked and can't be loaded
- **THEN** the dialog shows "Export Failed", and no file is written

### Requirement: What a failed export says
"Export Failed" SHALL name the profile and what couldn't be read of it, the profile itself, its bookmarks or its history, and say to export again with it unticked, or for history with it or History unticked. When the file couldn't be written, it SHALL say "Clair couldn't save the file. Make sure there's enough space, or choose another place.", and otherwise "Clair couldn't export your data. Try again.".

#### Scenario: A damaged history
- **WHEN** the history of "Work" can't be read and the user exports with History ticked
- **THEN** the dialog says "Clair couldn't read the history of “Work”. Export again with it or History unticked."

#### Scenario: A place that can't be written to
- **WHEN** the disk the user chose is full
- **THEN** the dialog says that Clair couldn't save the file

### Requirement: An export that gets stuck
An export that gets no further for a minute while Clair reads its data SHALL fail, naming the profile it was reading.

#### Scenario: Tabs that never come back
- **WHEN** "Work" is ticked and its tabs don't come back after a relaunch
- **THEN** within about a minute the dialog shows "Export Failed" and names "Work"

### Requirement: The sidebar in an export
An export SHALL hold each ticked profile's Spaces with their names, icons and order, its favorites, and each Space's pinned tabs, folders, splits and Today tabs in the sidebar's order. A tab SHALL have its URL, title, custom name and custom icon, a pinned tab or favorite its pinned URL, and a split its panes, ratio and name.

#### Scenario: A nested folder
- **WHEN** "Home" has the folder "Trip" holding the folder "Flights" with one pinned tab, and the user exports
- **THEN** the export holds "Trip", "Flights" in it, and the tab in "Flights"

#### Scenario: A renamed tab with an icon
- **WHEN** a Today tab is named "Plan" and has the icon 🍎, and the user exports
- **THEN** the export holds the tab's URL with the name "Plan" and the icon 🍎

### Requirement: Today tabs that aren't open yet
An export SHALL hold the Today tabs of a ticked profile whether or not the profile's Spaces were shown since Clair opened, and Today tabs an import kept for a window that hasn't opened (`browser-import`, "Today tabs imported with no window open").

#### Scenario: A Space not shown since the launch
- **WHEN** the user relaunches Clair, stays in "Home", and exports "Work", whose Spaces weren't shown
- **THEN** the export holds the Today tabs of the Spaces using "Work"

### Requirement: Windows outside the export
An export SHALL NOT hold tabs of incognito, guest or blank windows, or Peeks.

#### Scenario: An incognito window
- **WHEN** an incognito window shows example.com and the user exports every profile
- **THEN** the file doesn't mention example.com

### Requirement: Bookmarks in an export
An export SHALL hold each ticked profile's bookmarks, with their folders and order, in the HTML format browsers import bookmarks from.

#### Scenario: Another browser
- **WHEN** the user unpacks an export and imports a profile's bookmarks file into Safari or Chrome
- **THEN** that browser has the profile's bookmarks in their folders

### Requirement: History in an export
While History is ticked, an export SHALL hold each ticked profile's history: each page's URL, title, visit count and last visit. While it's unticked, the export SHALL hold no history.

#### Scenario: History unticked
- **WHEN** the user unticks History and exports
- **THEN** the file holds the sidebar, bookmarks, extensions and settings, and no history

### Requirement: Extensions in an export
An export SHALL list each ticked profile's Chrome Web Store extensions, with whether each is turned on and whether it's pinned. It SHALL NOT hold an extension's files or its data, nor list an extension from elsewhere, a theme or an app.

#### Scenario: A store extension
- **WHEN** "Work" has Dark Reader from the store, turned on and pinned, and an unpacked extension, and the user exports
- **THEN** the export lists Dark Reader, turned on and pinned, and not the other

### Requirement: Link rules in an export
An export SHALL hold the link rules that open links in a ticked profile's Spaces, in Clair's order.

#### Scenario: A rule for an unticked profile
- **WHEN** one rule opens links in a Space of "Personal" and one in a Space of "Work", and the user unticks "Work" and exports
- **THEN** the export holds the first rule only

### Requirement: Settings in an export
An export SHALL hold the choices of the Settings window's General, Privacy, Links and Advanced pages, link rules aside ("Link rules in an export"), and the sites with a choice of their own: ad blocking off, developer mode, and Suggest Opening in Safari. It SHALL NOT hold whether Clair is the default browser, a profile's settings, or Chromium's own settings.

#### Scenario: The location bar
- **WHEN** the user chose Sidebar for the location bar and exports
- **THEN** the export says so

#### Scenario: The download folder
- **WHEN** "Work" saves its downloads to "Documents" and the user exports
- **THEN** the export doesn't say so

### Requirement: What an export never holds
An export SHALL NOT hold passwords, cookies, sign-ins, autofill data or payment methods, even those an earlier version of Clair saved.

#### Scenario: A signed-in site
- **WHEN** the user is signed in to a site in "Personal" and exports it
- **THEN** nothing in the file lets another browser use that sign-in

### Requirement: The file's privacy
An export SHALL read and write only on this Mac and send nothing. It SHALL request nothing but the page of a profile's selected tab, when the export brings back that profile's tabs. The file SHALL be readable by the user alone when it's written, and the export's temporary files SHALL be readable by the user alone and deleted when it ends, or at the next launch after a crash.

#### Scenario: After an export
- **WHEN** an export ends, or fails
- **THEN** no temporary copy of its data remains

### Requirement: Exporting changes nothing
An export SHALL NOT change Clair's data, the Space or tab each window shows, or load the page of a tab that is already listed.

#### Scenario: Unloaded tabs
- **WHEN** "Work" lists 20 unloaded Today tabs and the user exports
- **THEN** the 20 tabs are still unloaded, and each window shows the Space and tab it showed

### Requirement: Exports from an earlier version
Clair SHALL import an export that any earlier version of Clair wrote. What an earlier version didn't export SHALL be left as it is.

#### Scenario: An older file
- **WHEN** a later version of Clair gains a setting, and the user imports an export written before it
- **THEN** the import goes on, and the new setting keeps its value
