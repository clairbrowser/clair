# Tasks

## 1. The engine reports a download starting

- [ ] 1.1 Add `downloadDidStart:` to `ClairWindow` in `native/ClairHost.h` (design D2), implement it in `FakeHost` and as an empty method in `BrowserWindowController`, and cover it in `ClairHostObjCxxTests.mm`. Verify that `ClairUI`'s build and unit tests pass in CI.
- [ ] 1.2 In `clair_downloads.mm`, report a download once, when it is first seen with a save path while in progress or complete, among those `IsFromThisSession` lists, and forget it when it's removed (D1). Send it only from the window that holds the item's `WebContents`: a tab's, a split pane's or a Peek's (D2). Verify with the engine build in 1.3.
- [ ] 1.3 Push the branch and build its engine (`gh workflow run engine.yml -f ref=<branch>`). Verify that `engine.yml` passes and `chromium-engine-<key>` is published, and that the PR's engine check passes.
- [ ] 1.4 Check the trigger by hand with `tests/probe/` and a log line in the callback, against the page server's `/download`: saved without asking; asking, then Save with a click, Save with Return, and Cancel; two windows of one profile; a download in a split pane and in a Peek; a `target="_blank"` link to a file, whose tab closes; a download failed halfway and resumed. Verify that each calls `downloadDidStart` exactly as the spec says, in the right window only, and record in `design.md` what the `target="_blank"` case does, with the fallback of "Risks" if it shows nothing.

## 2. The flight

- [ ] 2.1 Add `Metrics.DownloadFlight` (duration 0.8 s, rise 120 pt, sizes 30, 47 and the footer's glyph size, fades 70 ms and 50 ms, squeeze 0.75, turn 25°) and the pure functions of D4 and D5: position, size, opacity, squeeze and turn for a progress from 0 to 1. Verify with `ClairUI` unit tests in CI: the path starts and ends on its points, moves across at a steady speed, tops `rise` above the higher point with the pointer above the button and below it, and the size peaks at the top.
- [ ] 2.2 Add the landing point (D6), pure: from the button's frame, whether it's on screen, the footer's metrics and the window's bounds. Verify with unit tests in CI: the button's centre with the sidebar in place and with it revealed, the leading edge at the button's height with it hidden and in full screen, and the right edge in a right-to-left layout.
- [ ] 2.3 Add `DownloadFlightView` (D3): the glyph drawn once with its shadow, no clicks, not an accessibility element, animated along 2.1's functions, removed when it ends. Verify with unit tests in CI: `hitTest` returns nil, `expectSoundLayout(of:sizes:)` for `WindowOverlaysView` with a flight in it at 500 × 300 and at the largest size, and the view is out of the window once its animation's completion runs.
- [ ] 2.4 Add `DownloadFlightController` and call it from `BrowserWindowController.downloadDidStart(_:)`: the pointer's place in the window, the landing point from the footer, one view per call, and nothing with Reduce Motion or a window that isn't visible (D7). Verify with unit tests in CI with a `FakeHost` window: one call adds one flight, two add two, Reduce Motion adds none, and a pointer outside the window gives a start outside its bounds.
- [ ] 2.5 Tune by hand with `tests/probe/` beside `arc-reference/`, recording at 60 fps, in Light and Dark Mode: the toss's rise and length, the glyph's sizes, glow and coming in, and the landing on the button's glyph. Record over a page playing video for dropped frames. Verify that the flight reads as Arc's toss at about 0.8 s, and write the final numbers into `Metrics.DownloadFlight` and `design.md`.
- [ ] 2.6 Check by hand with `tests/probe/` against `specs/`: each scenario of the three requirements, with the sidebar shown, hidden, and hidden and revealed; a page in full screen; a split; a Peek; the narrowest sidebar and a 500 × 300 window; a click on the page under the glyph. Verify that each matches the spec, and record in `design.md` anything that differs.

## 3. Integration

- [ ] 3.1 Run `tests/probe/resize-walk.sh --states shown,hidden,revealed` and `tests/probe/compare.sh --group footer`. Verify no layout fault and no difference at rest, and put the pixel report in the pull request.
- [ ] 3.2 Update `docs/native-window.md` ("Where things are" for the flight's view and controller, "AppKit and SwiftUI" for its position being an animation's) and the contract's notes if they list the callbacks. Verify that every file and decision they name exists.
- [ ] 3.3 Add a Changie fragment (New): a download glyph flies from the pointer to the downloads button when a download starts. Verify that it's in the PR.
- [ ] 3.4 Run `scripts/check-localization.sh`, `openspec validate --all --strict` and the merge gate, and read the quality checks' run on the branch. Verify that CI passes on the last commit, that the runtime suite logs no layout fault during its download tests, and compare the three groups' durations.

## Workflow follow-up

- After the implementation PR merges, one docs-only PR ticks the tasks its last checks verified, syncs the delta spec and archives the change with its `arc-reference/`.
