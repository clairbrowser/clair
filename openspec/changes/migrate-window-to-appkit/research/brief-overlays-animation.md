# Brief: overlays, Peek controls, tab switcher, tooltip and springs, from SwiftUI to AppKit

> Research for `migrate-window-to-appkit`, written before the work started, from `main` at `aa6330b6`. Where this brief and `../design.md` differ, `design.md` wins: it holds the decisions made since, and D18 answers this brief's open questions. Other briefs it names are in this folder.

Research only; nothing in the repository was changed. Everything below was read from the code at `main` (`aa6330b6`) unless it says **unverified**. Numbers marked "measured" come from running SwiftUI and AppKit in a throwaway `swift -` interpreter on this Mac (macOS 27.2), fed from standard input: no file written, no build of the repository.

Read first: `CLAUDE.md`, "AppKit and SwiftUI" in `docs/native-window.md`, and D16 to D23 of the sidebar migration's design (`git show 43e7a705:openspec/changes/migrate-sidebar-to-appkit/design.md`). The "what it found" lists there are the best source of SwiftUI-to-AppKit facts; this brief cites them as "sidebar Dnn".

All paths are in `native/ClairUI/` unless given in full.

---

## 0. Decisions that apply to every subject

### 0.1 Drawing: layers for shapes, `draw(_:)` only for text and symbols

- Fills, borders, gradients and shadows are `CALayer`s (`cornerRadius` + `cornerCurve = .continuous`, `borderWidth`, `CAGradientLayer`, `shadowPath`). They cost nothing to animate and nothing on resize. The sidebar already does this (`FadingFillView`, `CardBackground` in `UpdateBannerView.swift`, `IconButtonView.chrome`).
- Text is `TextLabel`; symbols are `SymbolView`. Both draw in `draw(_:)`.
- One-off images (the dragged page card) are drawn with Core Graphics into an `NSImage`, as `FavoriteTileView.liftedImage` does.
- SwiftUI's `Capsule()` and `RoundedRectangle(cornerRadius:)` both default to `.continuous` (measured). So every shape in these files is a continuous-corner shape, and `cornerCurve = .continuous` is right everywhere. A capsule is `cornerRadius = height / 2` with the continuous curve (the incognito badge does this and passed the pixel comparison).
- SwiftUI `strokeBorder(_, lineWidth: w)` is an inner stroke: `CALayer.borderWidth = w` matches it (the border follows `cornerRadius` and `cornerCurve`).
- SwiftUI `.shadow(color: c.opacity(o), radius: r, y: dy)` maps to `shadowColor = c`, `shadowOpacity = o`, `shadowRadius = r`, `shadowOffset = (0, dy)` on a layer in a flipped view (positive y is down there). This mapping is the one the sidebar used and compared pixel for pixel (`NewSpaceIllustration`: SwiftUI `radius: 2, y: 1` became `shadowRadius = 2`, offset `(0, 1)`). A Core Graphics shadow is different: SwiftUI `radius: 3` measured as `blur: 6.5` px (`FavoriteTileView.liftedShadow`). Always set `shadowPath`, and never put the shadow on a layer with `masksToBounds`.
- Layers that back a view have implicit actions off. Standalone sublayers animate implicitly, so every non-animated change to one (frames in `layout()`, colours on an appearance change) goes inside `CATransaction.setDisableActions(true)` (`withoutActions` in `TabListCell.swift`).
- Dynamic colours on layers are resolved inside `effectiveAppearance.performAsCurrentDrawingAppearance` and again in `viewDidChangeEffectiveAppearance` (or use `wantsUpdateLayer`/`updateLayer()` as `DynamicFillView` does). An incognito window is dark whatever the system is, so never resolve against `NSApp.effectiveAppearance`.

### 0.2 Sizing: no `fittingSize`, no intrinsic size, no constraints

Today the root asks each host for `fittingSize` (`layoutOverlays`, `PageCardView.layoutSurface`, `TooltipWindow.show`), and `SelfSizingHostingView` marks its superview for layout when SwiftUI's content size changes (`invalidateIntrinsicContentSize` and its `layout()` override).

Replacement, the same for every overlay:

- Each view has a pure function for its size, for example `func size(maxWidth: CGFloat) -> CGSize`, worked out from its content and metrics alone. Put the metrics and the frame arithmetic in a pure `enum` (as `SwitcherLayout`, `PeekLayout` and `ToolbarLayout` already are) so unit tests can check them without a window.
- The content's setter marks the parent: `superview?.needsLayout = true` (and its own `needsLayout`). That is the whole replacement for `SelfSizingHostingView`. Content and frame then change in the same run-loop turn, so no frame is drawn at the old size.
- A view never marks its parent from `layout()` or `setFrameSize`: that is the loop the Auto Layout trap describes.
- **Never call `NSView.fittingSize` on these views.** It runs the Auto Layout engine over the subtree and answers nonsense for a view without constraints. `NSButton.sizeToFit()` and `intrinsicContentSize` of an `NSButton` or `NSTextField` are fine (they ask the cell).
- No `NSStackView`, `NSGridView`, anchors or `translatesAutoresizingMaskIntoConstraints = false` anywhere in the window or its child panels' shared code. Frames are set in `layout()`.

### 0.3 Which animation API where

I checked each animation in these subjects against the sidebar's frame-by-frame classes. The rule that falls out:

| The animated value… | Use | Why |
|---|---|---|
| is a transform, opacity, colour or bounds of one layer, and nothing else is laid out from it | Core Animation: `CASpringAnimation`, `CABasicAnimation`, or an implicit `CATransaction` on standalone sublayers | Runs in the render server, no per-frame layout, exact curve, trivial to write |
| is a window's alpha | `NSAnimationContext` + `animator()` | Not a layer property |
| moves or resizes *other* views every frame (the page resizing with the sidebar, the split ratio, the title pushed by the speaker, tiles reflowing) | a display link stepping a value, then `layout()` (`SpringValue`, `SpringProgress`, `EasedProgress`) | The web contents view must be resized each frame; Core Animation can't do that |

Every animation in subjects a to g is of the first two kinds. **None of them needs `SpringProgress`, `EasedProgress` or a display link.** The only display-link users in this brief are the ones in subject h, which are of the third kind and stay.

Two rules for Core Animation here, both learned by the sidebar:

- AppKit owns a view-backed layer's `anchorPoint`, `position` and model `transform`. Don't set them. To scale about a point, add an explicit animation whose transforms carry the compensating translation, as `PeekLayout.growTransform(from:position:scale:)` does. Points are in the superview's top-left coordinates for a flipped view (checked there with a 60 fps recording).
- End things with a timer, not an animation's completion: "a window out of sight may never run the animation to its end" (sidebar D18, `SpacePagerView.timer(after:)`).

SwiftUI curve equivalents (control points measured from `CAMediaTimingFunction`):

| SwiftUI | Core Animation |
|---|---|
| `.easeIn(duration:)` | `CAMediaTimingFunction(name: .easeIn)` = (0.42, 0, 1, 1) |
| `.easeOut(duration:)` | `.easeOut` = (0, 0, 0.58, 1) |
| `.easeInOut` | `.easeInEaseOut` = (0.42, 0, 0.58, 1) |
| `.spring(response: r, dampingFraction: ζ)` and `Spring(response:dampingRatio:)` | mass 1, stiffness (2π/r)², damping 4πζ/r. Same as `CASpringAnimation(perceptualDuration: r, bounce: 1 − ζ)` for ζ ≤ 1 (measured: identical mass, stiffness and damping) |
| `.snappy(duration: d)` | response d, ζ 0.85 |

### 0.4 Observation

`ViewObservation` is sound and I'd keep using it, but only where a view is naturally a function of an observable object it holds: the notice popup (`NoticeState`) and the Peek controls (`PeekConfirmState`, `shownSplit`). For the rest (toast, status, infobars, crashed page) the controller already works out which pane shows what; it should push plain values into views that update in place. Don't make those views observe.

`ViewObservation` only tracks while its view is in a window, so a view that observes must stay in the tree while empty (the notice popup does today) or it will never hear that it should come back.

### 0.5 Colours: `Color.mix` is Oklab, and SwiftUI's accent may not be AppKit's

