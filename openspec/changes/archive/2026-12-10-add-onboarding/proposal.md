# Proposal

## Why

A new Clair user's first sight is an empty browser window. Nothing greets them, nothing offers to bring their Spaces, tabs and bookmarks over from their old browser, and nothing tells them the browser controls can sit in a toolbar or in the sidebar. The import sits in the Clair menu and the layout choice in Settings, where a new user doesn't look first.

The pieces are ready: `add-browser-import` built the import apart from its dialog "so a later onboarding dialog can offer it", `add-page-toolbar` made the "Location bar" picker scalable "so a future first-run screen can reuse it", and `drop-first-run-page` removed ungoogled-chromium's first run page, leaving "a first run experience of Clair's own" for later. This change is that experience.

## What Changes

- **Onboarding shows on a first run**, in a window of its own, before any browser window. It has three screens:
  1. **Welcome.** Clair's icon and the word "Welcome", which cycles through every language Clair ships that translates it, starting with the language Clair runs in. One button: Next.
  2. **Import.** The import dialog's steps, drawn in the onboarding window: choose a browser, tick its profiles and extensions, the progress and the summary. Skip stands where the dialog has Cancel, and the summary's button reads Continue.
  3. **Location bar.** The "Location bar" picker from Settings › General, larger, with one button: Get Started.
- **It only goes forward.** No screen has a button back to an earlier one; the import keeps the Back between its own steps, as in the dialog.
- **Only Get Started finishes it.** The window has no close button. Quitting before Get Started leaves onboarding unfinished, and the next launch shows it again from the welcome screen.
- **Get Started opens the first browser window**, in the layout chosen.
- **No browser window opens while onboarding shows.** Commands that would open one, Settings… and "Import from Another Browser…" are disabled, and clicking the Dock icon brings the onboarding window forward.
- **An import with no window open keeps its Today tabs.** Today tabs are tabs of a window, and today an import with no window open skips them as failed. They are now kept and added to the first window that opens for their profile.
- **People who already use Clair never see it**, and neither do launches with `--no-first-run`, which every test launcher passes.
- **No update relaunches Clair without asking while onboarding shows.**

**Out of scope:** links other apps send while onboarding shows, which get no handling of their own and open nothing; a default browser prompt; choosing a theme or a Space's colour; a menu item that shows onboarding again; onboarding per profile; signing in to anything.

## Capabilities

### New Capabilities

- `onboarding`: when onboarding shows and when it counts as finished, its window, its three screens and their buttons, the cycling welcome, what Clair holds back while it shows, and what Get Started does.

### Modified Capabilities

- `browser-import`: Today tabs imported while no browser window is open are kept for the first window, where they were skipped.
- `localization`: the native interface shows one language, except onboarding's welcome, which shows each shipped language's word in turn.
- `chromium-engine`: Clair's hooks may also hold browser windows back while onboarding is unfinished.

## Impact

- **`ClairUI`:** a new SwiftUI onboarding window and its model; the import's steps described once and drawn by both the import dialog and onboarding (`native/ClairUI/Import/ImportDialog.swift`); menu validation while onboarding shows; the update controller's check before a silent relaunch; new strings in `native/ClairUI/Localizable.xcstrings`.
- **Engine:** new overlay code and one small hook patch. It keeps "onboarding unfinished" in Local State, set on Chromium's first run; holds back the startup window and refuses other browser windows while it's set; keeps an import's Today tabs for the first window. `native/ClairHost.h` gains the call that shows onboarding and the one that finishes it. The engine key changes, so the change needs an engine build.
- **Tests:** unit tests for the onboarding model, the welcome's languages and the shared import steps; a runtime test class that launches with `--force-first-run`; the existing runtime test that launches as a first run now meets onboarding and is updated; `tests/probe/launch-clair.sh` gains a first-run option.
- **Docs:** `docs/native-window.md`, and a Changie fragment.
- **Translations:** the implementer translates "Welcome" and onboarding's other strings into the 12 shipped languages and uploads them to Crowdin, as "Translations made outside Crowdin" in `docs/native-window.md` describes. They reach `main` through the translation pull request, never through a commit of the catalog. Until a language's "Welcome" comes back, the cycle leaves that language out.
