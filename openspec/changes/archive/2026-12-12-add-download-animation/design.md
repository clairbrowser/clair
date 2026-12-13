# Design

## Context

See `proposal.md` for the motivation, and `arc-reference/README.md` for what Arc does and its measurements.

- **Downloads reach `ClairUI` as snapshots.** `ClairDownloads` (`engine/overlay/chrome/browser/clair/window/clair_downloads.mm`), one per window, observes its profile's `DownloadManager` through an `AllDownloadItemNotifier` and sends `downloadsDidChange:progress:` to its `ClairWindow`, at most once per run-loop turn. Every window of a profile hears every download of that profile.
- **A download exists before its save path does.** Chromium creates the `DownloadItem`, then decides its target, and the save dialog of "ask where to save each file" is part of that decision. Until then `GetTargetFilePath()` is empty; cancelling the dialog cancels the item with the path still empty. Chromium's own download UI waits for the path before it shows a download.
- **The downloads button** is `DownloadsButtonView` in `SidebarFooterView`, which already reports its frame for Chromium's bubbles (`AnchorControl.downloads`). It draws the running downloads' progress on its glyph's ring.
- **What shows over the page and the sidebar** is in `WindowOverlaysView`, pinned to the window's edges, above the sidebar, taking no clicks where no overlay shows.
- **Things that aren't layout** (popovers, focus, animations) run from a `ModelEffect` or a callback, never from a layout pass (ADR 005).

## Goals / Non-Goals

**Goals:**
- The behavior in `specs/`.
- One trigger for both download settings, decided in the engine, where the download's state is.
- A flight that is a pure function of its start, its end and the time, so its path is unit-tested without a window.

**Non-Goals:**
- Arc's exact curve, sizes or timing. Clair copies the toss's shape at about 0.8 s, tuned by hand in task 2.6.
- A general "fly a view from here to there" helper. A second use would be the time to make one.
- Fixing what the downloads list shows while the save dialog is open (see Open Questions).

## Decisions

### D1. A download starts when its save path is first decided

`ClairDownloads` reports a download once: the first time it sees the item in progress, or already complete, with a non-empty `GetTargetFilePath()`, in `OnDownloadCreated` or `OnDownloadUpdated`. The GUIDs already reported are kept once for the whole app, shared by every window's `ClairDownloads`, not per window as `seen_` is, and one is forgotten in `OnDownloadRemoved`. A window adds a GUID only as it sends the callback (D2), so a download is reported at most once, whichever window holds its tab then or later: a tab moved to another window mid-download finds its GUID already there. Only downloads it already lists count (`IsFromThisSession`: not transient, not a store install).

```
click --> item created --> [save dialog, if asking] --> path decided --> bytes
                                   |                         |
                                Cancel: item cancelled,      +--> downloadDidStart, once
                                path still empty: nothing
```

- A download restored from an earlier session has a path but started before this session, so `IsFromThisSession` leaves it out. An interrupted download resumed in this session was reported when it first started and isn't reported again.
- **Alternative: `ClairUI` finds new IDs by comparing snapshots.** It needs no contract change, but the snapshot shows the item while the save dialog is still open, every window of the profile gets it, and `ClairUI` would be guessing at state the engine has. Rejected: the contract change is small and an engine build is an expected cost.
- **Alternative: start at the click.** The renderer would have to report the click and Clair to match it to a download that may never start (a link to a page, a cancelled dialog). The owner wants the flight after Save. Rejected.

### D2. One new callback, sent to the window the download came from

`ClairWindow` gains:

```objc
// A download started from one of this window's tabs: where it's saved was
// just decided, after the save dialog when the profile asks. Sent once per
// download, and only to this window.
- (void)downloadDidStart:(NSString *)downloadID NS_SWIFT_NAME(downloadDidStart(_:));
```

Each window's `ClairDownloads` sends it only when the item's `WebContents` (`content::DownloadItemUtils::GetWebContents`) is one of its own window's: a tab's, a split pane's or a Peek's. An item with no `WebContents`, or one in no window, is reported by none, which is the spec's "no tab started it", unless a window held its page earlier in the download's life: then that window reports it (see "Risks", the `target="_blank"` link).

