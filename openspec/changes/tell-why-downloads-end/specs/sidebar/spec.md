## ADDED Requirements

### Requirement: Downloads that don't finish
A download that ends in any way but by finishing SHALL stay in the downloads list, with its name and, under it, why it ended. Its name SHALL be the one its address gives when it never got a file's. One that failed, was blocked, or was cancelled by anything but the user SHALL say so in a few words, Chromium's own where they fit a row, and "Failed" only when nothing more is known. "Cancelled" alone SHALL mean that the user cancelled it.

#### Scenario: Disk full
- **WHEN** the disk fills up while a file downloads
- **THEN** its row shows the file's name over "Disk full"

#### Scenario: File missing on the website
- **WHEN** the user clicks a link that saves its file as "report.zip", which the website doesn't have
- **THEN** the downloads button is marked, and the list has "report.zip" over "File not available"

#### Scenario: Connection lost
- **WHEN** the Mac goes offline while a file downloads
- **THEN** its row says "No connection", with a button that goes on with the download

#### Scenario: File downloaded onto itself
- **WHEN** the user drags "photos.zip" from the profile's download folder into the window, which would save it over itself
- **THEN** the list has "photos.zip" over "Already downloaded", and the file is untouched

#### Scenario: Cancelled by an extension
- **WHEN** an extension cancels a download that's running
- **THEN** its row says "Cancelled by an extension", and the downloads button is marked

#### Scenario: Cancelled by the user
- **WHEN** the user cancels a download from its row
- **THEN** its row says "Cancelled", and the downloads button isn't marked

### Requirement: Downloads over an insecure connection
A file that comes over plain HTTP, or from a page that did, SHALL download as any other: Clair SHALL NOT warn about it, hold it until the user keeps it, or cancel it. macOS's quarantine mark SHALL be on it as on any other download, so that macOS checks a downloaded app as it's opened.

#### Scenario: App over HTTP
- **WHEN** the user downloads a disk image over plain HTTP
- **THEN** it downloads with no question, and is marked as downloaded from the internet

## MODIFIED Requirements

### Requirement: Downloads indicator
The sidebar SHALL always show a downloads button in its footer. It SHALL mark downloads that finished or failed and that the user hasn't looked at. Resting the pointer on it SHALL show the downloads list. Its tooltip SHALL say what a click does, "Show latest download in Finder", or "Open downloads folder" with no download to show, and SHALL NOT cover the list.

#### Scenario: Pointer on the button
- **WHEN** the pointer rests on the downloads button after a file was downloaded
- **THEN** the list opens above the button and the tooltip, "Show latest download in Finder", shows below the list

### Requirement: When the downloads list opens and closes
The downloads list SHALL open once the pointer has rested on the downloads button for 0.125 seconds, or at once while the button shows progress or marks a download. It SHALL close 0.07 seconds after the pointer leaves the button and the list, or 0.5 seconds while the pointer is in the rest of the footer. With no downloads from this session, or only finished ones whose files are gone, nothing SHALL open. VoiceOver SHALL offer an action on the button that opens and closes the list.

#### Scenario: Pointer rests on the button
- **WHEN** a file was downloaded and the pointer rests on the downloads button
- **THEN** the list shows the file, and the button stops marking unseen downloads

#### Scenario: From the button to the list
- **WHEN** the list is open and the pointer moves from the button up to a row
- **THEN** the list stays open, until the pointer leaves it for the page or the tabs

#### Scenario: No downloads yet
- **WHEN** nothing has been downloaded in this session, in any window, and the pointer rests on the downloads button
- **THEN** no list opens

### Requirement: Menus of unfinished downloads
A running or paused download's row SHALL have a context menu with Show in Finder, once its partial file exists, then Cancel Download. A failed or cancelled one's SHALL offer Remove from List. VoiceOver SHALL offer what each row's menu does as the row's actions, and Retry for a failed download that can go on.

#### Scenario: Running download's menu
- **WHEN** the user right-clicks the row of a running download and chooses Show in Finder
- **THEN** Finder shows the partial file selected, and the download goes on

#### Scenario: Failed download's menu
- **WHEN** a download failed and the user chooses Remove from List in its row's menu
- **THEN** the row leaves the list

### Requirement: Rows of unfinished downloads
A running download's row SHALL show its progress in place of a picture, an empty ring while the size isn't known, and, for a known size, the amount downloaded, the size and the time left; its button SHALL cancel it. A failed one that can go on SHALL have a button that resumes it.

#### Scenario: Running download
- **WHEN** a 24 MB file is downloading with 4.7 MB of it here and 12 seconds left
- **THEN** its row says "4.7/24.0 MB · 12s", and the button at its end cancels it

### Requirement: Unseen downloads of the whole app
The mark for unseen downloads SHALL show in every window when any download in the downloads list finishes or fails, and SHALL NOT show for one the user cancelled. A failed download that goes on SHALL count as unseen when it next ends. Opening the list, or a finished download, in one window SHALL count as seeing it in every window.

#### Scenario: Seen in another window
- **WHEN** a download finishes in one window's profile, every window's downloads button is marked, and the user opens the downloads list in a window of another profile
- **THEN** no window's downloads button is marked
