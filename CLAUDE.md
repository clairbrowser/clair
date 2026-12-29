# Clair

Clair is a macOS web browser in the style of Arc, built on ungoogled-chromium, for Apple Silicon and macOS 15.6 or later. Its interface is native: a Swift framework, `ClairUI`, that Chromium loads at start-up, with WebUI only for Chromium's internal pages. `README.md` lists what each folder holds.

## Read before you work

Read the document for an area before changing anything in it. `native/` and `tests/` have a `CLAUDE.md` of their own, which loads when you work there.

| Working on | Read |
|---|---|
| Any change: the worktree, OpenSpec, commits, review, the merge queue | `docs/CONTRIBUTING.md` |
| `ClairUI` | `native/CLAUDE.md`, then `docs/native-window.md` |
| The engine: a patch, the overlay, `ClairHost.h`, an engine build or update | `docs/building.md` |
| Content blocking: the filter lists, adblock-rust, what's blocked or hidden | `docs/content-blocking.md` |
| A test at any layer, or a CI or quality run's results | `docs/testing.md`, `tests/CLAUDE.md` |
| Comparing with Dia, or driving the UI by hand | `tests/probe/README.md` |
| A release, or how Clair updates itself | `docs/releasing.md`, `docs/updates.md` |
| A script | `scripts/README.md`, and "Scripts" in `docs/CONTRIBUTING.md` |
| GitHub settings, Apps, secrets, the runner | `docs/setup.md`, `docs/runner.md` |
| Why something is the way it is | `docs/adrs/` |

## Rules that always hold

- **Worktree and pull request.** Before starting any work, open a new worktree for it (`EnterWorktree`) and work only there. Everything reaches `main` through a pull request: rebase onto `origin/main`, push, get it approved (`ai-review` label, or `@coderabbitai approve`), queue it with `gh pr merge <number> --squash`, and watch it in the background. `docs/CONTRIBUTING.md` has each step.
- **OpenSpec.** New behavior, a breaking change or work across several systems needs an OpenSpec change, proposed, implemented and deleted in one pull request, once its specs are synced. Read its proposal, design and specs before implementing; changing what they specify needs the author's agreement first.
- **Conventional Commits** for commits and pull request titles, and a Changie fragment (`changie new`) for a change users notice.
- **Never fetch or build Chromium by hand.** Only `engine.yml` builds it, on the self-hosted Mac: push the branch, then `gh workflow run engine.yml -f ref=<branch>`. Start a branch's engine build whenever its work needs one, without asking first, except on `engine-update`, which is also never rebased or force-pushed.
- **Patch Chromium whenever a change needs it.** Don't work around Chromium to avoid a patch: no duplicating its logic, contorting `ClairUI` or settling for weaker behavior. Keep each patch small and focused. Patches go in `engine/patches/clair/` (listed in `engine/patches/series`), new source files in `engine/overlay/`.
- **The engine key.** Every file in `engine/` (but `engine/steps/*.test.sh`) and `native/ClairHost.h` is an engine input: changing one, even a comment, needs a new engine before the pull request can merge.
- **AppKit and SwiftUI.** Only the main browser window, with its child panels and popovers, has to be AppKit. Dialogs, Settings, About, onboarding or another window may be SwiftUI.
- **Never start `quality.yml`**, by any means. Only the author does.
- **Tests.** Use the cheapest layer that proves the behavior, and none for a cosmetic change. Run only the local checks that cover the change: a pull request's own run builds nothing on a Mac.
- **Scripts.** `/bin/bash` 3.2 and the BSD userland. Whatever you run that has a loop or several steps goes in a script file, never inline: your shell is zsh.
- **Launch Clair** with `scripts/run-local.sh` or `tests/probe/launch-clair.sh`, never another copy: both use a throwaway profile and the mock keychain.
- **Ask before adding a package** to the development machine.

## Identifiers: never change these

- Bundle ID: `com.clairbrowser.clair`
- Data folder: `~/Library/Application Support/Clair`
- Keychain item: "Clair Safe Storage"
- Sparkle feed: `https://github.com/clairbrowser/clair/raw/main/.sparkle/appcast.xml`
- Version scheme: `0.y.z` until the MVP, which becomes `1.0.0`. The build number is the commit count. The Chromium version stays what websites and extensions see.
