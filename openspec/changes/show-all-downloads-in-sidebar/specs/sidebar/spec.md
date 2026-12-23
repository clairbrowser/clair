# Spec Delta

## MODIFIED Requirements

### Requirement: Downloads indicator
The sidebar SHALL always show a downloads button in its footer, where Arc has its library button. It SHALL mark finished downloads the user hasn't looked at. Clicking it SHALL open, above the button, a list of recent downloads that can open, reveal in Finder, cancel or retry each one; with no downloads from this session, the list SHALL say so. The list SHALL hold nothing else: no link to `chrome://downloads`.

#### Scenario: Opening a finished download
- **WHEN** the user opens the downloads list and clicks a finished download
- **THEN** the file opens in its default app, and the button stops marking unseen downloads

#### Scenario: No downloads yet
- **WHEN** the user opens the downloads list before downloading anything in this session, in any window
- **THEN** the list says there are no recent downloads, and shows nothing below that

## ADDED Requirements

### Requirement: Downloads of the whole app
The downloads list SHALL show the same downloads in every window, newest first: this session's downloads of every Space and profile, and of open incognito and guest windows. Each row's actions SHALL work from any window.

#### Scenario: Download in another profile
- **WHEN** the user downloads a file in a Space using "Work", switches to a Space using another profile and opens the downloads list
- **THEN** the list shows that file, and clicking its row opens it

#### Scenario: Download in an incognito window
- **WHEN** a file is downloading in an incognito window and the user opens the downloads list in a regular window
- **THEN** the list shows that download, and its cancel button cancels it

#### Scenario: Regular download seen from an incognito window
- **WHEN** a file was downloaded in a regular window and the user opens the downloads list in an incognito window
- **THEN** the list shows that file

### Requirement: Unseen downloads of the whole app
The mark for unseen downloads SHALL show in every window when any download in the downloads list finishes. Opening the list, or a finished download, in one window SHALL count as seeing it in every window.

#### Scenario: Seen in another window
- **WHEN** a download finishes in one window's profile, every window's downloads button is marked, and the user opens the downloads list in a window of another profile
- **THEN** no window's downloads button is marked

### Requirement: Downloads whose window closed
A profile's finished downloads SHALL stay in the downloads list until Clair quits, whether or not a window of that profile is open. Downloads of an incognito or guest session SHALL leave every window's list, and its mark, when that session ends. A deleted profile's downloads SHALL leave the list.

#### Scenario: The profile's last tab closed
- **WHEN** a file was downloaded in a Space using "Work", its only tab closes and the window shows a Space using another profile
- **THEN** the downloads list still shows the file, and clicking its row opens it

#### Scenario: The incognito session ends
- **WHEN** the downloads list has a finished download from an incognito window and the user closes the last incognito window
- **THEN** no window's downloads list shows it, and no button is marked for it

### Requirement: Where a downloaded file opens
A finished download that Clair itself shows, such as a PDF, SHALL open in a tab of the profile it was downloaded in. From a regular window with no open window of that profile, the same window SHALL switch to a Space of that profile.

#### Scenario: PDF from another profile
- **WHEN** a PDF was downloaded in a Space using "Work", the window shows a Space using another profile, and the user clicks the PDF in the downloads list
- **THEN** the window shows a Space using "Work" with the PDF in a tab, and no second window opens