It is sent directly, not through the batched `Flush`, and before the snapshot that follows, so the flight starts on the same turn as the path is decided. It carries only the ID: the flight needs nothing else, and a later use can look the download up in the model.

- **Alternative: a flag on the `ClairDownload` snapshot** ("started in this window"). A flag describes state, and this is an event: `ClairUI` would have to remember which flags it had already acted on. Rejected.

### D3. The flight is a view in `WindowOverlaysView`

`DownloadFlightView`, a layer-backed view the size of the glyph at its largest, added to `WindowOverlaysView` for the length of one flight and removed when it ends. It draws the glyph once (`SymbolDrawing`, `arrow.down.circle` in the accent colour on a white disc, with a soft accent shadow) and is moved, scaled, squeezed, turned and faded by layer animations, which ADR 005 allows as animation transforms.

- `WindowOverlaysView` is above the page and the sidebar and pinned to the window's edges, so the flight crosses both, and is clipped at the window's edge for a pointer outside it with no code for that case.
- The view takes no clicks (`hitTest` returns nil), isn't an accessibility element, and is pinned at the overlays' top-left corner at its fixed size, which a view without a place would leave ambiguous: its place on the path is its layer's animated transform. AppKit gives the flipped overlays' layer the view's own geometry, with the view's layer anchored at its top-left corner, so the transform turns and scales about the glyph's centre and then moves it to the path's point.
- `BrowserWindowController.downloadDidStart(_:)` asks a small `DownloadFlightController` to fly. It is a callback for an event, so it needs no `ModelEffect` and no model state.
- Several flights are several views; each removes itself as its animations end. Core Animation doesn't run that completion in a window that isn't drawn, as CI's tests showed, so the controller also takes the view out 0.1 s after the flight's time is up (`endMargin`), through the same injected wait as the catch; whichever comes first ends it, once.
- **Alternative: a transparent child window covering the pointer and the button**, so the glyph shows outside the window. More code and edge cases (another display, full screen) for a case Arc doesn't draw either. Rejected by the owner.
- **Alternative: animate the downloads button's own glyph.** It can't leave the sidebar. Rejected.

### D4. The path is a toss: steady across, a parabola up and down

`DownloadFlight.position(at:from:to:)`, pure, in window coordinates, for a progress `t` from 0 to 1:

- **Across:** linear from the start's x to the end's.
- **Up and down:** the parabola through the start and the end whose top is `Metrics.DownloadFlight.rise` (120 pt) above the higher of the two. Arc's top is about 135 pt above its start with the button far below; measuring the rise from the higher point keeps a toss when the pointer is below the button.
- **Start:** Arc's: `Metrics.DownloadFlight.startOffset`, 40 pt above the pointer and 17 pt towards the landing point, from the pointer's place (`NSEvent.mouseLocation` converted to the window) as the callback arrives. Starting above the pointer keeps the glyph's first, faint frames clear of the pointer's own image.
- **Length:** `Metrics.DownloadFlight.duration`, 0.8 s, linear in time: the toss's own shape gives the slowing at the top and the speeding into the button, as Arc's does.

It runs as two keyframe animations of the layer's position, x and y, sampled from the function at 60 steps, so the layer follows the same curve the tests check.

- **Alternative: a quadratic Bézier with one control point.** It looks similar, but its speed across isn't steady, and its top isn't where a tested number says. Rejected.
- **Alternative: a spring (`SpringValue`).** A toss doesn't overshoot its target. Rejected.

### D5. The glyph's size and coming in

Pure functions of `t` beside the path, with their numbers in `Metrics.DownloadFlight`:

| | Start | Top of the path | Landing |
|---|---|---|---|
| Size | 30 pt | 47 pt | the downloads button's glyph, 18 pt |
| Opacity | 0, to 1 over the first 70 ms | 1 | 1, to 0 over the last 50 ms |
| Width over height | 0.75 | 1 | 1 |
| Turn | 25° towards the button | 0° | 0° |

