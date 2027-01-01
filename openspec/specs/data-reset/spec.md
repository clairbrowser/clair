# data-reset Specification

## Purpose

Lets the user delete everything Clair keeps for them and start over: the confirmation, the quit, what is deleted and what stays, and the first run that follows.

## Requirements

### Requirement: The reset asks first
"Delete All Data & Reset…" SHALL show a dialog on the Settings window, titled "Delete all data and reset Clair?", before anything is deleted. Its message SHALL say that every profile, with its Spaces, tabs, bookmarks, history, logins and extensions, and Clair's settings are permanently deleted, and that this can't be undone. Its buttons SHALL be Cancel and "Delete and Quit", which only a click chooses (`dialogs`).

#### Scenario: Cancel
- **WHEN** the dialog shows and the user clicks Cancel or presses Esc
- **THEN** the dialog closes, nothing is deleted and Clair keeps running

#### Scenario: Return
- **WHEN** the dialog has just opened and the user presses Return
- **THEN** nothing is deleted and Clair keeps running

#### Scenario: Closing Clair another way
- **WHEN** the dialog shows and the user quits Clair from the Dock without answering it
- **THEN** Clair quits as usual and nothing is deleted

### Requirement: The reset quits without asking again
"Delete and Quit" SHALL close the Settings window and quit Clair at once, cancelling downloads in progress. No quit dialog, download warning or page's "Leave site?" prompt SHALL show. Clair SHALL NOT reopen by itself.

#### Scenario: Warn before quitting
- **WHEN** "Warn before quitting" is on and the user clicks "Delete and Quit"
- **THEN** Clair quits with no further dialog

#### Scenario: A download in progress
- **WHEN** a download is in progress and the user clicks "Delete and Quit"
- **THEN** the download is cancelled and Clair quits with no warning about it

#### Scenario: A download in an incognito window
- **WHEN** a download is in progress in an incognito window and the user clicks "Delete and Quit"
- **THEN** Clair quits with no warning about it

#### Scenario: A page with unsaved changes
- **WHEN** a tab's page asks before it's left and the user clicks "Delete and Quit"
- **THEN** Clair quits without showing the page's prompt

#### Scenario: No browser window open
- **WHEN** only the Settings window is open and the user clicks "Delete and Quit"
- **THEN** Clair quits and the reset goes ahead

### Requirement: What the reset deletes
The reset SHALL delete Clair's data folder with every profile in it, its caches, its settings, its "Clair Safe Storage" keychain item, and the web apps installed from it in `~/Applications/Clair Apps.localized`. The data folder goes whole, including what other apps put there, such as native messaging hosts. An empty data folder MAY be left in its place.

#### Scenario: Two profiles
- **WHEN** Clair has two profiles with history, pinned tabs and extensions, and the user resets it
- **THEN** neither profile's folder is left in `~/Library/Application Support` or `~/Library/Caches`

#### Scenario: Settings
- **WHEN** the user moved the location bar to the sidebar and resets Clair
- **THEN** after the next launch, every setting in the Settings window has its default value

#### Scenario: The keychain item
- **WHEN** the user resets Clair
- **THEN** the login keychain has no "Clair Safe Storage" item until Clair next needs one, and macOS doesn't ask for a password to delete it

#### Scenario: An installed web app
- **WHEN** the user installed a web app and resets Clair
- **THEN** its shortcut is gone from `~/Applications/Clair Apps.localized`, whichever profiles used it, and it no longer opens at login

#### Scenario: A native messaging host
- **WHEN** another app registered a native messaging host in `~/Library/Application Support/Clair/NativeMessagingHosts` and the user resets Clair
- **THEN** that registration is deleted with the folder

### Requirement: What the reset keeps
The reset SHALL NOT delete the files the user downloaded, wherever they are outside Clair's own folders, other browsers' data, files in `/Library/Application Support/Clair`, or a downloaded update and the updater's own cache and network storage. It SHALL NOT change the default browser or the permissions macOS gave Clair.

#### Scenario: Downloaded files
- **WHEN** the user downloaded a file to their Downloads folder and resets Clair
- **THEN** the file is still there

