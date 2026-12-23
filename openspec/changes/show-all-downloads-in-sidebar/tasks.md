# Tasks

## 1. The engine's downloads tracker

- [ ] 1.1 Turn `ProgressWatcher` in `clair_downloads.{h,mm}` into the app's one tracker, with the snapshot over every observed profile, the lookup by GUID, the actions and the one seen set, and have the windows register with it (design D1, D2, D3); verify the overlay compiles in the engine build of 1.5
- [ ] 1.2 Move the start of a download into the tracker, sent once and only to the window that holds its page, before the snapshot (design D6); verify with 3.1, whose downloads fly from one window, and with the probe's `downloads.html` in two windows
- [ ] 1.3 Keep a regular profile with listed downloads loaded, and release it when its last one is removed, when it's marked for deletion and when it's destroyed (design D4); verify with 3.2 and 3.3
- [ ] 1.4 Open a file Clair shows through the window's group when its profile has no browser (design D5); verify with 3.2
- [ ] 1.5 Remove `downloadProgressDidChange(_:)` from `native/ClairHost.h`, `BrowserWindowController` and `FakeBrowser`, and correct the contract's comments (design D7), then push the branch and build its engine with `gh workflow run engine.yml -f ref=<branch>`; verify `ClairUI` builds, `SidebarFooterTests`, `DownloadsListTests`, `SidebarLogicTests` and `ClairHostObjCxxTests` pass, and the run publishes `chromium-engine-<key>` for the branch's key

## 2. The list without its link

- [ ] 2.1 Remove "Show All Downloads", the line above it, `LinkButtonView` and `openDownloadsPage()` (design D8), and update `DownloadsListTests`: the empty list holds only its text, the heights leave out the link and the line, and `itGrowsForALongerShowAll` goes; verify the suite passes with its layout checks
- [ ] 2.2 Sync `Localizable.xcstrings` and run `scripts/check-localization.sh`; verify the check passes and the catalog no longer has "Show All Downloads"
- [ ] 2.3 Look at the list empty, running, done and failed with `tests/probe/compare.sh`, states `downloads-list`, `downloaded-list` and `popover-downloads-…`, and press Esc in an empty list with Full Keyboard Access on; verify that only the link and the line are gone, and that Esc closes the list

## 3. The behavior at runtime

- [ ] 3.1 Extend `DownloadsTests` with an incognito window: its running download is listed in the regular window and can be cancelled there, a regular download is listed in the incognito window, opening the list in one window clears the mark in both, and closing the incognito window removes its row; verify it passes locally against the branch's engine
- [ ] 3.2 Add a test with a "Work" profile: a file downloaded there is listed in the default profile's Space, still is once Work's only tab has closed, and opens; a PDF from Work opens in a Space of Work with one window on screen; verify it passes locally against the branch's engine
- [ ] 3.3 In the same test, delete the "Work" profile and quit; verify its rows are gone from the list, and that Clair quits with no crash report
- [ ] 3.4 Say in `docs/native-window.md`, where it describes the downloads list, that the list, the mark and the ring are the whole app's; verify it reads true against the code

## 4. Checks

- [ ] 4.1 Add the Changie fragment with `changie new` (kind `Changed`) and run `openspec validate --all --strict`; verify `changie` lists the fragment and validation passes

## Workflow follow-up

- Sync the delta specs into `openspec/specs/` and archive the change in the same pull request.
- Before queueing the pull request, check whether `main` changed an engine input since the branch was cut, and build the rebased branch's engine if it did.
