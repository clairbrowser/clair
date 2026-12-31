# Tasks

One pull request, with one engine build. `docs/CONTRIBUTING.md` says how it is rebased, reviewed and queued, and when a task is ticked.

- **D-numbers** are `design.md`'s decisions. An implementation detail there that turns out different is corrected as the work goes; changing what a spec says needs the author's agreement first.
- **"Engine build"** is `gh workflow run engine.yml -f ref=<branch>` passing and publishing `chromium-engine-<key>`.
- **"By hand"** means a test copy from `tests/probe/launch-clair.sh`, under the screen lock.

## 1. The engine

- [ ] 1.1 Add D4's call and the plan's new fields to `native/ClairHost.h`, with comments as the header's other calls have, and the call to `FakeHost`. Verify that `ClairUI` builds and `ImportFlowTests` pass.
- [ ] 1.2 Write `clair_exporter.{h,mm}` for profiles, Today tabs, Spaces, pins, favorites, folders, splits and link rules (D5, 1 and 2), and implement the call in the host. Check in Chromium's source, and note in D5, how to learn that a new member's session restore has finished. Verify with task 1.5's build and 5.1's test.
- [ ] 1.3 Add bookmarks, history, icons and extensions to the exporter (D5, 3 to 6), the last two as files in the folder, mode 0600. Verify as 1.2.
- [ ] 1.4 Extend `clair_importer.mm` (D6): custom icons and split names, in the kept Today tabs too, the order of Spaces, and `ReadIconFiles`. Verify as 1.2, and that importing the Arc, Dia and Chrome fixtures gives what it did (`ImportTests`, locally).
- [ ] 1.5 Push the branch and start the engine build. Verify that it publishes the engine, and measure on it, by hand, an export and an import of a profile with 50,000 history pages: both finish and the window stays responsive. Put the times and the file's size in the pull request.

## 2. The export format

- [ ] 2.1 Add `ClairExport` and its parts in `native/ClairUI/Export/` (D2, D3), with the mapping from the snapshot, the folder names, and the writers of `Bookmarks.html` and `icons.json`. Verify with unit tests: a snapshot with every kind of item gives the expected files; two profiles named "Work" and "work", and one named "a/b", get folders of their own; a bookmark title with `<`, `&` and quotes reads back the same.
- [ ] 2.2 Add `ClairSettingsExport` (D9). Verify with unit tests, on a `UserDefaults` suite of their own and the fake host: each setting reads back as it was; sites are added; an invalid value changes nothing; lists never chosen are set as defaults; and every preference key is exported or named as left out.
- [ ] 2.3 Add the .zip's writing (D10). Verify with unit tests: the file is mode 0600 with no `__MACOSX` entries; a failure leaves an earlier file unchanged and no private folder.
- [ ] 2.4 Write the ADR on the export format: why it's a format of its own, its version rules, and the alternatives of D1 and D2. Add its row to `docs/adrs/README.md`.

## 3. Clair as an import source

- [ ] 3.1 Generalize the file step (D7) with Safari as its only user. Verify that `ImportFlowTests` pass with only names changed, and by hand that Safari's step looks the same.
- [ ] 3.2 Add `ClairExportSource` with its check, its reader and D8's rules, and a version 1 fixture in `native/ClairUITests/Fixtures`. Verify with unit tests: the fixture gives the expected plan; a file that isn't an export, a damaged one and a newer version each give their error; a symbolic link and a folder name with `..` are left out; bookmark folders named "Favorites" and "Reading List" come through; an export written by 2.1 gives a plan equal to its snapshot.
- [ ] 3.3 Add Clair's card, its step's words, its list of only what the file holds, and the Settings checkbox with its note, left out in onboarding. Apply the settings after a successful import, and list them in the summary. Verify with unit tests of the flow for ticked, unticked and failed imports, and that Clair running never shows "Quit Clair".
- [ ] 3.4 Check that settings apply at once: with a window open, import a file that differs in every setting. Verify by hand that the location bar, the Spaces shortcuts, the ad-blocking switches and the open Settings window all follow without a relaunch, and fix the ones that don't.
- [ ] 3.5 Check onboarding by hand with `launch-clair.sh --first-run`: import an export with two profiles and Settings ticked. Verify that only the export's profiles and Spaces exist, in its order, and that the privacy and location bar screens show its choices.

## 4. The export dialog

- [ ] 4.1 Add `ExportFlow` and the dialog (D11): the options, the save panel, the progress, "Export Complete" with "Show in Finder", and "Export Failed". Verify with unit tests: "Export…" is disabled with no profile ticked; cancelling the panel keeps the ticks; a nil snapshot and a failed write both end in "Export Failed"; the proposed name uses the Mac's date, with a fixed clock.
- [ ] 4.2 Add `ExportMenu` after the import's item, with the shared helper, and disable it in `OnboardingMenuGuard`. Verify with unit tests of the item's place and of the guard, and by hand: with no window open, and with the dialog already on another window.
- [ ] 4.3 Sync the string catalog and run `scripts/check-localization.sh`. Verify that it passes, and by hand that VoiceOver reads the dialog's title, checkboxes and note, in Light and Dark Mode.

## 5. The whole way round

- [ ] 5.1 Add one runtime test that exports and imports back, in a class of its own: it imports the version 1 fixture, exports again and compares the two files, which covers both directions in one launch. The fixture has two profiles with alternating Spaces, a nested folder, a named split, a Today tab and a pinned tab with names and icons, a favorite, bookmarks, a history entry, link rules and every setting. Verify that it passes locally with `tests/runtime/run.sh`, under the screen lock, and give what it costs in the pull request.
- [ ] 5.2 Check by hand that `Bookmarks.html` imports into Safari with its folders, and that the file holds no cookie or password: unpack one and search it for a value set as a cookie. Verify both in the pull request.
- [ ] 5.3 Update the docs: "Exporting and importing Clair's data" in `docs/native-window.md` (the two halves, adding a setting or a kind of item, the version rules, what merges), `docs/product.md` (what an export leaves out), and `browser-import`'s Purpose, which says "from another browser on the same Mac". Add a Changie fragment. Verify that the docs name files that exist.
- [ ] 5.4 Sync the delta specs into `openspec/specs/` and delete this change's folder. Verify with `openspec validate --all --strict`.