#### Scenario: An update waiting
- **WHEN** a downloaded update is waiting and the user resets Clair
- **THEN** the update installs as Clair quits, and the next launch runs the new version and shows onboarding

### Requirement: The launch after a reset
The first launch after a reset SHALL be a first run: onboarding SHALL show from its welcome screen (`onboarding`), and none of the deleted data SHALL be in Clair.

#### Scenario: Launching again
- **WHEN** the user resets Clair and opens it again
- **THEN** the onboarding window shows its welcome screen and no browser window opens

#### Scenario: After Get Started
- **WHEN** the user then skips the import and clicks Get Started
- **THEN** a browser window opens with one profile, one Space, and no pinned tabs, favorites or history

#### Scenario: Launching at once
- **WHEN** the reset Clair had several gigabytes of data and the user opens it again as soon as it has quit
- **THEN** onboarding shows, and nothing it or the user then creates is deleted

### Requirement: The deletion completes
Data a reset removes SHALL be deleted from the disk without waiting for another launch. If that is interrupted, as by the Mac shutting down, the next launch SHALL delete what's left.

#### Scenario: Never opened again
- **WHEN** the user resets Clair and doesn't open it again
- **THEN** the deleted data is gone from the disk shortly after Clair quits

#### Scenario: Interrupted
- **WHEN** the Mac loses power while the data is being deleted, and the user later opens Clair
- **THEN** onboarding shows, and Clair deletes the rest in the background

### Requirement: A reset that can't go ahead
When Clair doesn't quit for a reset, the reset SHALL be dropped: Clair SHALL keep its data and a later quit SHALL delete nothing. When Clair is killed or crashes before it has quit, its data SHALL stay.

#### Scenario: The quit is stopped
- **WHEN** something stops Clair from quitting after "Delete and Quit", and the user later quits with Cmd+Q
- **THEN** the later quit deletes nothing, and the next launch has the user's data

#### Scenario: The quit is stopped later
- **WHEN** Clair has begun to quit for a reset, its quit is called off before it ends, and the user later quits with Cmd+Q
- **THEN** the later quit deletes nothing, and the next launch has the user's data

### Requirement: A reset with another data folder
When Clair runs with a data folder other than its default one, as with `--user-data-dir`, a reset SHALL delete that folder, its caches and the web apps installed from it, and SHALL leave the default data folder, Clair's settings and its keychain item, which the default one uses too.

#### Scenario: A test copy
- **WHEN** a copy of Clair launched with `--user-data-dir` is reset on a Mac whose user also uses Clair
- **THEN** that copy's folder is deleted, and the user's own Clair keeps its profiles, settings and logins

#### Scenario: Web apps of another folder
- **WHEN** the default data folder and another one whose path begins the same way, such as `Clair Test` beside `Clair`, each have an installed web app, and Clair is reset with one of them
- **THEN** only the web app installed from that one is deleted

#### Scenario: The default folder named another way
- **WHEN** Clair runs with `--user-data-dir` set to a path that leads to the default data folder, and is reset
- **THEN** its settings and keychain item are deleted too, as with the default folder

#### Scenario: Leftovers of another reset
- **WHEN** a copy launched with another data folder starts while the default one's caches still have data a reset left to delete
- **THEN** the copy leaves that data alone

### Requirement: A reset leaves iCloud's sidebar
A reset SHALL turn sync off on this Mac (`icloud-sync`) before it deletes anything, and SHALL change nothing in iCloud or on another Mac. While sync is on, the reset's dialog SHALL also say that the sidebar in iCloud and on other Macs stays.

#### Scenario: Another Mac syncs
- **WHEN** sync is on on two Macs and the user resets Clair on one
- **THEN** the other Mac's Spaces, tabs and favorites stay, and so does iCloud's copy

#### Scenario: After the reset
- **WHEN** the user launches Clair after the reset
- **THEN** sync is off, and turning it on asks which sidebar to use

#### Scenario: Sync is off
- **WHEN** sync is off and the user opens the reset's dialog
- **THEN** it says nothing about iCloud
