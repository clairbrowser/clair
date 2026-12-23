# Proposal

## Why

The sidebar's downloads button disagrees with itself. Its progress ring counts the downloads of every profile and incognito window, as the Dock does, but its list and its dot for unseen downloads cover only the window's own profile. A download running in a "Work" Space moves the ring in a "Personal" one, whose list then says "No recent downloads", and nothing there tells the user when the file is done.

## What Changes

- **The list** shows this session's downloads from every Space, profile, incognito window and guest window, the same in every window: the newest eight, as today.
- **The dot** marks an unseen finished download from any of them. Opening the list in one window clears the dot in all of them; today each window keeps its own.
- **A row's actions** (open, Show in Finder, Cancel, Retry, Keep, Delete) work from any window. A file Clair itself shows, such as a PDF, opens in the profile that downloaded it.
- **A download leaves the list when Chromium lets go of it:** an incognito or guest one when its session ends, and another profile's finished one possibly once no window of that profile is open. Clair adds nothing to keep it.
- **"Show All Downloads" goes** from the bottom of the list, with the line above it. `chrome://downloads` stays in the menu bar, Window › Downloads (⇧⌘J), and on ⌥⌘L.

This reverses a trade-off recorded in `2026-11-08-show-dock-download-progress`, which kept the list to the window's own profile.

### Worth a look in review

- **Incognito names show in regular windows.** While an incognito session is open, its downloads' file names are in every window's list. This is what was asked for. The list keeps them in memory only, and drops them when the session ends.
- **Rows don't say where a download came from.** No profile name or incognito mark is added.
- **`chrome://downloads` doesn't change.** It still covers the window's own profile only, and nothing in the sidebar leads to it any more.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sidebar`: the downloads list and the unseen mark cover the whole app instead of the window's profile, and the list no longer offers `chrome://downloads`; adds what may happen when a download's window closes, and where a file opens.
- `profiles`: "Profiles separate browsing data" says that the sidebar's downloads list shows every profile's downloads.

## Impact

- **Engine:** `clair_downloads.{h,mm}` and its callers in the overlay's `window/` folder, and `native/ClairHost.h`. The engine key changes, so the branch needs an engine build. No Chromium patch.
- **`ClairUI`:** the downloads list loses its link and the line above it, with the button class, the action and the string only they used. One callback of `ClairWindow` goes.
- **Tests:** a runtime test for a second profile, none for incognito at the author's word, and `DownloadsListTests` for the list without its link.
- **Release notes:** a Changie fragment.
