# sidebar-backup Specification

## Purpose

Keeps recent copies of the sidebar on the Mac, so that one lost to a mistake, a fault or another Mac's change can be put back as it was.

## Requirements

### Requirement: A backup each day
On each day that Clair runs, it SHALL back up the sidebar once, unless it's the same as in the latest backup. It SHALL do so by itself, whether or not sync is on, and with nothing shown.

#### Scenario: A day's use
- **WHEN** the user changed the sidebar yesterday and launches Clair today
- **THEN** Clair makes a backup today

#### Scenario: Nothing changed
- **WHEN** the sidebar is the same as in the latest backup
- **THEN** Clair makes no backup that day

#### Scenario: Left running
- **WHEN** Clair runs for three days without quitting, and the sidebar changes on each
- **THEN** there is a backup for each of the three days

#### Scenario: Without sync
- **WHEN** sync has never been on
- **THEN** the daily backups are made all the same

### Requirement: A backup before a replacement
Clair SHALL back up the sidebar just before replacing it whole, for iCloud's (`icloud-sync`) or for a backup the user restores. When it can't, it SHALL NOT replace the sidebar.

#### Scenario: Restoring the wrong one
- **WHEN** the user restores Monday's backup and then the one made before that restore
- **THEN** the sidebar is as it was before the first restore

### Requirement: What a backup holds
A backup SHALL hold every Space, folder, pinned tab, Today tab, split and favorite, with its place, name, icons, title and address, and the names of the profiles they use. It SHALL hold no history, bookmarks, logins, extensions or settings, and nothing of incognito, guest or blank windows.

#### Scenario: A pinned file
- **WHEN** a pinned tab shows a file on the disk, which sync leaves on its Mac
- **THEN** the backup holds it

#### Scenario: Incognito
- **WHEN** an incognito window is open as the backup is made
- **THEN** the backup holds nothing about its tabs

### Requirement: A daily backup doesn't disturb
A daily backup SHALL NOT load a page, load a profile, open a window, or make Clair pause. The Today tabs of a profile whose tabs haven't come back since the launch SHALL be taken from the backup before.

#### Scenario: A Space not shown since the launch
- **WHEN** the user launches Clair, stays in "Home", and the daily backup is made while the tabs of "Work", of another profile, haven't come back
- **THEN** the backup has the Today tabs "Work" had in the backup before, and the profile isn't loaded for it

### Requirement: How many are kept
Clair SHALL keep the seven latest daily backups and the five latest made before a replacement, and SHALL delete older ones.

#### Scenario: The eighth day
- **WHEN** seven daily backups exist and Clair makes another
- **THEN** the oldest daily backup is gone, and those made before a replacement stay

### Requirement: Backups stay on the Mac
Backups SHALL be kept in Clair's data folder, readable only by the user. They SHALL NOT be sent to iCloud by Clair or be part of an export. A reset (`data-reset`) SHALL delete them.

#### Scenario: Two Macs
- **WHEN** two Macs sync and the user opens Restore Sidebar… on one
- **THEN** it lists only the backups made on that Mac

#### Scenario: After a reset
- **WHEN** the user resets Clair
- **THEN** no backup is left

### Requirement: The Restore Sidebar dialog
Help › Troubleshooting › Restore Sidebar… (`help-menu`) SHALL open a dialog on the most recently active browser window, or on a new one when none is open. It SHALL list the backups, newest first, each with its date and time and how many Spaces and tabs it has, and, for one made before a replacement, what it was made before. Its buttons SHALL be Cancel and Restore, which is disabled until a backup is selected.

#### Scenario: The list
- **WHEN** the user opens the dialog after three days of use and one restore
- **THEN** it lists the daily backups and the one from before the restore, which says so

#### Scenario: A damaged backup
- **WHEN** one backup's file can't be read
- **THEN** the dialog leaves it out and lists the others

#### Scenario: No backup yet
- **WHEN** Clair has made no backup
- **THEN** the dialog says so, and Restore is disabled

### Requirement: What restoring does
Restoring SHALL put the sidebar back as it was in the backup: what isn't in the backup SHALL go, with its page, without asking before leaving it, and what has gone since SHALL come back. An open page whose tab is in the backup SHALL stay as it is, and a tab that comes back SHALL load once it's selected. The dialog SHALL say that the current sidebar is replaced and backed up first.

#### Scenario: A deleted Space
- **WHEN** the user deleted "Travel" today, with its folders and tabs, and restores yesterday's backup
- **THEN** "Travel" is back in its place, with the folders, pinned tabs and Today tabs it had yesterday

#### Scenario: A tab opened since
- **WHEN** the user restores yesterday's backup, and a Today tab was opened this morning
- **THEN** that tab is gone, and restoring the backup from before the restore brings it back

#### Scenario: A page that stays
- **WHEN** a pinned tab in the backup has its page open as the user restores
- **THEN** its page stays open, and doesn't reload

#### Scenario: Private windows
- **WHEN** an incognito and a blank window are open as the user restores
- **THEN** both keep their tabs

#### Scenario: Only a part comes back
- **WHEN** some of the backup can't be put back, as when a profile's tabs don't come back in time
- **THEN** the dialog says so and names the backup made just before, and with sync on, nothing changes on another Mac and this one shows iCloud's sidebar again
 profiles' data alone
Restoring SHALL NOT change or bring back a profile's history, logins, bookmarks or extensions. A Space or favorite in the backup whose profile no longer exists SHALL use the profile of the same name, or else a new, empty one with that name.

#### Scenario: A profile removed since
- **WHEN** the backup has a Space using "Client", which the user has removed since, and they restore it
- **THEN** the Space uses a new profile "Client" with no history or logins

#### Scenario: The profile can't be created
- **WHEN** the new profile can't be created
- **THEN** nothing changes, and the dialog says so

### Requirement: Restoring with sync on
While sync is on, restoring SHALL replace iCloud's sidebar and that of every other Mac that syncs, each of which backs up its own first. The dialog SHALL say so before the user restores.

#### Scenario: Two Macs
- **WHEN** sync is on on two Macs and the user restores a backup on one
- **THEN** the other backs up its sidebar, then shows the restored one

#### Scenario: Sync off
- **WHEN** sync is off and the user opens the dialog
- **THEN** it says nothing about iCloud or other Macs

#### Scenario: Offline
- **WHEN** the Mac is offline and the user restores a backup
- **THEN** the sidebar is restored here at once, and the other Macs show it once this one is online
