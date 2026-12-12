# Proposal

## Why

The browser window is all AppKit since `migrate-window-to-appkit`, but it is AppKit written to reproduce SwiftUI's pixels. Forty-one views set their subviews' frames by hand in `layout()` (about 340 frame assignments, 77 pixel-snapping calls and 153 hand-placed `needsLayout = true`), each states its size with a hand-written function, and nineteen keep themselves up to date through Clair's own `ViewObservation`. Two rules hold that in place: no Auto Layout constraint anywhere in the window (`migrate-window-to-appkit` D5), and never rely on AppKit's own observation tracking (D4). Both were right for a migration whose bar was "the same pixels as `main`". That migration is done, and the rules now cost more than they protect: every new view repeats the frame arithmetic, a longer translation or a different system metric clips instead of reflowing, and the window, the sidebar pane and the page split are hand-built where AppKit has controllers for them.

The owner wants the window to be idiomatic AppKit from here on: AppKit's own window and pane controllers, Auto Layout through containers, system metrics in place of measured coordinates, and views that follow `@Observable` models through AppKit's automatic tracking.

## What Changes

The browser window, its child panels and its popovers are restructured in nine phases, one pull request each, each leaving `main` buildable, runnable and shippable. What the window does stays the same. Where things sit may move by a few points, because AppKit's metrics now decide that.

- **The two rules are lifted and replaced.** Auto Layout is on in the browser window. New window code lays out with `NSStackView` and `NSGridView`, pinned with layout anchors and layout guides, and sizes itself by intrinsic content size. Views read the model in `layout()`, `updateConstraints()`, `updateLayer()` and `draw(_:)`, and view controllers in `viewWillLayout()`, and AppKit runs them again when what they read changes.
- **The window gets AppKit's structure.** `BrowserWindowController` becomes an `NSWindowController` around the engine's window, with a content view controller. The sidebar and the page area are the two items of an `NSSplitViewController`, which owns the sidebar's width, its limits, its collapse and its animation. A split's two panes are a second, nested split view, which owns their ratio and its limits.
- **No `NSToolbar`** (owner's decision). The page toolbar, a split's pane headers and Peek's toolbar stay views inside the cards, since a window has one toolbar and Clair shows up to three headers in a window without a title bar. They are rebuilt on `NSStackView`, which leaves controls out as a header narrows.
- **Controls built for SwiftUI's pixels are replaced with system ones** (owner's decision): labels become `NSTextField` labels, symbols `NSImageView`s, plain icon buttons an `NSButton` subclass. Controls with specified behavior no system control has stay Clair's own and gain intrinsic sizes: the key-cap tooltips, reload and stop, extension buttons, the not-secure mark, the page icon.
- **The sidebar keeps Clair's look** (owner's decision): a plain split item, so the one translucent material, the page card and the sidebar revealed over the page stay.
- **Hiding and showing the sidebar uses AppKit's own animation** in place of Clair's spring. **BREAKING** for the `sidebar` spec's wording only.
- **Coordinates leave the specs.** Requirements that place a control at a measured point (the toolbar's 32 points and its controls' centres, the pane header's close button, the top row's offsets) say instead what is beside what and what stays aligned. Sizes that are behavior stay: the sidebar's 164 to 500 points, a pane's 210, the reveal distances, timings.
- **Layout and observation are checked by machine.** Unit tests fail on an ambiguous or conflicting layout, a packaged run fails when AppKit logs either, and a probe script resizes the window through its states. `tests/probe/compare.sh` stops being a pixel bar and becomes a before-and-after report for review.
- **Pixel parity with the SwiftUI window is no longer a goal**, and neither is matching Arc to the point. Arc stays the reference for proportions, the sidebar's behavior, how controls are grouped and how resizing feels.

**Out of scope:**
- Dialogs, the import flow, Settings and About. They stay SwiftUI, in their own windows.
- The engine. No phase changes `native/ClairHost.h`, the overlay or a patch, so there is no engine build. The engine keeps the window, its delegate and the window controls' placement.
- The menu bar, and Chromium's own windows and bubbles.
- New features, and behavior changes beyond the ones the delta specs list.
- APIs that exist only on macOS 27. The window keeps one code path from macOS 15.6 up.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `browser-window`: the top row's place is stated relative to the window controls, without measured offsets; a new requirement says the window's contents follow its size at every size it can take, and another that the sidebar narrows, down to its minimum, when a small window leaves the page less than its own.
- `page-toolbar`: the toolbar's height and its controls' places are stated as order, grouping and alignment, without measured coordinates; the narrow-window scenarios say when controls are left out by what fits, not by window widths.
- `split-view`: the pane header's controls are stated by order, without measured coordinates; a pane too narrow for its header cuts its host short and hides it, then leaves its buttons out whole, × last, and keeps its ratio.
- `sidebar`: hiding and showing the sidebar is animated by the system, not by a spring; the compact top row shows when the full one no longer fits, not below a measured width.
- `native-layer`: the window's layout is checked by machine for ambiguity and conflicts, and the window follows its model on every supported macOS.

## Impact

- **`native/ClairUI/`:** every file of the browser window, about 28,000 lines across some 85 files. `BrowserRootView.swift` and `WindowLayout.swift` are replaced by view controllers; `PageCardView.swift`, `SidebarViewController.swift` and the 41 files that override `layout()` are rewritten around containers. `ViewObservation.swift`, `TextLabel.swift`, `SymbolView.swift`, `SpringValue.swift` and the pixel-snapping helper go, or shrink to the few uses that have no AppKit equivalent. The SwiftUI files (dialogs, import, Settings, About) are untouched.
- **Tests:** unit tests that pin frames (ten files hold most of them) are rewritten to assert order, alignment, visibility and intrinsic sizes. Runtime tests that read measured offsets (`NativeWindowTests` chiefly) assert relations instead. Every element keeps its identifier, label, value and role.
- **Tooling:** a layout check in `ClairUI` behind an environment variable, a unit-test helper, a failure on AppKit's layout log lines in `tests/runtime/run.sh`, a resize walk in `tests/probe/`, and `compare.sh`'s new role.
- **Engine:** none. `native/ClairHost.h` is unchanged, so the engine key doesn't move.
- **Docs:** `docs/native-window.md` ("AppKit and SwiftUI" and its traps) is rewritten as each phase lands; a new ADR records the reversal of the two rules; `CLAUDE.md` gains the layout and observation rules for new code.
- **Release notes:** a phase adds a Changie fragment when a person can see or feel its difference (spacing, the sidebar's animation).
- **Risk:** macOS 15.6 is the minimum and is never run. AppKit's observation tracking there depends on `NSObservationTrackingEnabled`, which `package.sh` already sets and `verify-app.sh` already checks, but whose effect on macOS 15 nobody here has seen. `design.md` D9 says what guards it.