- `Color.mix(with:by:)` mixes in Oklab with premultiplied alpha (measured against 28 cases in both modes, equal to two decimals of 0…255). `NSColor.blended(withFraction:of:)` gives visibly different colours (for example black mixed with the accent by 0.4: Oklab (0, 34, 72), sRGB (0, 54, 102)). A shared Oklab mix is needed; see "Shared pieces".
- **Trap, measured in a bare process, unverified in the app:** with the system's default (multicolour) accent, `Color.accentColor` resolved to (0, 136, 255) in Light Mode and (0, 145, 255) in Dark Mode, which is `NSColor.systemBlue`, while `NSColor.controlAccentColor` resolved to (0, 122, 255) in both. Every subject here uses `Color.accentColor`; the AppKit window already uses `controlAccentColor` (focus ring, drop zone, `NSColor.accent(opacity:)`). Measure in the test copy (probe pixel measurement of a Peek button's glyph or a key cap's border) before choosing. See the open questions.
- `Color.primary` is `labelColor` (alpha 0.847); `Color.primary.opacity(x)` is `NSColor.primary(opacity: x)` in `Fills.swift`. `Color.secondary` is `secondaryLabelColor`.
- `OverlayStyle.background` is `windowBackgroundColor`; `OverlayStyle.secondary` is `secondaryLabelColor`. Both stay as SwiftUI `Color`s while the command bar and find use them; add `NSColor` forms beside them.

### 0.6 Accessibility rules that keep the runtime suite passing

- XCUITest finds elements by identifier in the tree, and reads `value`, `label` and `isSelected`. The contract per element is listed in each section and summarised under "Tests".
- A SwiftUI `Text` with an identifier is a static text whose **value** is the text. The AppKit form is `ElementView(.staticText, identifier:)` with `setAccessibilityValue(text)` (precedents: `IncognitoBadgeView`, `CentredText`).
- A `TextLabel` is an `NSTextField`, so it is an accessibility element of its own unless told `setAccessibilityElement(false)`. Inside a composite element, turn it off, or tests will find duplicate static texts. `ElementView` with a role other than `.group` already answers no children.
- An element that should not exist must be **out of the view tree**, not hidden. The code has contradicting comments on whether a hidden view leaves the tree (`PageCardView.showStill` says it can stay). The runtime suite asserts `!element("clair.toast").exists` and `!element("clair.peekSplit").exists`.
- A custom control without a cell must answer `accessibilityHitTest` with itself and give its own `accessibilityFrame` (`IconButtonView` does both; sidebar D22 explains what broke without them).
- SwiftUI's `.accessibilityElement(children: .contain)` makes a group. Use `ElementView(.group, identifier: …)` where a test finds the container by identifier (`clair.infobar`, `clair.crashedPage`, `clair.tabSwitcher`).

---

## a. The notice popup (`NoticePopup.swift`, `KeyCap` in `Tooltip.swift`)

### Today

**What shows it.** `model.notice.show(Notice(text:shareURL:identifier:))` from four places: Copy URL (`clair.copiedURL`, with `shareURL`), Chromium's exclusive-access notices (`clair.fullscreenNotice`), zoom (`clair.zoomNotice`, text such as "110%"), and a tab or folder moved to another Space (`clair.tabMoved`). A key in the text is marked `|esc|`; `markingKeys(in:)` turns a bare word "Esc" into `|esc|` when the text has no bars.

**`NoticeState`** (`@Observable`): `notice`, `isShown`, a `hiding` task, `duration` 5 s, and `wait`, which tests replace.

- `show`: cancels the hide task. If a notice is up and shown, the new one replaces it in place (text changes, no animation, a new 5 s). Otherwise it sets `notice`, sets `isShown = false`, **sleeps 30 ms**, then `withAnimation(showAnimation) { isShown = true }`. The sleep exists only for SwiftUI: a view has no "from" state on the pass that inserts it, so the popup has to be drawn once at its small size before the animated change. It is not part of Arc's measured timing.
- `hide`: `withAnimation(hideAnimation) { isShown = false }`, then **sleeps 200 ms** and sets `notice = nil` if it's still the same notice and still hidden. The sleep is the 170 ms animation plus a margin; it stands in for a completion handler.
- `showExclusiveAccessNotice(nil)` hides only if the notice showing is the full-screen one.

**Animations.**

| What | Curve | Values |
|---|---|---|
| In | `.spring(response: 0.28, dampingFraction: 0.72)`, after the 30 ms | scale 0.1 → 1 about the popup's **top centre**, opacity 0 → 1, both with the spring |
| Out | `.easeIn(duration: 0.17)` | scale 1 → 0.1 about the top centre, opacity 1 → 0 |
| Replace in place | none | |

No Reduce Motion handling today: it springs regardless.

**Layout.** In order, from the leading edge: 13 pt, the message, then either 13 pt (no share button) or 13 pt + the 31 pt share button + 8 pt. Height 46. Then 12 pt of margin on every side for the shadow (`NoticePopupView.margin`), so the view is 70 pt high. `.fixedSize()`: it never truncates and has no maximum width.

- Message: its parts in a row, 4 pt apart. A text part is trimmed of spaces, 14 pt semibold, one line; white in Dark Mode, `Color.primary` in Light Mode. A key part is a `KeyCap`. An empty part (as before a leading `|esc|`) is skipped. Everything is centred vertically in the 46 pt. A 14 pt semibold line measures 17 pt high.
- Background: continuous rounded rectangle, radius 12, filled with a top-to-bottom linear gradient. Dark: top `Color(white: 0.17).mix(accent, 0.24)`, bottom `Color(white: 0.13).mix(accent, 0.22)`. Light: top `windowBackground.mix(accent, 0.18)`, bottom `windowBackground.mix(accent, 0.26)`. Inner stroke `Color.primary` at 0.12, 0.5 pt. Shadow black 0.18, radius 8, y 3.
- Share button: a 31 × 29 pt key face, radius 7 continuous, with 2 pt below it for the key's depth (31 × 31 in all, the whole of which takes the click). Face fill: Dark `white` at 0.3, Light `windowBackground.mix(accent, 0.08)`. Inner stroke `Color.primary` at 0.18, 0.5 pt. Depth: the same shape filled `Color.primary` at 0.16, 2 pt lower, behind the face. Glyph `square.and.arrow.up`, 14 pt medium, 1 pt above the face's centre; white in Dark Mode, `Color.primary` in Light. Plain button style (sidebar D16 measured a pressed plain button at 0.75 opacity, background included; not re-measured here). Tooltip "Share", no shortcut. Label "Share". **No identifier.**
- `KeyCap`: text 11 pt bold, colour `accent.mix(black, 0.55)` in Dark and `accent.mix(black, 0.15)` in Light. Horizontal padding 4 pt when the key has more than one character, none otherwise. At least 18 × 18. Radius 5 continuous. Face fill: Dark `white.mix(accent, 0.14)`, Light `windowBackground.mix(accent, 0.16)`. Inner stroke 1 pt: Dark `accent.mix(white, 0.35)`, Light `accent` at 0.45. Depth: the same shape filled `accent` at 0.6, 1.5 pt lower, behind the face, with 1.5 pt of room below (so 19.5 pt high in all). In Dark Mode the key is light with a deep glyph, on purpose.

**Where it sits** (`BrowserRootView.layoutOverlays`): the popup itself is 8 pt inside the top-trailing corner of the focused pane, below the toolbar while it shows: `x = pane.maxX − 8 + 12 − width`, `y = pane.minY + contentTop + 8 − 12`. The view is re-added last on each layout, so it is above everything, the command bar included.

**Clicks.** `SelfSizingHostingView.hitInset = 12`: the 12 pt margin passes clicks through. The popup's body does not pass them to the page (**unverified**: I read this from the purpose of `hitInset`, not from a test). The share button calls `NSSharingServicePicker(items: [url]).show(relativeTo: host.bounds, of: host, preferredEdge: .minY)`, with the whole host's bounds, margin included; `NSHostingView` is flipped (measured).

**Accessibility.** The popup is a group. Inside: one combined static text with the notice's identifier, whose value is the text with the bars removed ("To exit full screen, press esc", "esc again to exit fullscreen", "110%", "Tab was moved to Work"), and the Share button. The runtime suite reads `.value`.

### Proposed AppKit

Keep the names `NoticeState` and `NoticePopupView` (tests call `NoticePopupView.markingKeys` and the root reads `NoticePopupView.margin`).

- **`NoticeState`**: keep `notice`, `isShown`, `wait`, `duration`, `show`, `hide` exactly. Replace the two `Animation` constants with numbers (`showResponse = 0.28`, `showDamping = 0.72`, `hideDuration = 0.17`) and drop `withAnimation`. The file then imports no SwiftUI.
  - Drop the 30 ms sleep and set `isShown = true` at once: Core Animation takes an explicit `fromValue`, so nothing needs to be drawn small first. `NoticeTests` pass either way (I walked each test through both).
  - Keep the 200 ms removal as it is. It is already "a timer, not a completion", which is what we want.