The glow is the disc's shadow in the accent colour at 40% opacity with a 14 pt blur, which the view leaves 18 pt for on each side: tuned by hand beside `arc-reference/glyph-closeups.jpg`, where a 10 pt blur at 50% looked tighter and stronger than Arc's.

Arc's glyph lands at 11 pt, as a badge on its library button. Clair's button has no badge, so the glyph shrinks to the button's own glyph and fades out over it, and the button's ring, which already shows the download's progress, is what remains. The button catches it (D8).

### D6. Where it lands

`DownloadFlightController` takes the downloads button's frame in window coordinates from the sidebar's footer, as `AnchorResolver` gets its controls' frames.

- **Button on screen** (the sidebar shown in place, or hidden and revealed at that moment): the centre of the button.
- **Otherwise** (the sidebar hidden and not revealed, or a page in full screen): the window's leading edge, at the height the button's centre has in the footer, with the glyph's centre on the edge so it leaves through it. The height comes from the footer's metrics, not from a view that isn't in the window.
- The end is read once, as the flight starts. A sidebar that conceals during the 0.8 s leaves the glyph landing where the button was.
- In a right-to-left layout the leading edge is the right one; the same code, since the frames are the views' own.
- **Alternative: Arc's tile, or revealing the sidebar.** Both offered to the owner after the probe; the owner chose the edge.

### D7. When no flight shows

`DownloadFlightController` flies nothing when:
- Reduce Motion is on (`reducesMotion`, injected as in the other views);
- the window isn't visible, or is miniaturized.

A window that isn't key still flies: the download came from it, and it may be in view.

### D8. The button catches the glyph

As the glyph lands, the downloads button's glyph dips `Metrics.DownloadFlight.catchDip` (3 pt) and comes back up: down over 80 ms, eased out, starting 50 ms before the flight ends, so it is moving as the glyph fades into it, then back on a spring with a little overshoot, about 0.3 s. Arc's button doesn't move; the owner asked for the catch.

- It is a transform on the glyph view's layer inside `DownloadsButtonView` (`catchLanding()`), an animation transform, so no frame or constraint changes, the button's hover fill and hit area stay where they are, and the footer's layout isn't touched.
- `DownloadFlightController` calls it on a timer from the flight's start, only when the flight lands on the button (D6): a flight to the window's edge catches nothing.
- A second landing during a catch starts the dip again from where the glyph is; the spring settles at rest either way.
- No catch without a flight, so none under Reduce Motion (D7).
- **Alternative: scale the button (a pulse).** A pulse reads as "look here", not as taking a weight. Rejected for the dip the owner described.
- **Alternative: move the whole button, fill included.** The hover fill moving under a resting pointer looks like a layout shift. Rejected.

## Risks / Trade-offs

- **A link that opens a tab which closes as the download starts** (`target="_blank"` to a file). The item's `WebContents` may be gone, or be the closed tab's, by the time the path is decided, and then no window shows a flight. → Task 1.4 checked this case by hand: with only D2, the download started, its tab closed, and no window was told. So each window's `ClairDownloads` also remembers, shared by every window, which window last held the page of each download not yet reported, by its browser's session ID, and with the page gone the download is reported to that window. The new tab is in the opener's window, so this is the opener's window. Checked again with it: the download reported once, to that window, both saved to a folder and after the save dialog. A download no page of a window ever held, such as an extension's, has no such window and still flies nowhere.
- **A slow first response.** The download starts when the server answers, which can be seconds after the click, and the pointer may be elsewhere by then. → Accepted: the glyph starts from the pointer as it is, which is the rule for the save dialog too.
- **A large glow over the page costs a frame.** The glyph is drawn once into a small layer and only transformed, so the page isn't redrawn. → Task 2.6 records it at 60 fps over a playing video.
- **The contract changes**, so the engine key does, and every push before the engine is published re-runs the patch check. → Build the engine once the overlay code is right, and push `ClairUI` work and docs after it.

## Open Questions

- **The downloads list during the save dialog.** The snapshot doesn't filter on the save path, so the list probably shows a download while its dialog is still open. Not checked, and not this change's: if it does, it is a bug fix against "Downloads indicator", with the same condition as D1.
