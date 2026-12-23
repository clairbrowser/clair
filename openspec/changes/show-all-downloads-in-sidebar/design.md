# Design

## Context

See proposal.md, "Why". The code today:

- **`ClairDownloads`** (`window/clair_downloads.{h,mm}`), one per browser window, observes its own profile's download manager. It sends its window a snapshot of the session's downloads, finds a download by its GUID for the row's actions, and holds its own set of seen GUIDs.
- **`ProgressWatcher`**, in the same file, is app-wide. It already observes every loaded profile's download manager, off-the-record ones included, but only to tell every window about the ring's progress.
- **A window the user sees is a group of browsers, one per profile** (`add-profiles` D3), so a window showing "Personal" gets nothing from "Work". A hidden member with no tabs closes (`MaybeCloseEmptyHiddenMember`).
- **Chromium unloads a regular profile** once nothing keeps it alive (`kDestroyProfileOnBrowserClose`, on by default on macOS), and its download manager goes with it. `DownloadStatusUpdater` keeps the profile alive only while a download runs.
- **`ClairUI`** shows whatever `ClairBrowser.downloads` and `downloadsDidChange(_:progress:)` hold: the list, the dot and the ring are all drawn from the model.

## Goals / Non-Goals

**Goals:**
- One source for the list, the dot and the ring.
- A list of downloads and nothing else.
- No new Chromium patch, and no polling.

**Non-Goals:**
- A label or an icon for a row's profile or incognito window.
- `chrome://downloads` across profiles.
- Changing the limit of eight rows, the row's design or the flight animation.
- Keeping an incognito download's row after its session ends.

## Decisions

### D1. One app-wide tracker replaces the per-window one

`ProgressWatcher` grows into the app's one downloads tracker. It keeps its observation of every profile, and takes over the snapshot, the actions and the seen set from the per-window `ClairDownloads`, which goes. Windows register with it to be told of changes. On a change it builds one snapshot per run-loop turn, over every observed manager, sorted by start time, and sends the same array to every window.

The rule for what counts stays `IsFromThisSession`: no transient download, no extension install, and nothing that started before this launch.

- **Alternative: each window observes every profile.** Rejected: every window repeats the same work for each update, and the seen sets still disagree.
- **Alternative: `ClairUI` merges its windows' lists.** Rejected: a window only hears of its own profile, and a profile without a window reaches nobody.

### D2. A GUID is enough to find a download

The actions keep their signatures in `ClairHost.h`. The tracker looks for the GUID in each observed manager. GUIDs are unique across profiles, so no profile ID is added to the contract. A GUID that no manager knows does nothing, as today.

### D3. One seen set

The seen GUIDs move to the tracker, so opening the list in one window clears the dot in all of them. Opening the list still marks only what has finished by then. An incognito download's GUID is dropped with its session.

### D4. A profile with downloads from this session stays loaded

The tracker holds a `ScopedProfileKeepAlive` for each regular profile that has at least one listed download, so that its rows still work after its last window closes. It uses the existing origin `kDownloadInProgress`: keep-alives are counted per origin, so this one and `DownloadStatusUpdater`'s don't interfere, and a new origin would need a patch.

It is released when the profile's last listed download is removed, when the profile is marked for deletion (`OnProfileMarkedForPermanentDeletion`, which also takes its rows off the list at once), and when the profile is destroyed. Off-the-record profiles never get one: closing the last incognito window must end the session.

- **Cost:** such a profile, with its extensions, stays in memory until Clair quits.
- **Alternative: keep a copy of each row and load the profile when it's clicked.** Rejected: every action would become asynchronous, and the copies would need keeping in step with the history database.

### D5. Opening a file that Clair shows

`DownloadItem::OpenDownload()` opens a PDF and the like in a tabbed browser of the download's profile, and creates a browser when it has none. That new browser would be a second window. So when a regular window opens such a download from a regular profile with no browser, the tracker first asks the window's group for a member of that profile (`ClairWindowGroup::EnsureMember`), then opens the download, and the group switches to it. In every other case Chromium's own choice stands, incognito and guest included.

### D6. The start of a download is still one window's

`downloadDidStart(_:)` still goes only to the window whose page started the download, and before the snapshot that lists it (`add-download-animation` D1, D2). The tracker now makes that decision once, instead of each window making it for itself.

### D7. The contract loses a callback

With the snapshot and the progress sent together to every window, `downloadProgressDidChange(_:)` has no use, and is removed from `ClairHost.h`, `BrowserWindowController` and `FakeBrowser`. The comments on `ClairDownload`, `downloads` and `downloadsDidChange(_:progress:)` say "the app's" instead of "the window's profile's". `ClairBrowser.downloads` stays on the browser, which is where a new window reads its first snapshot.

### D8. The list without its link

"Show All Downloads" and the line above it leave `DownloadsListView`, which then holds its rows, or "No recent downloads". What only they used goes too: `LinkButtonView`, `WindowActions.openDownloadsPage()` and the string in the catalog. Window › Downloads (⇧⌘J) and ⌥⌘L are Chromium's own command and stay.

- **Width.** The list stays 240 pt wide. Its width constraints stay as they are: they also let the list grow for a longer translation of "Keep" and "Delete".
- **Keyboard.** With Full Keyboard Access, the popover gives the keyboard to its first control, and fell back to the link when no row had one. Now nothing takes it in that case, as with an empty list, and Esc must still close the popover.

## Risks / Trade-offs

- **Incognito file names in regular windows.** → Asked for. The snapshot is in memory only, and the rows go with the session. The runtime test checks that they go.
- **Eight rows now cover the whole app,** so a long download can be pushed off the list by eight newer ones from elsewhere, and can then be cancelled only from its own profile's `chrome://downloads`, which the list no longer links to. → Kept as it is, since the same can happen within one profile today. If it matters, running downloads could be listed first.
- **More updates per window:** every window now gets a snapshot when any download changes. → One snapshot is built per run-loop turn and shared, and Chromium already limits how often a running download reports.
- **A keep-alive that outlives its profile** would trip a check in Chromium. → It is released as the profile's download manager goes down at the latest, which is when `DownloadStatusUpdater` releases its own.