- **`NoticePopupView: NSView`** (flipped), kept permanently in the root as today, zero-sized while there's no notice. It holds a `ViewObservation` that reads `state.notice` and `state.isShown` and reconciles:
  - no bubble and a notice → build the bubble, add it, run "in";
  - same bubble, another notice id while shown → set the content in place, `superview?.needsLayout = true`;
  - `isShown` went false → run "out", leave the bubble in the tree;
  - `notice == nil` → remove the bubble and its animations;
  - `isShown` went true while "out" is running → remove "out", run "in" from the presentation layer's current transform and opacity.
  - `hitTest`: nil outside `bounds.insetBy(12)`, itself or the share button inside.
  - `func size() -> CGSize`: zero without a notice, else the bubble's size plus 24 each way.
- **The bubble** (`ElementView(.group, identifier: "")`, layer-backed): a shadow on its own layer with `shadowPath` = `CGPath.continuousRoundedRect(bounds, cornerRadius: 12)`; a `CAGradientLayer` sublayer with `cornerRadius = 12`, continuous, `masksToBounds`, `borderWidth = 0.5`; then the message element and the share button as subviews.
  - Message: `ElementView(.staticText, identifier: notice.identifier)` with the value set, holding `TextLabel`s (accessibility off) and `KeyCapView`s.
  - Share button: an `IconButtonView` subclass or sibling (see "Shared pieces": it needs the key face behind the glyph, a fixed foreground and no hover background). `help = "Share"`.
  - The share picker keeps today's call, relative to the `NoticePopupView`'s own bounds, `.minY`, on a flipped view.
- **Animations.**
  - In: on the bubble's layer, `CASpringAnimation(perceptualDuration: 0.28, bounce: 0.28)` on `transform` from `growTransform(from: topCentre, position: layer.position, scale: 0.1)` to identity, and the same spring on `opacity` from 0 to 1. Mass 1, stiffness (2π/0.28)² = 503.55, damping 4π·0.72/0.28 = 32.31 (measured identical to SwiftUI's spring). `duration = settlingDuration` (Core Animation's is 0.47 s; SwiftUI's estimate is 0.60 s; the difference is under 0.05% of the travel). Opacity above 1 during the overshoot clamps, as in SwiftUI.
  - Out: `CABasicAnimation` on `transform` and `opacity`, 0.17 s, `.easeIn`, `fillMode = .forwards`, `isRemovedOnCompletion = false`; the bubble is removed when `NoticeState` clears `notice`.
  - A scale about a point plus its translation is linear in the scale, so interpolating the two matrices is exact, overshoot included.
  - Move `PeekLayout.growTransform` somewhere shared (a `CATransform3D` extension) rather than calling into `PeekLayout`.
- **Reduce Motion**: today there is none. Parity means none. I'd add "opacity only, 0.15 s linear, no scale" when `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`, as the Peek does, but that is a change of behaviour: ask the owner (open questions).
- **Deleted**: the SwiftUI `NoticePopupView`, `import SwiftUI` in `NoticePopup.swift`, the `SelfSizingHostingView` for the notice in `BrowserWindowController.init`, `noticeHost`.

---

## b. The capsule: toast and link status (`CapsuleText`, `StatusCapsule.swift`, the fade in `BrowserWindowController`)

### Today

**`CapsuleText`**: one line of text, truncated in the **middle**, default colour (`Color.primary`); 12 pt horizontal and 6 pt vertical padding; a capsule filled `windowBackgroundColor`; inner stroke `Color.primary` at 0.1, 1 pt; shadow black 0.12, radius 4, y 1; the identifier on the whole. It is a static text whose value is the text.

| | Font | Line height (measured) | Capsule height | Identifier |
|---|---|---|---|---|
| Link status | 12 pt regular | 15 | 27 | `clair.status` |
| Toast | 13 pt medium | 16 | 28 | `clair.toast` |

**Toast.** `showToast` sets `model.toast`; after `toastDuration` (3 s, through `toastWait`, which tests replace) it clears it if it's still the same toast. No animation in or out. Placed centred on the whole page area's bottom: `y = card.maxY − height − 16`, at most `card.width − 40` wide. `updateOverlays` makes a **new** `NSHostingView` for it on every pass while a toast shows, whatever changed.

**Link status.** `StatusCapsuleState` is pure and tested: shows once the pointer has rested on links for 0.5 s, hides 0.5 s after leaving, a new link while shown replaces at once, `reset()` when the command bar opens. `reportStatus` feeds it `model.wordedStatus` (the URL, worded with Option or Shift held, `SplitLogic.linkStatus`); `applyStatus` shows or hides and arms a `Task` for the next deadline.

- Fade: `NSAnimationContext`, 0.15 s, `animator().alphaValue`, to 1 on show and to 0 on hide; the host is removed in the fade-out's completion handler if the state is still hidden and the host is still the current one. A link that comes back during the fade-out fades the same host back in.
- Placed at the bottom-leading corner, 8 pt in, of the pane holding the link, or of the Peek when the link is in a Peek (`layoutOverlays`, `model.statusTabID`); at most half that page's width. `tracksWidth = true`, and `applyStatus` sets `rootView.needsLayout` after new text.

Neither has Reduce Motion handling; fades are fine under it.

Whether the capsules take clicks today is **unverified** (it depends on `NSHostingView`'s hit testing).

### Proposed AppKit

One shared view for both:

- **`CapsuleLabelView: ElementView(.staticText, identifier:)`** with `text`, `font`, and `func size(maxWidth:) -> CGSize` = (min(textWidth + 24, maxWidth), lineHeight + 12). Layers: the view's own layer carries the shadow with a capsule `shadowPath`; a fill sublayer with `cornerRadius = height / 2`, continuous, `borderWidth = 1`. A `TextLabel` inside, accessibility off, with the element's value set to the text. `masksToBounds` stays false so the shadow shows outside the frame (the frame is the capsule, as today).
- `TextLabel` truncates at the tail. Give it a truncation mode and use `.byTruncatingMiddle` here; check that `TextLabelCell.drawInterior` honours it (it draws the cell's attributed string, whose paragraph style carries the mode) and fix `drawnWidth`, which assumes `.end`.
- `text`'s setter marks `superview?.needsLayout`.
- `hitTest` returns nil: neither capsule has anything to click, and a capsule over a link shouldn't eat the click. If the owner wants today's behaviour instead, it is one line.
- **Toast**: the root keeps one `CapsuleLabelView` and a `var toast: String?`; it adds the view when a toast comes, sets the text in place, and removes it from the tree when there's none. No more view per update.
- **Status**: move `statusState`, `statusTimer`, `reportStatus`, `applyStatus` and `fade` out of `BrowserWindowController` into a small plain class (not a view controller), say `StatusCapsulePresenter`, that owns the state, the timer and the view and is told `report(text, commandBarOpen:)`. The fade code is already AppKit and stays as it is (`NSAnimationContext`, 0.15 s). Keep the "remove only if still hidden and still the same view" guard.
- **Deleted**: `CapsuleText`, `statusHost`/`toastHost` as hosting views, `SelfSizingHostingView.tracksWidth` once nothing else uses it.

---

## c. Peek's controls (`PeekViews.swift`) and the card's part (`PageCardView.swift`)

### Today

**The column** (`PeekControlsView`): Close, Expand, and Open in Split View when `model.shownSplit == nil`. Buttons are 34.5 × 33.5 pt on a 43.5 pt pitch (10 pt apart), aligned to the column's leading edge, or its trailing edge when `confirm.growsTowardPeek`.

| Button | Glyph (semibold) | Tooltip | VoiceOver label | Identifier | Does |
|---|---|---|---|---|---|
| Close | `xmark` 15 pt | "Close", ⌘ W; none while confirming | "Close Peek"; "Confirm close Peek" while confirming | `clair.peekClose` | `closePeek()` |
| Expand | `arrow.up.left.and.arrow.down.right` 14.5 pt | "Expand", ⌘ O | "Expand Peek into a tab" | `clair.peekExpand` | `expandPeek()` |
| Split | `rectangle.split.2x1` 14.5 pt | "Open in Split View" | "Open Peek in Split View" | `clair.peekSplit` | `openPeekInSplit()` |

**The disc** (`PeekButtonBackground`): a capsule (so nearly a circle, radius 16.75) filled white in Light Mode and `Color(white: 0.22)` in Dark; over it `Color.primary` at 0.08 while hovered (no fade); inner stroke `Color.primary` at 0.06 in Light and 0.12 in Dark, 0.5 pt; shadow black 0.16, radius 3, y 1. The glyph is `Color.accentColor`. The hit shape is the capsule. Plain button style.

**Confirm** (`PeekConfirmState`, shown by `peekDidKeepEscape(for:)` for the time Chromium gives, hidden when the shown Peek changes): Close becomes a red pill reading "× Confirm".

- Content: the × and "Confirm" (13 pt semibold) 5 pt apart, white, with 12 pt at each end; at least the button's size. Measured: about 96 pt wide (× 16.5, text 50.8). `PeekLayout.confirmWidth = 110` is the room kept for it.
- Fill `systemRed`, at 0.85 while hovered; shadow black 0.18, radius 3, y 1.
- It grows from the × without moving the column: to the trailing side, or over the Peek (to the leading side) when there are fewer than 110 pt beside the buttons.
- Animation: `.easeOut(duration: 0.1)` on the change, both ways; none with Reduce Motion. What it animates: the pill's width, "Confirm" fading in or out, the glyph's colour, and the disc cross-fading with the red.

**The card's part** (`PageCardView`, already AppKit and Core Animation; leave it alone):

- `peekControls: NSView?` is a subview of the card, hidden unless peeking, re-added last on layout so it's above the Peek's card. The controller moves the one controls view between the two cards with the Peek (`showPages`).
- Frame: from the first button's top-leading corner, `room = area.maxX − first.minX` wide and as tall as the column, where `area` is the card or, in a split, the whole page area. When `room < 110` it is instead 110 wide ending at the buttons' trailing edge, and the card calls `onConfirmDirectionChange(true)`, which sets `model.peekConfirm.growsTowardPeek`.
- `peekButtonCount` (3, or 2 in a split) is set by the root's layout, separately from the SwiftUI view's own `shownSplit == nil` check.
- In a split the card's `hitTest` reaches the controls beyond the card's bounds: it calls `view.hitTest` and takes any non-nil answer.

Animations on the controls' layer, from `animateOpening`:

| | Key path | From → to | Duration | Timing |
|---|---|---|---|---|
| Ride the Peek's corner out | `transform` | translation by 0.9 × (press point − the Peek's top-trailing corner) → identity | 0.19 s | (0.3, 1.0, 0.75, 1.0) |
| Fade in | `opacity` | 0 → 1 | 0.114 s (0.19 × 0.6) | linear |
| Reduce Motion | `opacity` | 0 → 1 | 0.15 s | linear |

On close the controls are hidden at once; a ghost card does the animating. The rest of the Peek's animations (grow 0.19 s, parent and wash 0.16 s with (0.25, 0.8, 0.5, 1.0), close 0.15 s with opacity keyframes [1, 1, 0] at [0, 0.33, 0.66]) are in `PeekLayout` and `PageCardView` and don't change.

Whether a click in the empty part of the controls' frame (beside or between the buttons) reaches the click catcher that closes the Peek is **unverified** today.

### Proposed AppKit

- **`PeekControlsView: NSView`** (flipped, layer-backed, `masksToBounds` false), keeping the name. Holds the three buttons, `showsSplitButton`, `growsTowardPeek`, `isConfirming`, and `weak var actions: (any PeekActions)?`.
  - A `ViewObservation` reads `confirm.isShowing`. Let the card tell the view the direction and the count directly (`peekControls.growsTowardPeek = …`, `showsSplitButton = peekButtonCount == 3`): that removes the round trip through the model and the second source of truth for the split button. `PeekTests.confirmGrowsOverThePeekOnlyWithoutRoomBesideIt` reads `model.peekConfirm.growsTowardPeek`, so either keep that property set as well or point the test at the view.
  - The split button is **removed from the tree**, not hidden, in a split (`SplitViewTests` asserts it doesn't exist).
  - `hitTest` answers a button or nil, so the card's split `hitTest` keeps working and a click beside the buttons closes the Peek.
  - `layout()`: button *i* at `(columnX, i × 43.5, 34.5, 33.5)`, `columnX` = 0, or `bounds.maxX − 34.5` when growing toward the Peek.
- **The buttons**: one `PeekButtonView`, built on `IconButtonView` once that allows a tooltip that differs from the label and no tooltip at all (see "Shared pieces"), or written beside it with the same press tracking. Per button: a disc layer (fill, 0.5 pt border, shadow with a capsule `shadowPath`), `IconButtonView`'s hover layer at `cornerRadius = 16.75` (its 0.08 of the label colour is exactly `Color.primary.opacity(0.08)`; make the fade instant to match), the glyph in the accent colour, `dimsWhenInactive = false`, hover that stays without key, `acceptsFirstMouse` true.
- **Confirm**: the close button's frame becomes the pill's frame at once (leading edge fixed, or trailing edge fixed when growing toward the Peek), and its standalone sublayers animate inside one `CATransaction` with `setAnimationDuration(0.1)` and `.easeOut`: the pill layer's frame, a red layer's opacity over the disc, the "Confirm" label's opacity, and the glyph's colour (a layer masked by the glyph image with an animated `backgroundColor`, or two glyph images cross-faded). With Reduce Motion, `setDisableActions(true)`. Hovered red is opacity 0.85.
- The card's animations need nothing: they are added to `peekControls.layer`, which exists for any subview of the layer-backed card.
- **Deleted**: all the SwiftUI in `PeekViews.swift` (`PeekControlsView`, `PeekRoundButton`, `PeekCloseButton`, `PeekButtonBackground`); `PeekLayout` and `PeekActions` stay. `safeAreaRegions = []` and `sizingOptions = []` in the controller go.

---

## d. Infobars and the crashed page (`OverlayViews.swift`)

Neither has a runtime test or a unit test today. Neither animates.

### Today

**`InfobarsView`**: the tab's infobars stacked with no gap. Each bar, in a row 10 pt apart, 12 pt from each end, at least 40 pt high: the icon at 16 × 16 if there is one; the message (system 13 pt, up to two lines); the link, if any, as a link-style button; flexible space; the cancel button, if any; the OK button, if any, as the **default button** (`.keyboardShortcut(.defaultAction)`); a plain `xmark` button with tooltip and label "Dismiss". Background `windowBackgroundColor`; a `Divider` along the bottom edge, inside the bar. Each bar is a group with identifier `clair.infobar`. Texts come from Chromium and are shown as they come. Buttons call `actions.infobar(id, of: tabID, didChoose: .link | .cancel | .OK | .dismiss)`.

The card asks `infobarView.fittingSize.height` and puts the bars across the top of the active container, above the page (`layoutSurface`). In practice that is 40 pt per bar (**unverified** on a bar whose content is taller).

`updateOverlays` makes a **new** hosting view for a pane's infobars on every pass, whatever changed. A press in progress on a bar's button can be lost that way (sidebar D20: "a view taken out of its window, even for a moment, loses the press it tracks").

**`CrashedPageView`**: centred in the pane, 12 pt apart: `exclamationmark.triangle` at 36 pt in the secondary colour; "This page crashed" in `.title2` semibold (17 pt, measured); "Something went wrong while showing this page." in the secondary colour (13 pt); a "Reload" push button, the default button, identifier `clair.crashedReload`. Background `windowBackgroundColor`. A group, identifier `clair.crashedPage`. The card gives it the pane below the infobars and hides the page.

### Proposed AppKit

- **`InfobarsView: NSView`** owned by the card. `func show(_ infobars: [any ClairInfobar], of tabID: TabID)` reconciles rows by `infobarID` in place and marks the card for layout; `var height: CGFloat` is 40 × the count. The card removes the view when the list is empty.
  - Row = `ElementView(.group, identifier: "clair.infobar")` with a `DynamicFillView` background and a 1 pt `separatorColor` line at the bottom.
  - Real `NSButton`s for cancel and OK (`NSButton(title:target:action:)`, sized with `sizeToFit()`); OK gets `keyEquivalent = "\r"`. A borderless `NSButton` with a link-coloured title for the link. The × is an `IconButtonView` with no hover background and the label colour. `NSButton.acceptsFirstMouse` is already true (measured).
  - The message is the one two-line label here. `TextLabel` is single-line; either give the row a small wrapping label, or lay it out as one line and switch to two when it doesn't fit (two 16 pt lines still fit the 40 pt bar).
  - Layout by hand: fixed items from both ends, the message takes what's left.
- **`CrashedPageView: ElementView(.group, identifier: "clair.crashedPage")`** with a `SymbolView`, two `TextLabel`s and an `NSButton` (identifier `clair.crashedReload`, `keyEquivalent = "\r"`), centred as a 12 pt-spaced column. `var tabID` is settable, as the controller updates it in place today.
- The card's `infobarView`/`crashedView` become typed, and `layoutSurface` uses `infobars.height`.
- **Deleted**: the two SwiftUI structs. `OverlayActions` stays (find uses it too).
- **Unverified, check by hand:** whether Return triggers a bar's OK or the crashed page's Reload today, with focus on the page and with focus in the sidebar. SwiftUI's default action in a hosting view and an `NSButton` key equivalent are routed differently; aim for whatever today does.

---

## e. The tab switcher (`TabSwitcher.swift`, `TabSwitcherLogic.swift`, `PinIcon`)

### Today

`TabSwitcher` (keys, a mouse monitor, previews), `SwitcherState`, `SwitcherLayout`, `SwitcherCard` and `RecentTabs` are plain Swift and stay as they are. Only the panel's content is SwiftUI.

**The panel** (`TabSwitcherPanel`): borderless, non-activating, never key or main, clear background, **`hasShadow = true`** (the window server's shadow, from the content's shape), `animationBehavior = .none`, a child of the browser window, sized and placed by `SwitcherLayout.panelFrame`. It shows 100 ms after Ctrl+Tab if Ctrl is still held, or at once on a second Tab. Nothing animates, by design.

**Content.**

- Background: continuous rounded rectangle, radius 22, filled `SwitcherLayout.background` (#F2F2F2 in Light, `windowBackgroundColor` in Dark), inner stroke `Color.primary` at 0.12, 0.5 pt. Group, identifier `clair.tabSwitcher`.
- Cards in a row with no gap, starting 15 pt from the left and 15 pt from the top (`SwitcherLayout.cardFrame(i)`: 181.5 × 157.5).
- A card, inset 12 pt: the preview, 157.5 × 105, clipped to a continuous radius of 5 with an inner stroke `Color.primary` at 0.08, 0.5 pt; under it the label area, 157.5 × 28.5. The selected card has a continuous rounded rectangle, radius 12, filled `accent` at 0.18, behind all of it.
- Preview: one page, or a split's two side by side with a 1 pt gap, over `textBackgroundColor`. A page with an image: scaled to fill, from its top, clipped. Without one yet: `textBackgroundColor` with the favicon at 24 pt in the middle (or the globe at 19.2 pt, secondary).
- Label: the favicons at 16 pt (one, or a split's two) and the title, 6 pt apart, centred in the width. Title 14 pt medium, one line, tail truncation; `primary` when selected, `secondary` otherwise. The weight never changes, so selection doesn't shift the text. A split's card has no title.
- A card is one element: label `card.label`, a button, selected when it is, identifier `clair.tabSwitcherCard`. Its children are hidden, so `PinIcon`'s `clair.tabFavicon` doesn't show up here.

**Clicks** are not the views': a local monitor for the left button's down takes a click in the panel and maps it with `SwitcherLayout.card(at:)`, before AppKit can turn the Control-click into a secondary click. Keep that.

`TabSwitcherPanelModel` (`@Observable`: `cards`, `selection`, `previews`) is written by `TabSwitcher.render()` and by previews as they arrive. `TabSwitcherTests` read `switcher.panelModel.previews`.

### Proposed AppKit

- **`TabSwitcherContentView: ElementView(.group, identifier: "clair.tabSwitcher")`** as the panel's `contentView`, with a background layer (radius 22, continuous, 0.5 pt border). It holds a `ViewObservation` over the same `TabSwitcherPanelModel` (keep the model and its name: Observation is not SwiftUI, and the unit tests then don't change). The content view is always in the panel, so the observation keeps running.
- **`TabSwitcherCardView: ElementView(.button, identifier: "clair.tabSwitcherCard")`** at `SwitcherLayout.cardFrame(i)`, reused across updates. `setAccessibilityLabel(card.label)`, `setAccessibilitySelected(isSelected)` (the sidebar's rows do the same). Optionally `onAccessibilityPress` = choose this card, which SwiftUI's version didn't offer.
  - Layers: highlight; a preview container with `masksToBounds`, radius 5, and the border; one image layer per page placed as `StillView.layout()` places its image (fill the width, keep the top); scale images in layers, not `draw(_:)` (sidebar D20 found only a layer matches SwiftUI's scaling).
  - `PageIconView` for the favicons (`.favicon` or `.globe(size: size × PageIconView.pinGlobeShare)`), and a `TextLabel` for the title.
- After the panel's frame or shape changes, call `panel.invalidateShadow()`: a layer-backed transparent window can keep the old shadow. **Check by eye** that the shadow follows the 22 pt corners.
- **Deleted**: `TabSwitcherView`, `TabSwitcherCardView` (SwiftUI), `PinIcon` once the dragged card (g) is done too.

---

## f. The tooltip (`Tooltip.swift`)

### Today

**`TooltipCenter`** (plain Swift, stays): one tooltip for the app; the innermost hovered control owns it; it shows after the control's delay (470 ms by default, 2 s for a row's title) and goes when the pointer leaves or any mouse button goes down (a local monitor; a clicked control stays quiet until the pointer leaves and returns). A changing label on the owner updates the tooltip in place.

- AppKit views call `pointer(isOver:_:tooltip:delay:)`.
- SwiftUI views go through `.tooltip()` → `TooltipModifier` (`onContinuousHover`, `onDisappear`, a `UUID` as the id) → `pointerMoved(over:tooltip:delay:view: nil)`. `isOutside` treats an entry with no view as outside any AppKit view.
- `dismiss()` has no caller.

**`TooltipWindow`**: borderless non-activating panel, clear, no window shadow, `ignoresMouseEvents`, a child of the window under the pointer, taking that window's appearance. Made on first show and **touched only while it shows** (the comment explains: ordering even a hidden panel out in full screen makes the window server redraw the material for a second). The capsule's top-leading corner goes 10 pt right of and 10 pt below the pointer; the whole view is kept inside the screen's visible frame and on whole points. It fades in over 0.1 s (`NSAnimationContext`) when it wasn't visible, and hides at once.

**`TooltipView`**: text split at the first newline.

- One line: 12 pt medium. Two lines: the title 12 pt semibold over the hint 12 pt regular at 0.7 of the ink, 1 pt apart, with 6 pt above and below.
- Ink: Dark `white.mix(accent, 0.1)`, Light `Color.primary.mix(accent, 0.3)` (which has alpha 0.893).
- Then the shortcut's `KeyCap`s, 3 pt apart, 6 pt after the text.
- 10 pt at each end; at least 28 pt high (two lines: 43 pt).
- Background: continuous rounded rectangle, radius 14 (half the height), or 12 for two lines. Fill: Dark `black.mix(accent, 0.4)`, Light `windowBackground.mix(accent, 0.07)`. Shadow black 0.22, radius 7, y 3, on the background only.
- 14 pt of margin all round for the shadow (`TooltipView.margin`). Never truncates. Hidden from accessibility.

### Proposed AppKit

- **`TooltipContentView: NSView`** (flipped) as the panel's content, with `func show(_ tooltip: Tooltip) -> CGSize` that sets the content and returns the size, replacing `host.rootView = …; host.fittingSize`. A background layer with the shadow, `TextLabel`s and `KeyCapView`s, everything with accessibility off (`setAccessibilityElement(false)` on the labels).
  - Size: width = 14 + 10 + text + (keys: 6 + their widths + 3 between) + 10 + 14; height = 14 + max(28, content) + 14.
- `TooltipWindow` keeps everything else, including the `NSAnimationContext` fade (a window's alpha isn't a layer property) and the "touch only while showing" rule.
- **`KeyCapView`**: shared with the notice; see "Shared pieces".
- **`.tooltip()` and the SwiftUI branch of `TooltipCenter` can't go yet.** `.tooltip(` is still used by `DownloadsList.swift` (3), `SiteControlCenter.swift` (3), `PageToolbar.swift` (1) and `OverlayViews.swift` (5: the command bar's ×, find's three buttons, the infobar's ×). Delete `TooltipModifier`, `View.tooltip`, the `view: nil` path of `pointerMoved`, the SwiftUI case in `isOutside`, and `ViewTooltipTests.aViewIsInsideASwiftUIControl` only when a grep for `.tooltip(` finds nothing. Dialogs, Settings and About don't use it.
- **Deleted now**: `TooltipView`, `KeyCap`, the `NSHostingView` in `TooltipWindow`; `dismiss()` if still unused.

---

## g. The dragged page card (`DraggedPageCard`, `PageDropView.cardImage`)

### Today

A 216 × 250 pt card (`SplitLogic.dragCardSize`): continuous rounded rectangle, radius 14, white in Light Mode and `Color(white: 0.2)` in Dark; no border, no shadow. In its middle, 14 pt apart: the favicon at 16 pt in an 18 × 18 box (or the globe at 12.8 pt, secondary), and the title, 13 pt bold, centred, up to three lines, black in Light and white in Dark, within 216 − 32 = 184 pt. Rendered by `ImageRenderer` at the window's scale, in the drop view's appearance, cached for the drag in `card` (cleared in `draggingEntered`), and set as each dragging item's image centred on the pointer (`morph`).

### Proposed AppKit

- A static function, for example `PageDropView.cardImage(icon:title:scale:appearance:) -> NSImage`, drawing in an `NSImage(size:flipped:drawingHandler:)` inside `appearance.performAsCurrentDrawingAppearance`, exactly as `FavoriteTileView.liftedImage` does: `CGPath.continuousRoundedRect` for the card; the favicon with high interpolation, or the globe through `SymbolView.draw`; the title through the same line-limited layout `CentredText` uses (`NSLayoutManager`, `maximumNumberOfLines = 3`, `.byTruncatingTail`, centred paragraph).
- `FavoriteTileView.drawIcon` is private and nearly what's needed: make it shared rather than copying it.
- The image's size in pixels should be whole, as SwiftUI's was (216 × 250 at 2× already is).
- Sidebar D19 notes that `ImageRenderer` draws a symbol slightly differently from SwiftUI's views, so the globe will differ a little from today's image; that was accepted there.
- **Deleted**: `DraggedPageCard`, the `ImageRenderer` call, and with (e) `PinIcon`; then `SplitViews.swift` needs SwiftUI only for `SpringValue`'s `Spring` (h).

---

## h. Springs: `SpringValue`, `SplitRatioAnimator`, `SpringProgress`, `EasedProgress`

### Today

- **`SpringValue`** (a struct stepped by a display link) is used by `BrowserRootView` (`sidebarShown`, `cardShown`, `revealed`) and by `SplitRatioAnimator`. These must stay frame by frame: each step calls `layoutSubtreeIfNeeded()` so the page resizes with the card, and a new target mid-flight keeps the velocity. Core Animation can't replace them.
- The only SwiftUI in it is `Spring`. The whole API surface used:
  - `Spring(response: Double, dampingRatio: Double)`
  - `spring.settlingDuration`
  - `spring.value(target: CGFloat, initialVelocity: CGFloat, time: TimeInterval) -> CGFloat`
  - `spring.velocity(target: CGFloat, initialVelocity: CGFloat, time: TimeInterval) -> CGFloat`
- Two springs: `SpringValue.spring` = response 0.2, ratio 0.9 (the sidebar and the divider); `revealSpring` = response 0.14, ratio 0.8. Both under-damped.
- `step(at:)` snaps to the target once `elapsed >= settlingDuration`, so the settling formula decides the frame on which it snaps.
- **`SpringProgress`**: `.snappy`'s spring written out (response = duration, ratio 0.85), from rest every time, done at 2.5 durations. Used by the speaker (0.25 s) and the favorites' room (0.15 s).
- **`EasedProgress`** with `UnitBezier` (ease-in only): the update banner's slot, 0.12 s.
- `UpdateBannerView.swift` has a third private copy, `BannerAnimation`, with its own spring formula and Bézier solver.

### The replacement for `Spring`

A value type in its own file. Call it `SpringCurve`, not `Spring`: dialogs and Settings still import SwiftUI, and a second `Spring` would shadow SwiftUI's there.

With mass 1: ω₀ = 2π / response, stiffness = ω₀², damping = 2ζω₀ = 4πζ / response. The value starts at 0 and goes to `target`; let y₀ = −target (the displacement from the target at t = 0) and v₀ = `initialVelocity`.

**Under-damped (ζ < 1).** a = ζω₀, ω_d = ω₀·√(1 − ζ²), A = y₀, B = (v₀ + a·y₀) / ω_d

- value(t) = target + e^(−at) · (A·cos ω_d t + B·sin ω_d t)
- velocity(t) = e^(−at) · ((B·ω_d − a·A)·cos ω_d t − (A·ω_d + a·B)·sin ω_d t)

**Critically damped (ζ = 1).** A = y₀, B = v₀ + ω₀·y₀

- value(t) = target + (A + B·t) · e^(−ω₀t)
- velocity(t) = (B − ω₀·(A + B·t)) · e^(−ω₀t)

**Over-damped (ζ > 1).** s = ω₀·√(ζ² − 1), r₁ = −ζω₀ + s, r₂ = −ζω₀ − s, C₁ = (v₀ − r₂·y₀) / (r₁ − r₂), C₂ = y₀ − C₁

- value(t) = target + C₁·e^(r₁t) + C₂·e^(r₂t)
- velocity(t) = C₁·r₁·e^(r₁t) + C₂·r₂·e^(r₂t)

**Settling duration.**

- ζ < 1: **T = ln((a + 1) / 0.001) / a**, with a = ζω₀. This equals SwiftUI's `settlingDuration` to every digit on 11 springs I tried (measured), including Clair's two.
- ζ ≥ 1: SwiftUI's answer looks like the first multiple of 0.1 s at which |value(target: 1, v₀: 0, t) − 1| < 0.001. I measured 18 such springs (all multiples of 0.1 s) and checked the rule by hand on 15 of them, 12 critically damped and 3 over-damped; I did not run the rule as code (**unverified as code**). Clair has no such spring in `SpringValue`.

What I measured against SwiftUI over a grid of times, targets and initial velocities:

- ζ < 1 and ζ = 1: value and velocity agree to within 9 × 10⁻¹⁵.
- ζ > 1: value agrees to 2 × 10⁻¹⁶. SwiftUI's **velocity** is larger than the derivative of its own value by exactly `target`, which looks like a SwiftUI bug. Don't try to match it.
- For ζ > 1 SwiftUI also reports a `stiffness` of ω₀²(2ζ² − 1). Don't derive anything from SwiftUI's `stiffness` there.

Store `settlingDuration` as a `let` worked out in `init`; `SpringValue.step` reads it every frame.

### Testing that the numbers are today's

- **Against SwiftUI itself**, in `native/ClairUITests`: the test target can import SwiftUI (`FillsTests`, `PeekTests` and others do), and ClairUI keeps linking it for dialogs. For Clair's two springs and a few others, over t = 0…1 s in 4 ms steps, targets {1, −1, 0.37} and initial velocities {0, 7.5, −12}, expect value and velocity within 10⁻¹² and `settlingDuration` within 10⁻¹². Keep this test; it costs nothing.
- **Golden numbers**, so the test also stands without SwiftUI (measured from SwiftUI on macOS 27.2):

| Spring | target, v₀ | t | value | velocity |
|---|---|---|---|---|
| 0.2 / 0.9 | 1, 0 | 0.016 | 0.09363005987269868 | 9.964813692386118 |
| | 1, 0 | 0.05 | 0.49396133182480695 | 11.087163017485652 |
| | 1, 0 | 0.1 | 0.8684741175081445 | 4.17797218816729 |
| | 1, 0 | 0.2 | 1.0003870124111407 | 0.09889925168320969 |
| | −0.6, 9.5 | 0.03 | −0.03401188909139463 | −7.019305110248007 |
| | −0.6, 9.5 | 0.12 | −0.5366757156666484 | −2.130285672221911 |
| 0.14 / 0.8 | 1, 0 | 0.016 | 0.1749317011108399 | 17.588032888271517 |
| | 1, 0 | 0.05 | 0.7471329605171753 | 12.112379121953197 |
| | 1, 0 | 0.1 | 1.0088957964749234 | 0.8953373355059364 |
| | −1, 12 | 0.04 | −0.5147064731769897 | −17.664740785266567 |

  Settling: 0.2 / 0.9 → 0.36373859335499803 s (stiffness 986.96, damping 56.549); 0.14 / 0.8 → 0.29289487358856287 s (stiffness 2014.20, damping 71.808).
- The three existing `SpringValueTests` (`WindowContentTests.swift`) keep passing unchanged.

### What I'd do with the other copies

Optional, and separable from everything else:

- `SpringProgress.progress(at:duration:)` is exactly `SpringCurve(response: duration, dampingRatio: 0.85).value(target: 1, initialVelocity: 0, time:)`; have it call that. Its "done at 2.5 durations" rule is its own and stays (`TabListCellTests.theSpeakersSpring` pins it).
- `BannerAnimation`'s spring case is the same formula, and its `bezier` is `UnitBezier` with 30 halvings instead of 40. One `SpringCurve` and one `UnitBezier` (with `easeOut` and `easeInOut` added) would serve all three.
- `SpringProgress`, `EasedProgress` and `BannerAnimation` are one class with three curves. Merging them is a tidy-up for the sidebar's owner, not needed for this work.

**Deleted**: `import SwiftUI` in `SpringValue.swift`; in `SplitViews.swift` once e and g are done.

---

## i. The hosting glue, and what's left when nothing is hosted

### Today

- `SelfSizingHostingView` (`hitInset`, `tracksWidth`, the two layout overrides): used for the notice, the status capsule and the command bar.
- `NSHostingView.edgeToEdge` (no safe area): the three toolbars, find, infobars, the crashed page.
- `BrowserRootView`: `findHost`, `statusHost`, `toastHost`, `noticeHost`, `commandBarHost`, each `NSView?` with `didSet { replace(…) }`; `replace(_:with:scrim:)` adds and removes, and manages the command bar's scrim and its press monitor; `layoutOverlays` sizes each with `fittingSize` and places it; `observeModel` reads the overlay state only to ask for layout.
- `BrowserWindowController`: `observeOverlays` re-arms `withObservationTracking` around `updateOverlays`, which reads the command bar, find, the status, the toast, the split and each pane's tab, and creates or removes hosts. The notice host and the Peek controls are made once in `init`.
- `PageCardView`: `infobarView`, `crashedView`, `peekControls` as `NSView?` with `didSet`, `layoutSurface`, `moveSurfaceViews` (which moves them into the Peek's container with the page).
- Z-order of the root's overlays is whatever order they were last added in, except the notice, which is re-added last on every layout.

### Afterwards (for these subjects; the command bar, find and the toolbar are other briefs)

Who makes what, and when:

| Overlay | Made by | When | Kept |
|---|---|---|---|
| Notice popup | the controller (it supplies the share action) | once, in `init` | always in the tree; empty and zero-sized without a notice |
| Peek controls | the controller (it is the `PeekActions`) | once, in `init` | moved between the two cards as today; split button out of the tree in a split |
| Toast capsule | the root | first toast | removed from the tree without a toast |
| Status capsule | `StatusCapsulePresenter`, held by the controller | first link | removed after its fade-out |
| Infobars, crashed page | each `PageCardView` | first needed | updated in place; removed when empty |
| Switcher panel | `TabSwitcher` (lazy, as today) | first Ctrl+Tab hold | |
| Tooltip window | `TooltipCenter` (lazy, as today) | first tooltip | |
| Dragged card image | `PageDropView` | per drag | |

- `BrowserRootView` gets typed properties in place of `*Host` (`noticeView: NoticePopupView`, `toastView`, `statusView`), a fixed z-order (status, toast, find, scrim, command bar, notice on top) instead of "last added", and `layoutOverlays` calling each view's size function. `replace(_:with:scrim:)` shrinks to the command bar's scrim handling.
- `updateOverlays` for these subjects becomes three pushes: `statusPresenter.report(…)`, `rootView.toast = model.toast?.message`, and per pane `card.showInfobars(…)` / `card.showCrashedPage(…)`. Keep `observeOverlays` as the one place that maps the model to what exists: the pane-to-tab mapping lives there and nowhere else.
- `SelfSizingHostingView` and `NSHostingView.edgeToEdge` are deleted by whichever brief removes their last user (the command bar and the toolbar respectively). Renaming `commandBarHost` breaks two lines in `SidebarFooterTests`.
- **View controllers: not worth it here.** An `NSViewController` adds a view-loading life cycle and a place in the responder chain. None of these overlays takes focus or keys, and none has a life cycle beyond "shown or not". The sidebar has a controller because it is a whole region with shared state between sections. What is worth having is a small plain object wherever there is timing state next to a view: `NoticeState` already is one, and `StatusCapsulePresenter` would be the second. The toast, the infobars and the crashed page need neither. Consider moving the overlay code out of the 1,500-line controller into `BrowserWindowController+Overlays.swift`, as Split, Pins and Switcher already are.

---

## Shared pieces: what exists, what to add

**Already there and enough:**

| Helper | Use here |
|---|---|
| `TextLabel` | every single-line text; add a truncation mode for the capsule's middle truncation |
| `SymbolView` (`show`, `place(in:)`, `draw`, `image(of:color:scale:appearance:)`) | every glyph; the last one gives a `CGImage` for a layer or a mask |
| `ElementView` | static texts (with a value), groups, the switcher's cards |
| `IconButtonView` | the infobar's ×; the base for the Peek buttons and the share key after the two changes below |
| `HoverTracker` | any hover outside `IconButtonView` |
| `DynamicFillView` | flat appearance-following fills (infobar and crashed page backgrounds, the divider line) |
| `FadingFillView` | a rounded fill that changes colour with a fade; not needed if the fill never changes |
| `CGPath.continuousRoundedRect` | shadow paths, and the dragged card's drawing |
| `PageIconView` | replaces `PinIcon` in views (favicon, spinner, globe) |
| `CentredText` (`NewSpaceForm.swift`) | the line-limited centred text layout for the dragged card's title |
| `FavoriteTileView.liftedImage` | the pattern for drawing a drag image |
| `StillView.layout()` | "fill the width, keep the top" for the switcher's previews |
| `SpacePagerView` | the pattern for a `CASpringAnimation` ended by a timer |
| `PeekLayout.growTransform` | scaling a view's layer about a point |
| `LoadingIndicatorView` | the pattern for standalone layers with `actions` nulled; nothing to reuse directly |
| `ViewObservation` | the notice popup, the Peek controls, the switcher's content |
| `NSColor.primary(opacity:)`, `.secondary(opacity:)`, `.accent(opacity:)` | most colours here |

**Justified additions:**

1. **An Oklab mix for `NSColor`** in `Fills.swift`, as a dynamic colour: `NSColor.mixed(_ a, with: b, by: f)` resolving both for the appearance. Algorithm, as measured against `Color.mix`: convert each to linear sRGB and then Oklab; multiply L, a and b by alpha; interpolate those and alpha linearly; divide by the result's alpha; convert back; don't clamp (some results are just outside sRGB, such as a blue of 257/255; use extended sRGB). Used by the notice (5 mixes), the tooltip (4) and the key cap (4). Golden values, with (0, 136, 255) as the accent: grey 0.17 mixed by 0.24 → (46.23, 65.71, 89.71); white by 0.1 → (233.87, 243.96, 256.66); black by 0.4 → (0, 33.70, 71.55); black at alpha 0.847 by 0.3 → (0, 24.35, 54.79) at alpha 0.893; the accent with black by 0.15 → (0, 108.42, 205.54); the accent with white by 0.35 → (116.30, 180.62, 258.78).
2. **`KeyCapView`** (notice and tooltip): three layers (depth, face, border) and a `TextLabel`; `static func size(for key: String)`. Not `KeyHint` (the command bar's flat key) and not `DialogKeyCap`.
3. **`CapsuleLabelView`** (toast and status).
4. **`SpringCurve`** (h).
5. **`IconButtonView`, two small changes:** no tooltip when `help` is empty (today it would show an empty capsule), and an accessibility label that can differ from the tooltip (Peek's "Expand" against "Expand Peek into a tab"). Then the Peek buttons and the share key are subclasses that add layers under the glyph.
6. **A shared "favicon or globe into a context" function**, from `FavoriteTileView.drawIcon`.
7. **NSColor forms of `OverlayStyle`.**

**On `mouseDown` overrides against gesture recognizers.** For a button, the three overrides in `IconButtonView` (press, drag out, release inside) are the standard way a control tracks a press, they give the pressed look for free, and its tests drive them directly. A click recognizer has no pressed state, and a press recognizer needs more code to get the same result. Recognizers earn their place where one view must tell several gestures apart; nothing in these subjects does. The switcher's clicks must stay with its event monitor because of the Control-click.

---

## Tests

### Unit tests that break or need rewriting

| Test | Why | What to do |
|---|---|---|
| `PeekTests.PeekWindowTests.theButtonsIgnoreTheTitleBarsSafeArea` | casts `peekControls` to `NSHostingView<PeekControlsView>` | replace with "the first button sits at `PeekLayout.buttonFrames(…)[0]` in the card"; drop `import SwiftUI` from the file |
| `SplitTests.SplitWindowTests.theLinkStatusLaysTheWindowOutWhenItsWordsChange` | builds a `SelfSizingHostingView<CapsuleText>` | rewrite on `CapsuleLabelView`: new text marks the superview for layout and widens `size(maxWidth:)` |
| `PeekTests.confirmGrowsOverThePeekOnlyWithoutRoomBesideIt` | reads `model.peekConfirm.growsTowardPeek` | passes if the card still sets it; otherwise read the view |
| `StatusCapsuleTests.NoticeTextTests` (3) | call `NoticePopupView.markingKeys` | pass if the name and the static stay |
| `ControlsTests.ViewTooltipTests.aViewIsInsideASwiftUIControl` | tests the SwiftUI path of `TooltipCenter` | delete with that path, not before |
| `SidebarFooterTests` (lines 383, 402) | `rootView.commandBarHost` | only if that property is renamed (another brief) |

Unchanged if the plan above is followed: `NoticeTests` (they use only `NoticeState` and the controller), `ToastTests`, `StatusCapsuleTests`, `TabSwitcherTests` (all of it, given `panelModel` stays), `SpringValueTests`, the rest of `PeekTests`, `SplitTests`, `WindowContentTests` and `ControlsTests`.

### Runtime suite: the contract to keep

| Identifier | What the suite does with it |
|---|---|
| `clair.zoomNotice`, `clair.fullscreenNotice`, `clair.tabMoved` | exists; `.value` is the text with bars removed; the full-screen one is looked up app-wide; gone when hidden |
| `clair.copiedURL` | not read by the suite today |
| `clair.toast` | exists; `.value` is the message; **must not exist** when there's no toast |
| `clair.peekClose` | `.click()`; `.label` contains "Confirm" while confirming and not after |
| `clair.peekExpand` | declared in the harness |
| `clair.peekSplit` | exists and `.click()`; **must not exist** for a Peek in a split |
| `clair.tabSwitcher` | exists app-wide while the panel shows, gone after |
| `clair.tabSwitcherCard` | in order: `.label`, `.isSelected`, `.click()` (with Ctrl held) |
| `clair.status`, `clair.infobar`, `clair.crashedPage`, `clair.crashedReload` | not used by the suite |
| `clair.tabFavicon` | only inside sidebar rows; must not appear inside a switcher card |

### New unit tests worth adding

- `SpringCurve` against SwiftUI and the golden table (h).
- The Oklab mix against `Color.mix(…).resolve(in:)` in both modes, in the style of `FillsTests`, plus the golden values.
- Notice: the parts of a message (plain, a key at the end, a key first, no key); the popup's size with and without the share button; value and identifier of the element; no share button without a URL; `hitTest` is nil in the 12 pt margin; the bubble leaves the tree when `notice` becomes nil; replacing a shown notice keeps the same bubble.
- Capsule: size = text + 24 by line height + 12; clamps at `maxWidth`; new text marks the superview.
- Key cap: 18 pt wide for one character, text + 8 for more, 19.5 pt high.
- Peek controls: button frames; the split button is absent, not hidden, in a split; label and tooltip while confirming; `hitTest` nil between buttons; the pill's frame for each growth direction.
- Infobars: 40 pt per bar; each button sends its `InfobarAction` with the right tab; an update with the same infobars keeps the same row views.
- Crashed page: Reload calls `reloadCrashedPage(of:)` with the current `tabID`.
- Switcher content: card frames equal `SwitcherLayout.cardFrame`; label and selected state; a preview arriving replaces the placeholder in place.
- Tooltip content: sizes for one line, with keys, and two lines.
- Dragged card: image size in pixels; a corner pixel is clear and the centre of an edge is the card's colour.

### Comparing by machine

`tests/probe/compare.sh` compares `main`'s build with a branch's, in pixels and in the accessibility tree, over a list of sidebar states. Add states for these subjects (a toast, each notice, a tooltip with and without keys, an open Peek with and without Confirm, the switcher, `chrome://crash`, an infobar, a hovered link), in Light and Dark. Record the notice's spring and the Confirm pill with `record.sh`.

---

## Suggested order of work

Each numbered item can be its own pull request and ship on its own; none needs a Changie fragment (no user-facing change). Update the "Still SwiftUI" list in `docs/native-window.md` in each.

1. **`SpringCurve`** (h). Pure arithmetic, tested against SwiftUI, nothing visible.
2. **Oklab mix, `KeyCapView`, `OverlayStyle`'s NSColor forms.** Helpers with tests; nothing uses them yet.
3. **`CapsuleLabelView`: toast and status** (b). Simple views, simple contract, and it fixes the view-per-update.
4. **The dragged card image** (g). One function, compared as an image.
5. **Crashed page and infobars** (d). Rare surfaces, standard controls, no runtime tests. The only question is Return.
6. **Tooltip content** (f). Seen everywhere, but one self-contained window. Needs 2.
7. **Notice popup** (a). The one new spring; the runtime suite reads it. Needs 2.
8. **Tab switcher content** (e). Its own panel; the runtime suite reads labels and selection. With 4 done, `PinIcon` goes.
9. **Peek controls** (c). The most interactive: hover, press, the Confirm pill, layer animations riding on it, two runtime test classes. Needs the `IconButtonView` changes.
10. **Glue clean-up** (i), as the last users go; partly in other briefs.

---

## Traps

- **One constraint turns Auto Layout on for the whole window.** That includes `NSStackView`, `NSGridView`, anchors and anything from a nib. `fittingSize` is the quiet one: it won't crash, it just answers wrongly.
- **Don't mark the parent for layout from `layout()` or `setFrameSize`.** Only from a content setter.
- **Don't replace a view to update it.** A view out of its window for a moment loses its press and its hover (sidebar D20). Today's toast and infobar hosts are replaced on every `updateOverlays` pass; the AppKit ones must update in place.
- **Hidden is not gone** for accessibility. Remove from the tree.
- **`TextLabel` is an accessibility element** unless turned off.
- **A custom control answers nothing to accessibility hit tests** unless it overrides `accessibilityHitTest` (sidebar D22).
- **Don't set a view-backed layer's `anchorPoint`, `position` or model `transform`.** Animate with explicit animations that carry their own translation.
- **End with timers, not completion blocks** (sidebar D18). The status capsule's removal sits in an `NSAnimationContext` completion today; that is existing behaviour, but a timer would be safer.
- **No `weak` reference to a window in a helper** (`docs/native-window.md`): forming one while the window is freed aborts Clair.
- **The tooltip window is touched only while it shows.** Don't "tidy" it into ordering out on every hide path.
- **The observing notice view must stay in the tree** while empty, or `ViewObservation` stops.
- **Standalone sublayers animate implicitly.** Wrap layout and colour updates in `setDisableActions(true)`, or shapes will trail their views by a quarter of a second.
- **`Color.mix` is not `blended(withFraction:of:)`.** And SwiftUI's accent may not be `controlAccentColor` (0.5).
- **The switcher panel's window shadow** may not follow a layer-backed shape until `invalidateShadow()`.
- **Localization.** Moving a string from `Text("…", bundle:comment:)` to `String(localized:bundle:comment:)` keeps its key only if the English and the comment are unchanged; sync the catalog afterwards and run `scripts/check-localization.sh`. A literal with a letter in `NSButton(title:)`, `stringValue`, `toolTip` and the like fails the merge gate; Chromium's texts in variables pass.
- **The share picker's anchor** is the whole popup view with its margin, on a flipped view, `.minY`. Keep all three or it opens somewhere else.
- **A notice has no maximum width** and can run past the card's leading edge. That is today's behaviour; leave it.
- **Pixel rounding.** SwiftUI rounds each view to the window's nearest pixel on its own (sidebar D19); use `pixel(_:)` and `onPixels(_:)` and let `compare.sh` judge. Half-point metrics here (34.5 × 33.5, 157.5, 19.5) are whole pixels at 2×.

## Open questions

For the owner:

1. **The accent colour.** If `Color.accentColor` and `controlAccentColor` do differ in the app as they did in a bare process (0.5), which should the notice, tooltip, key caps, Peek glyphs and the switcher's highlight use: SwiftUI's blue as today, or `controlAccentColor` like the rest of the AppKit window?
2. **Reduce Motion for the notice.** Today it springs regardless. Keep that, or fade only, as the Peek does?
3. **Clicks on the toast and the link status.** Pass through to the page (my proposal), or block as they may do today?
4. **A click beside the Peek's buttons**, inside the strip the controls occupy: should it close the Peek like a click anywhere else beside it (my proposal)?
5. **The 30 ms before the notice springs in** disappears with the SwiftUI workaround. Fine?
6. **Tidying the three display-link drivers** (`SpringProgress`, `EasedProgress`, `BannerAnimation`) into one: wanted now, later or never?

To settle by measurement or by hand before or during the work (all **unverified** above):

- Whether the notice's body, the capsules and the empty part of the Peek controls' frame take clicks today.
- Whether Return presses an infobar's OK or the crashed page's Reload today, and from which focus.
- The infobar's height when its content is taller than 40 pt, and the look of SwiftUI's link-style button (colour, pointer).
- The pressed look of the plain-style buttons here (taken as 0.75 opacity from sidebar D16).
- Whether a hidden AppKit view really stays in the accessibility tree (the code's comments disagree).
- The ζ ≥ 1 settling rule as code, if anyone ever adds such a spring.
