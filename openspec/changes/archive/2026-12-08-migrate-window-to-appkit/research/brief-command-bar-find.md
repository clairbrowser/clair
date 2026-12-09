# Brief: the command bar and the find field in AppKit

> Research for `migrate-window-to-appkit`, written before the work started, from `main` at `aa6330b6`. Where this brief and `../design.md` differ, `design.md` wins: it holds the decisions made since, and D18 answers this brief's open questions. Other briefs it names are in this folder.

Scope: `CommandBarView`, `SuggestionRow`, `KeyHint`, `DeleteSuggestionButton` and `FindFieldView` in `native/ClairUI/OverlayViews.swift`, and the controller and root-view code that hosts, focuses and sizes them. `CapsuleText`, `InfobarsView`, `CrashedPageView`, `OverlayStyle` and the `OverlayActions` protocol in the same file belong to other work and stay.

How to read the markers:

- **Verified**: read in the repository at `aa6330b6`.
- **From memory**: Chromium or AppKit behavior I know but could not read here (the Chromium tree was not readable).
- **Checked**: a claim about Chromium that was from memory and has since been read in the runner's tree (Chromium 157.0.8103.78), on 2026-12-06. Paths under it are relative to `build/src`.
- **Unverified**: how the running SwiftUI code behaves, which I could not run. Check it in the app before relying on it.

Paths are relative to the repository's root. `OV` = `native/ClairUI/OverlayViews.swift`, `BWC` = `native/ClairUI/BrowserWindowController.swift`, `BRV` = `native/ClairUI/BrowserRootView.swift`, `CBM` = `native/ClairUI/CommandBarModel.swift`, `NW` = `engine/overlay/chrome/browser/clair/window/clair_native_window.mm`, `BW` = `engine/overlay/chrome/browser/clair/window/clair_browser_window.mm`, `AC` = `engine/overlay/chrome/browser/clair/window/clair_autocomplete.mm`.

---

## 1. Behavior today

### 1.1 Command bar: the model and the round trip

`CommandBarModel` (CBM:11-206) is `@Observable`, holds all state and all rules, and needs no change. One model is one autocomplete session.

- `init` (CBM:42-52) starts the session and immediately queries the starting text.
- Typing: the field's binding calls `setText` (CBM:80-85), which stores the text and calls `session.query(text)`.
- The engine answers through `autocomplete(_:didUpdate:finished:)` (CBM:191-205): some results arrive synchronously inside `query`, more arrive later. The model keeps the first 5 (`maxRows`, CBM:16).
- Selection after an update: row 0, except when the update has the same IDs in the same order (a favicon arrived; selection stays), or after a deletion (`selectionAfterDeletion`).
- Engine side (AC:436-482, verified): inline autocomplete is off (`set_prevent_inline_autocomplete(true)`, AC:452), so **there is no inline completion** and the field never holds text the user didn't type. An empty query lists the window's other tabs, most recent first, then most visited sites. A query equal to the text the bar opened with sends nothing to remote sources.
- Suggestion IDs are reissued on every result update (`_nextSuggestionID++`, AC:430-434). Only a favicon update keeps them.

### 1.2 Opening

Everything goes through `showCommandBar(mode:)` (BWC:844-860):

| Trigger | Path | Mode |
|---|---|---|
| Cmd+T, File > New Tab | `ExecuteCommand` intercepts `IDC_NEW_TAB` (NW:132-135) | `.newTab` |
| Sidebar "New Tab" row, footer plus menu | `newTab()` (BWC:1157) | `.newTab` |
| Cmd+L, File > Open Location Bar | `IDC_FOCUS_LOCATION` → `SetFocusToLocationBar(true)` (BW:3477-3485); also `ClairLocationBar::FocusLocation/FocusSearch` (BW:285-292). Non-user-initiated requests are ignored | `.currentTab` |
| Click on the sidebar URL field | `editURL()` (BWC:1197) | `.currentTab` |
| New window on a single new tab page | `offerCommandBarIfNew()` (BWC:696-704), once per window, only while key. It closes itself if the page navigates while its text is still empty (BWC:682-685) | `.currentTab` |
| Engine: empty Space, a still's tab closed, a window that becomes key | `OpenNewTabPage` (BW:1573), `StillTabClosed` (BW:2780), `OpenCommandBarWhenShown` (BW:2084, posted as a task) | `.currentTab` |
| Add Split View, New Tab in a split | `opensCommandBarOnNewPane`, consumed in `activeTabDidChange` (BWC:736-738) | `.currentTab` |

Starting text (BWC:852): `.newTab` opens empty. `.currentTab` opens with `URLDisplay.editingText` (`native/ClairUI/URLDisplay.swift:59-64`): the tab's full URL, or empty on a new tab page.

Selection at open: the spec says "all selected" (`openspec/specs/command-bar/spec.md:26`). No code selects it. It happens because SwiftUI's `TextField` is an `NSTextField`, which selects all its text when it becomes first responder (from memory).

Toggle (BWC:847-851): the same mode again closes the bar and opens nothing. The other mode closes it and opens a new model in the same turn.

### 1.3 Closing

- Esc → `model.cancel()` (OV:108-111).
- Return, or a click on a row → `submit` → `close(opened: true)` (CBM:101-111).
- A click on the scrim → `onScrimClick` (BWC:155).
- A press in the sidebar → `sidebarPressClosesCommandBar` (BWC:827-831).
- The same shortcut again (BWC:849).
- Another tab becoming active (BWC:724-727), a still showing (BWC:714), page full screen starting (BWC:945), the browser closing (BWC:1070).

`onClose` (BWC:853-859) clears `model.commandBar`. If nothing was opened it calls `browser.focusPage()`; after a submit, Chromium's navigation moves focus.

The view is removed one main-actor hop later, in `updateOverlays` (BWC:270-291), not in the same call.

### 1.4 Keys in the field

| Key | Today | Where |
|---|---|---|
| Up / Down | `moveSelection(by: ∓1)`, clamped, no wrap. Repeats while held | OV:94-101 |
| Tab | `acceptKeyword()`; returns handled either way, so Tab never moves focus | OV:104-107 |
| Shift+Tab | **Unverified.** No handler matches it, so it probably moves focus out of the field | |
| Return | `submit(newTab: false)`: current tab in `.currentTab` mode, new foreground tab in `.newTab` mode. Key-down only, no repeat | OV:112-115, CBM:101-111 |
| Shift+Return, Cmd+Return | `submit(newTab: true)`: always a new foreground tab | same |
| Return with no rows | Nothing; the bar stays open | CBM:103 |
| Esc | `cancel()` | OV:108-111 |
| Option+Cmd+Delete | `deleteSelected()` through a hidden button's shortcut. Consumed even when the row can't be deleted, so it never edits text | OV:140-154 |
| Delete, empty field, keyword mode | `deleteBackwardInEmptyField()` through an `NSEvent` monitor | BWC:465-498 |
| Cmd+A/C/V/X/Z | The Edit menu's items reach the field editor through the responder chain | |

**Unverified:** whether Shift/Option/Cmd+arrows also move the selection today, and what Option+Return and Ctrl+Return do. The handlers match on the key, and I could not confirm how SwiftUI treats modifiers there.

### 1.5 Keyword (search engine) mode

- **Offered**: when not in keyword mode and the selected row has a `keyword` (CBM:71-76). The field's magnifier becomes the engine's icon (`fieldIcon`, CBM:60-68) and a hint "Search <engine>" with a "Tab" key shows at the trailing end (OV:116-132).
- **Tab** (`acceptKeyword`, CBM:115-135): strips the keyword from the start of the text, case-insensitively, trims spaces, sets `keywordName` and `keywordIcon`, **changes `model.text` to the rest**, and calls the session. The chip shows the engine's name and the placeholder becomes "Search…".
- **Delete in the empty field** (`deleteBackwardInEmptyField`, CBM:162-174): leaves keyword mode and **sets `model.text` to the keyword**. The monitor's exact conditions (BWC:483-498): key code 51, not a repeat, no Cmd/Option/Ctrl/Shift, the first responder is the field editor of a field inside the command bar's host, no marked text, empty string.
- Both of these change the field's text from the model side. Everything else flows field → model.
- An engine icon that loads late arrives with the next update (CBM:194-196).

### 1.6 Rows: pointer

- **Hover** tints the row grey and never moves the selection (OV:34-36, 167-173). Hover is keyed by suggestion ID. Because IDs are reissued on every update, a resting pointer probably loses the tint each time results change until it moves (**unverified**; the delete change's design accepted this lag).
- **Click** anywhere in the row's 50 pt, including its 2 pt top and bottom padding: `select(index)` then `submit()` with `newTab: false`, whatever modifiers are held (OV:174-177).
- **×** shows only while the row is hovered and `canDelete` (OV:305-309). Clicking it calls `model.delete(suggestion)` and does not choose the row. The selection stays on the same row, or on the row that took the deleted one's place (CBM:141-151). Tooltip "Delete Suggestion" with keys ⌥ ⌘ ⌫.

### 1.7 Scrim and the sidebar

- The scrim (`ClickCatcherView`, BRV:912-925) is transparent, covers the whole root view (BRV:605) and sits just under the command bar (BRV:243-256). A left press on it closes the bar and goes no further.
- The scrim lets points in the sidebar's frame through (`passesThrough`, BRV:204, 262-264).
- While the bar shows, a local monitor for left, right and other mouse-downs (BRV:266-288) tells the controller about a press that hits the sidebar. The controller closes the bar and records the mode, the tab and the event number (BWC:821-831). The press then reaches the sidebar normally.
- If that click's release lands on "New Tab" or the URL field with the same mode and tab, `clickClosedCommandBar` (BWC:837-842) stops it from reopening the bar.

None of this is SwiftUI and none of it needs to change.

### 1.8 Find

- **Open**: Chromium's find controller calls `ClairFindBar::Show` → `showFindWithText:` (BW:408-411) → `showFind(text:)` (BWC:895-904). If no find is open it sets `model.find = FindState(text:)`; `updateOverlays` then makes the host and makes it first responder (BWC:299-307).
- **Starting text**: the view copies `model.find.text` into its own `@State` on appear (OV:471). The contract says "holding `text`, all selected" (`native/ClairHost.h:1525-1526`); the select-all again comes from `NSTextField`.
- **Side effect of that copy (unverified)**: setting the state on appear should fire `.onChange(of: text)` (OV:418), which calls `find(text, forward: true)`. So opening find with a previous term probably starts that search at once and shows "1 of N".
- **Focus request while open**: `showFind` bumps `findFocusRequest` and makes the host first responder (BWC:898-902); the view sets its focus state (OV:480). The `text` argument is ignored in this branch.
- **Typing**: every change calls `actions.find(newValue, forward: true)` (OV:418) → `model.find.text = text; browser.find(...)` (BWC:1481-1484) → `FindFromField` (BW:497-516). Empty text stops finding and clears the result.
- **Return** finds the next match, **Shift+Return** the previous (OV:419-422). Key-down only.
- **Esc** → `closeFind()` (BWC:1486-1489): clears `model.find` and calls `stopFinding`, and Chromium's `EndFindSession` returns focus to the page (BW:466-471, 518-523).
- **Cmd+G, Shift+Cmd+G** are Chromium menu commands; they don't go through the field.
- **Result text** (`FindState.resultText`, `native/ClairUI/BrowserWindowModel.swift:546-561`): empty when the text is empty; "0 of 0" once a search finished with no match; empty while a search with no match yet is running; otherwise "N of M".
- **Buttons**: previous (tooltip "Previous match" ⇧ ↩), next ("Next match" ↩), close ("Close" esc). Previous and next are disabled while the field is empty. None takes keyboard focus (OV:432-464).
- **Closing from Chromium**: `hideFind` (BWC:906) on a tab switch or navigation. `pageFullscreenDidChange` stops finding (BWC:946-948).
- Tab in the find field has no handler; whatever SwiftUI does by default happens (**unverified**).

**Checked in `chrome/browser/ui/find_bar/find_bar_controller.cc` and measured on `main`** (`design.md` D14 has the decisions):

- Cmd+F, Cmd+G and Shift+Cmd+G all run `FindBarController::Show()`, which calls `ClairFindBar::Show` and then `SetFocusAndSelection()` every time. So "Focus request while open" above runs on each of them. Measured: with find holding "Count" and the keyboard in the page, Cmd+F then "o" left the field holding "o".
- `Show()` then searches by itself: for the page's selection (trimmed, up to 250 UTF-16 code units) as the active match, or else for the prefilled text, highlighting only, in both cases without scrolling. The side effect above comes on top of that search.
- `Show()` gives the page's selection to the field with `SetFindTextAndSelectedRange` after `ClairFindBar::Show`, and `ClairFindBar` only stores it (BW:431-435). Measured: Cmd+F with "Counter a" selected opened the field holding the previous term. A defect, fixed in phase 7.
- "Closing from Chromium" above is half of it: a switch to a tab whose find is open calls `ClairFindBar::Show(animate: false, focus:)`, and Clair ignores `focus`. Measured: the field took the keyboard from a page that had it. A defect, fixed in phase 7.
- The find text is one for the whole app: `find_bar_platform_helper_mac.mm` writes what is typed to the system's find pasteboard and clears every other tab's search. Two tabs with find open show the same text. Not a defect. An incognito or a guest window's typing isn't written, so its tabs keep their own text.

---

## 2. Visuals

All corner radii below are **continuous**: SwiftUI's `RoundedRectangle(cornerRadius:)` and `.rect(cornerRadius:)` default to `.continuous` (verified in the SDK's `SwiftUICore.swiftinterface`, lines 13262 and 13276). Use `cornerCurve = .continuous` on layers.

Color mapping, using the helpers in `native/ClairUI/Fills.swift:13-52`:

- `Color.primary.opacity(x)` → `NSColor.primary(opacity: x)`
- `OverlayStyle.secondary` → `.secondaryLabelColor`; with opacity → `NSColor.secondary(opacity:)`
- `Color.accentColor` → `.controlAccentColor`; with opacity → `NSColor.accent(opacity:)`
- `OverlayStyle.background` → `.windowBackgroundColor`
- **`Color(white:)` and `Color(red:green:blue:)` are sRGB.** `NSColor(white:alpha:)` is generic gray with gamma 2.2 and renders mid-greys about 3 levels of 255 off (0.235 comes out near 57 instead of 60). Use `NSColor(srgbRed:green:blue:alpha:)` for the panel's fill and border greys, which were tuned to measure as Arc's.

### 2.1 Command bar panel (OV:39-47, 186-204; BRV:604-615)

| | Value |
|---|---|
| Width | `min(764, window width − 40)`, rounded |
| Top | `round(window height × 0.34)` |
| X | Centred on the window, or on the focused pane while split, kept inside the window (`SplitLogic.commandBarMinX`), rounded |
| Height | 64 with no rows; `64 + 1 + 4 + 50n + 8 = 77 + 50n` with n rows (127, 177, 227, 277, 327) |
| Fill, Light | `windowBackgroundColor` |
| Fill, Dark | sRGB (0.085, 0.093, 0.093) |
| Corner radius | 14 |
| Border, Light | 0.5 pt of sRGB white 0.65, inside the edge |
| Border, Dark | 0.5 pt of sRGB white 0.235 at radius 14, then 0.5 pt of sRGB white 0.3 at radius 13.5 inset 0.5 pt: two concentric one-pixel lines |
| Shadow | Black 25%, radius 30, y +12 (downwards) |

Notes:

- The height assumes the `Divider` is 1 pt. `UpdateBannerView`'s `Hairline` (`native/ClairUI/UpdateBannerView.swift:262-283, 463`) replaced one with a 1 pt view of `separatorColor`. **Unverified for this panel**: measure `clair.commandBar`'s frame with rows before trusting 77 + 50n.
- The frame is on whole points so each border line is one crisp pixel (BRV:609).
- `strokeBorder` draws inside the shape. A layer's `borderWidth = 0.5` does the same; for Dark Mode use an outer layer and a sublayer inset 0.5 pt.
- **`.compositingGroup()` (OV:203) matters**: without it every subview, including the selected row's accent fill, casts its own shadow. In AppKit, put the shadow on one layer with a `shadowPath` of the panel's rounded rect, not on a container whose sublayers would each cast one.
- Shadow numbers map 1:1 onto `CALayer` in the existing code (`native/ClairUI/TabListCell.swift:293-299`: SwiftUI radius 2, y 1 → `shadowRadius 2`, offset (0, 1)). The root view is flipped, so +y is down.
- The shadow must not be clipped: the panel's frame is exactly the panel, and the shadow draws outside it.
- No animation anywhere: the panel, the rows and the hover tint all change instantly.

### 2.2 Field row (OV:51-135)

64 pt high, 20 pt horizontal padding, items 12 pt apart, all centred vertically. In order:

1. **Icon**, an 18 × 18 box at x = 20: `magnifyingglass` at 16 pt regular in the label color, or the engine's `NSImage` stretched to 18 × 18 with high interpolation.
2. **Keyword chip** (keyword mode only): the engine's name, 13 pt semibold, label color; padding 8 horizontal and 3 vertical; capsule filled with the accent color at 18%.
3. **Text field**: plain, 19 pt medium, takes the remaining width. With no chip its text starts at x = 50. Placeholder "Search or Enter URL…", or "Search…" in keyword mode.
4. **Hint** (while a keyword is offered): "Search <engine>" at 13 pt regular, label color at 39%, then 7 pt, then the key. One line.

The key (`KeyHint`, OV:346-361): "Tab" at 13 pt regular, label color at 60% Light / 77% Dark; 5 pt horizontal padding; at least 30 × 24; filled with the label color at 4% Light / 7% Dark; radius 6.

### 2.3 Divider and rows (OV:155-183, 221-341)

- Divider: inset 12 pt each side, directly under the field row.
- Rows area: 10 pt horizontal padding, 4 pt above the first row, 8 pt below the last.
- Each row is 50 pt: a 46 pt fill with 2 pt above and below. The whole 50 pt takes hover and clicks, so rows tile with no dead gap.
- Fill, radius 8: accent color when selected; label color at 4% Light / 7% Dark when hovered and not selected; clear otherwise.
- Inside the fill: 11 pt horizontal padding, items 12 pt apart, centred vertically.

Row items in order:

1. **Icon**, 16 × 16. The suggestion's `NSImage` stretched to fit with high interpolation, or an SF Symbol at the default body size (13 pt regular): `magnifyingglass` (search), `globe` (URL, open tab, unknown), `clock` (history), `bookmark` (OV:230-241). Symbol color: `secondaryLabelColor`, or white when selected.
2. **Text**, one line at 15 pt, **truncated in the middle**: the title in medium weight, then " — domain" in regular weight when the destination's host differs from the title and the row isn't a search (OV:244-247, 285-290). Title: label color, or white when selected. Domain: secondary at 80%, or white at 75% when selected.
3. A flexible gap. It is an item too, so the text ends at least 12 pt before whatever follows, and 12 pt before the padding when nothing follows.
4. **"Switch to Tab" tag** when `hasTabMatch`: 10 pt regular (`.caption`), padding 6 horizontal and 2 vertical, capsule of the label color at 15%, or white at 15% when selected. Text in the row's color.
5. **×** when hovered and deletable: 24 × 24, `xmark` at 12 pt regular, `secondaryLabelColor` or white on the selected row. Under the pointer: label color at 6% Light / 7% Dark, radius 6. 4 pt of extra trailing padding, so it ends 15 pt inside the row's fill. A plain button: it dims while pressed.

### 2.4 Find (OV:399-484; BRV:569-575)

| | Value |
|---|---|
| Height | 36 |
| Width | Its content's: 10 + magnifier + 6 + 180 + 6 + result + 6 + up + 6 + down + 6 + close + 10, capped at pane width − 20 |
| Place | 10 pt inside the focused pane's top-trailing corner, below the toolbar when it shows (`contentTop`) |
| Fill | `windowBackgroundColor`, radius 10 |
| Border | 1 pt of the label color at 10%, inside the edge |
| Shadow | Black 15%, radius 8, y +3 |

- Magnifier: `magnifyingglass` at body size (13 pt), `secondaryLabelColor`.
- Field: plain, system 13 pt, exactly 180 pt wide, placeholder "Find".
- Result: 10 pt with monospaced digits, `secondaryLabelColor`, at least 44 pt wide, right-aligned. A long result ("12 of 345") is wider than 44 pt and widens the whole bar.
- Buttons: `chevron.up`, `chevron.down`, `xmark` at body size in the label color, plain style. Each button is only as large as its glyph. There is no hover background.
- There is **no** `.compositingGroup()` here, so strictly each glyph also casts a very faint shadow onto the fill. It is not visible in practice; use one panel shadow and let the owner compare.

---

## 3. Focus and key handling

### 3.1 Today's workarounds and their causes

| Workaround | Where | Cause |
|---|---|---|
| `window.makeFirstResponder(host)` when the host is made | BWC:287, 303, 901 | SwiftUI focuses its field later. Making the hosting view first responder takes the keyboard from the page at once and gives SwiftUI's focus system a place in the responder chain |
| Focus loop: 20 tries, 25 ms apart | OV:207-212, 474-479 | The `TextField`'s `NSTextField` can't take focus until SwiftUI has laid it out in the window. **Side effect**: because the loop re-checks each time, it also takes focus back for up to 500 ms if anything steals it |
| Hidden button with `.keyboardShortcut` | OV:140-154 | `.onKeyPress(.delete)` on the field never fired for Option+Cmd+Delete (delete change's design D4). A key equivalent runs before the field editor |
| `NSEvent` key-down monitor in keyword mode | BWC:465-498 | The field editor consumes Delete before any SwiftUI handler, and SwiftUI offers no hook for "Delete in an empty field" |
| Tab returns handled | OV:104-107 | Otherwise Tab moves focus out of the only field |
| `findFocusRequest` counter | BWC:899, OV:480 | SwiftUI focus can only be set from inside the view, so the controller signals through the model |
| `SelfSizingHostingView` | BRV:13-51 | SwiftUI resizes content asynchronously and `NSHostingView` centres content in a stale frame, which made the field jump (design D18) |

All of these exist because the field is behind SwiftUI. An `NSTextField` the controller holds directly needs none of them.

### 3.2 How a key event flows in this window

`ClairNativeWindow` wraps Chromium's `CommandDispatcher` (NW:514-516, 668-680). The delegate's code is verified; the dispatcher's own internals are **checked** in `ui/base/cocoa/command_dispatcher.mm`.

1. **`NSApplication` offers a key-down with Cmd or Ctrl as a key equivalent first**, calling the window's `performKeyEquivalent:` (checked: the comment on `EventUsesPerformKeyEquivalent` in `chrome/browser/global_keyboard_shortcuts_mac.mm` says so). The window forwards to the dispatcher (NW:678-680).
2. **Option-modified key-downs are also treated as key equivalents**: `sendEvent:` calls `preSendEvent:` (NW:668-671), which runs `performKeyEquivalent:` for them before normal delivery (checked: it tests the Option flag alone). So Option+Delete and Option+arrows pass through step 3 too, and a key with both Option and Cmd that nothing handles passes through it twice: once from AppKit for Cmd, once from here.
3. **Inside `performKeyEquivalent:`**, in this order:
   1. `prePerformKeyEquivalent` (NW:279-308, verified): View › Hide Sidebar (Cmd+S) fires first. Then commands that are *reserved* run before anything else (NW:123-131). The reserved set (checked: `BrowserCommandController::IsReservedCommandOrKey`) is New Tab, New Window, New Incognito Window, New Isolated Window, Close Tab, Close Window, Reopen Closed Tab, next and previous tab, the two cycle-tab commands, and Quit; in full screen with the toolbar hidden only Quit and the full-screen command are reserved. Repeats of New Tab and New Window are dropped.
   2. The window's view hierarchy (`[super performKeyEquivalent:]`, NW:719-721). **Every view in the window is asked, whatever has focus.** This is where the hidden SwiftUI button catches Option+Cmd+Delete, and where an AppKit override would.
   3. `postPerformKeyEquivalent` (NW:310-328, verified): a main-menu command is passed to the main menu; a shortcut that isn't in a menu, such as Cmd+1…9, runs directly.
4. **In page full screen only**, `sendEvent:` gives every key-down and key-up to the exclusive-access manager first (NW:672-674, BW:2928-2938). Esc then leaves full screen before any field sees it.
5. **Otherwise the key goes to the first responder.** For a text field that is the window's shared field editor, an `NSTextView`. It runs the key through the input method and the key bindings, which produce either inserted text or a command selector. The command goes to the text field's delegate as `control(_:textView:doCommandBy:)`. Returning true consumes it.
6. **An Esc nobody consumed** reaches the window's `cancelOperation:` (NW:660-665), which counts it toward the double tap that leaves full screen. A field that returns true for `cancelOperation:` keeps its Esc from counting, which the spec requires (`openspec/specs/browser-window/spec.md:159`) and `NativeWindowTests.swift:537-546` checks.

What this means for a field in the window:

- Cmd+T and Cmd+W act even while typing. Cmd+T is how the bar toggles.
- Cmd+L, Cmd+F and Cmd+G are menu commands and run after the view hierarchy declined them.
- Cmd+A/C/V/X/Z are Edit menu items whose actions reach the field editor through the responder chain. Nothing to write.
- Cmd+Return and Option+Cmd+Delete match no Chromium command (checked: neither is in `chrome/browser/ui/cocoa/accelerators_cocoa.mm` or among the hidden shortcuts of `global_keyboard_shortcuts_mac.mm`), so a view's `performKeyEquivalent(with:)` can take them. The page's view claims a key equivalent only while it is first responder (`-[RenderWidgetHostViewCocoa performKeyEquivalent:]`), so it can't take them from the command bar.
- Plain keys, Return, Esc, Tab, arrows and Delete reach the field editor untouched.

### 3.3 How the existing AppKit fields get their keys

All four are `NSTextField` subclasses that are their own delegate and switch on the selector in `control(_:textView:doCommandBy:)`:

| Field | Handles | Where |
|---|---|---|
| `RenameField` | `insertNewline:`, `cancelOperation:`; keeps the edit on `controlTextDidEndEditing` | `native/ClairUI/RenameField.swift:99-116` |
| `NewSpaceNameField` | `insertNewline:`, `cancelOperation:`, `controlTextDidChange` | `native/ClairUI/NewSpaceForm.swift:449-492` |
| `SpaceNameField` | `insertNewline:`, `cancelOperation:`, `insertTab:` | `native/ClairUI/SpaceHeaderView.swift:665-709` |
| `IconPickerView`'s field | Those plus `deleteBackward:`, `deleteForward:`, `insertBacktab:` | `native/ClairUI/SpaceIconField.swift:216-234` |

- None uses an event monitor or overrides `keyDown`. Cmd shortcuts need no code.
- Focus: `FocusingField` (`RenameField.swift:9-18`) waits for `viewDidMoveToWindow`, then one main-actor hop, then `window.makeFirstResponder(self)`.
- Placement: `field.frame(forAlignmentRect:)`, which absorbs the field's 2 pt text inset (`NewSpaceForm.swift:152-157`, `SpaceHeaderView.swift:324-332`).
- `SpaceIconField.swift:205-212` records a trap: **setting `stringValue` on a field that is being edited ends the edit.** Change the text through `currentEditor()` instead.

---

## 4. Proposed AppKit design

### 4.1 Field class: `NSTextField` with a delegate

Use a plain `NSTextField` whose delegate (the panel view) implements `control(_:textView:doCommandBy:)` and `controlTextDidChange`.

Why:

- It is the control SwiftUI's `TextField` already wraps, so the caret, selection, placeholder and text rendering stay identical.
- It is the pattern of every other field in the window, and the runtime suite already types into those.
- Every key the bar cares about arrives as a command selector **after the input method had its chance** (see 4.3).
- `NSTextView` directly would mean rebuilding the placeholder, single-line behavior and the text-field accessibility role. It would only pay off for inline completion, which the engine deliberately has off.
- A custom field editor is only needed to see keys before the key bindings. Nothing here needs that.

Configuration, as the existing fields: `isBordered = false`, `drawsBackground = false`, `focusRingType = .none`, `cell.usesSingleLineMode = true`, `cell.isScrollable = true`, `lineBreakMode = .byClipping`. No target or action. Ignore `controlTextDidEndEditing`: the bar must not close when focus moves, and it fires when the view is removed.

### 4.2 Keys without the workarounds

Put the decisions in one function that takes the selector, the modifiers and whether the event is a repeat, so unit tests can call it without `NSApp.currentEvent`. In `doCommandBy`, read modifiers from `NSApp.currentEvent`, masked to Cmd, Option, Ctrl and Shift.

| Key | Arrives as | Do | Return |
|---|---|---|---|
| Up, Down (also Ctrl+P, Ctrl+N) | `moveUp:`, `moveDown:` | `moveSelection(by:)` | true |
| Tab | `insertTab:` | `acceptKeyword()`, then sync the field's text (4.4) | true, always |
| Shift+Tab | `insertBacktab:` | Nothing | true (see open question 1) |
| Return, Shift+Return, keypad Enter | `insertNewline:` | `submit(newTab: shift or command)`, unless a repeat | true, always |
| Option+Return, Ctrl+Return | `insertNewlineIgnoringFieldEditor:`, `insertLineBreak:` | Same as Return | true |
| Cmd+Return | `performKeyEquivalent(with:)` on the panel: key code 36 or 76 with Cmd, while the bar's field is being edited | `submit(newTab: true)` | true |
| Esc | `cancelOperation:` | `cancel()` | true |
| Option+Cmd+Delete | `performKeyEquivalent(with:)` on the panel: key code 51, modifiers exactly Option+Cmd | `deleteSelected()` | true, always, so the text is never edited |
| Delete | `deleteBackward:` | If the editor's string is empty, there is no marked text, the event is not a repeat and has no modifiers: `deleteBackwardInEmptyField()`, then sync the text | That call's result; false otherwise |
| Anything else | | | false |

Notes:

- The `performKeyEquivalent(with:)` override replaces the hidden button one for one: same place in the dispatcher's order (3.2 step 3.2), no hidden view. It is called for every key equivalent in the window, including Option+Delete and Option+arrows, so it must return false for everything but its two keys.
- Shift+Return mapping to `insertNewline:` is from memory; Cmd+Return arriving as a key equivalent is checked (3.2, step 1). Verify both in the running app.
- This removes `commandBarKeyMonitor`, `startCommandBarKeyMonitor`, `stopCommandBarKeyMonitor` and `leavesKeywordMode` (BWC:86-87, 292-297, 465-498, 1077).

### 4.3 Input methods (marked text)

While an input method is composing (Japanese, Chinese, Korean, dead keys), Return commits, Esc cancels, arrows and Tab move through candidates, and Delete edits the composition. Those keys belong to the input method.

- **`doCommandBy` gets this right by construction**: the input context consumes those keys and no command is sent. A key-down monitor or a `keyDown` override sees them first and would submit or close mid-composition. This is the main reason to route every key through `doCommandBy`.
- **Unverified** whether today's `.onKeyPress(.return)` submits while composing. If it does, the rewrite fixes it.
- `controlTextDidChange` fires during composition and `stringValue` includes the marked text. Keep querying on every change: that is what the SwiftUI binding does today (unverified) and what the omnibox does (from memory), and for kana input the uncommitted text is a meaningful query.
- **Never write to the field editor while `hasMarkedText()` is true.** The model → field sync must skip it, or it breaks the composition.
- Keep the `!hasMarkedText()` guard on the Delete case as a cheap safety.

### 4.4 Text sync between the field and the model

- Field → model: `controlTextDidChange` calls `model.setText(field.stringValue)`.
- Model → field happens in exactly two cases, Tab and Delete in keyword mode. **Write the model's text into the field synchronously, right after the model call, before returning from `doCommandBy`.** If it waits for the next observation turn, a fast typist (or XCUITest's `typeText("wiki\tArc")`) can type into the stale "wiki" and the next query is wrong.
- Write through the editor: `editor.string = text`, caret at the end; fall back to `stringValue` when there's no editor. A programmatic change does not fire `controlTextDidChange`, so there is no loop.
- The observation update may also compare and sync as a backstop, skipping marked text.

### 4.5 Focus

In `updateOverlays`, when the model changes:

1. Create the panel and assign `rootView.commandBarHost` (this adds it to the window synchronously, BRV:243-256).
2. `rootView.layoutSubtreeIfNeeded()`, so the field has its real frame.
3. `window.makeFirstResponder(panel.field)`, then `field.currentEditor()?.selectAll(nil)` so "all selected" no longer depends on a default.

No loop, no `FocusingField` hop.

**Keep this in `updateOverlays`; do not move it into `showCommandBar`.** `updateOverlays` runs one main-actor hop after the model changes (BWC:270-276), and that ordering is load-bearing: the engine calls `activeTabChanged` (BW:3398), which can open the command bar (BWC:736-741), and only afterwards gives the page focus with `RestoreFocus()` (BW:3417-3421). A synchronous focus inside `showCommandBar` would lose to it.

**Risk:** the old loop also re-took focus for 500 ms. If anything steals focus asynchronously after opening, it was hidden until now. See 7.1 for what to check and how to fix it.

Find: the same three steps when the view is made. For a focus request while open, the controller calls a method on the view. If the field is already being edited, do nothing (today's `isFocused = true` is a no-op then, and re-making it first responder would reselect the text mid-typing). `findFocusRequest` goes.

### 4.6 Rows: five plain views

Plain `NSView` subclasses, a fixed pool of five, shown and hidden by index. Not `NSTableView`: there are at most five rows, no scrolling, no reuse and no drag, and a table brings its own selection drawing, first-responder and key-loop behavior that would compete with the field.

- **Layout**: frames set by hand in `layout()` from the numbers in 2.3. Flipped coordinates, so the field row stays at y = 0 whatever the frame height. This fits the window's "no Auto Layout" constraint and nothing here needs more. Do not use `NSStackView` or anchors: either adds constraints and turns Auto Layout on for the whole window.
- **Hover**: one `HoverTracker` per row view (`native/ClairUI/HoverTracker.swift`), as `TabListRowBox` wires it (`native/ClairUI/TabListCell.swift:162-215`). Hover state lives in the row view, apart from the model's selection. Because the pool is indexed, the row under a resting pointer stays hovered when results change (see open question 3).
- **Click**: `mouseDown` starts tracking; `mouseUp` inside the row calls `model.select(index)` then `model.submit()`. Plain overrides are enough. Rows refuse first responder, so a click never takes focus from the field.
- **×**: a subview, hidden unless the row is hovered and deletable. Being a subview it takes its own click, so the row isn't chosen.
- **Text**: the title and domain are one attributed string truncated in the middle. `TextLabel` only truncates plain text at the tail, so this needs a small drawing view (Core Text's `CTLineCreateTruncatedLine` with `.middle`, or string drawing with a `.byTruncatingMiddle` paragraph style).
- **Fill**: a layer with radius 8, color set without implicit animation.
- **The panel and both overlays** need `mouseDownCanMoveWindow = false` and a `mouseDown` that does nothing. A plain non-opaque `NSView` lets a press drag the window, and the find bar sits inside the title bar's height. The spec requires the find field to take that press (`openspec/specs/browser-window/spec.md:375-379`).

**Buttons** (the ×, and find's three): `IconButtonView` (`native/ClairUI/IconButtonView.swift`) gives the tooltip, press dimming and accessibility label, but differs from today in ways that matter:

- its hover background is the label color at 8%, fading over 0.15 s (lines 24-26, 180-193); the × needs 6% / 7% and no fade, and find's buttons have none (`hasHoverBackground = false` handles that one);
- its glyph defaults to secondary grey; set `foreground`;
- **it accepts first responder under Full Keyboard Access** (lines 278-280); today these buttons are `focusable(false)`;
- it is always an accessibility element (line 295); the × must not be one (section 5).

Either subclass it for these, or write a small private button in the new file. I'd write the small button for the ×, and use `IconButtonView` subclasses for find's three: changing the shared class risks colliding with the toolbar's rewrite.

### 4.7 Sizing and telling the root view

Replace `fittingSize` with sizes the views state themselves:

- The panel exposes `preferredHeight`, computed from the number of rows **it currently shows**: 64, or 77 + 50n.
- When its update changes that count, it sets `needsLayout` on itself and on its superview. Both layouts then run in the same pass, before the next draw, so the frame and the content never disagree on screen.
- `layoutOverlays` (BRV:604-615) reads `preferredHeight` in place of `fittingSize.height`.
- The find bar exposes `preferredSize` (height 36, width from 2.4 using the current result text) and flags its superview the same way when the width changes. When the pane is narrower, shrink the 180 pt field first.
- Move `width`, `fieldHeight`, `rowHeight` and `top(inWindowHeight:)` (OV:39-47) onto the new panel type or `Metrics`; BRV:606 and 613 use them.

`SelfSizingHostingView` itself stays: the notice and the link status still use it (BWC:163, 369-376).

### 4.8 State to views

Use `ViewObservation` (`native/ClairUI/ViewObservation.swift`): the panel's `update()` reads `suggestions`, `selection`, `keywordName`, `fieldIcon` and `offeredKeywordName`, and it re-runs once per run-loop turn after any of them changes, only while the view is in a window.

It is the right tool here: the model is already `@Observable`, the updates are coalesced, and one extra turn before a redraw is not visible. Its one weakness is that same turn of delay, which is why the text sync after Tab and Delete must be synchronous (4.4).

The find bar's field is its own source of truth, as today's `@State` is. It reads `model.find` only for the result text. On creation with non-empty text it must call `actions.find(text, forward: true)` once, to keep today's behavior (1.8; open question 4).

### 4.9 What gets deleted

- OV: `CommandBarView`, `SuggestionRow`, `KeyHint`, `DeleteSuggestionButton`, `FindFieldView` (lines 21-22's doc comment, 31-484).
- BWC: the key monitor and its four call sites (86-87, 292-297, 465-498, 1077); the `NSHostingView` casts and constructions at 282-287 and 301-303.
- `BrowserWindowModel.findFocusRequest` (`native/ClairUI/BrowserWindowModel.swift:296-297`) and BWC:899.
- BRV: only the `fittingSize` reads for these two views.

Move `SuggestionRow.symbol`, `.domain` and `.accessibilityText` (OV:230-271) to a plain helper first: two unit tests use them (section 6).

---

## 5. Accessibility

XCUITest finds everything by identifier with `descendants(matching: .any)`, so roles don't affect the suite. `.label` reads the accessibility label (set with `setAccessibilityLabel`, as tab rows do, `native/ClairUI/TabListCells.swift:189`). For an AppKit static text the string is the **value**, not the label.

| Element | Today | In AppKit |
|---|---|---|
| `clair.commandBar` | Container with its children (OV:213-214) | `ElementView(.group, identifier:)` as the panel |
| `clair.commandBarField` | Text field | `setAccessibilityIdentifier` on the `NSTextField`, as `clair.renameField` does |
| `clair.commandBarEngineIcon` | Image, only when the engine icon shows (OV:60) | Identifier on the icon view while it shows the engine's icon |
| `clair.commandBarKeyword` | Text (OV:72) | A static-text element with the name as its value |
| Hint | One combined element reading "Search <engine>, Tab" (OV:131) | One `ElementView` with that label; children hidden |
| `clair.suggestion` | One element per row, children ignored; label = `accessibilityText`; selected trait; custom action "Delete Suggestion" when deletable (OV:323-339) | A non-group `ElementView` (its `accessibilityChildren()` is empty), `setAccessibilityLabel`, `setAccessibilitySelected`, `onAccessibilityPress` = select and submit, and `setAccessibilityCustomActions([NSAccessibilityCustomAction(name:handler:)])` when deletable |
| The × | Not an element; the row offers the action | Keep it out of the tree, and make sure an accessibility hit test on it returns the row |
| `clair.find` | Container (OV:481-482) | `ElementView(.group, …)` |
| `clair.findField` | Text field | Identifier on the `NSTextField` |
| `clair.findResult` | Static text | Static-text element with the text as its value (`native/ClairUI/SidebarTopView.swift:173-187` is the pattern) |
| Find's buttons | Buttons labelled "Previous match", "Next match", "Close"; the first two disabled when empty | `IconButtonView.help` is both tooltip and label; `isEnabled` drives the enabled state |

What the suite depends on:

- **The row label's exact format.** `accessibilityText` joins the title, the domain, "Switch to Tab" and "Bookmark" with ", ". Tests match `BEGINSWITH` a title, `CONTAINS 'Switch to Tab'`, and `NOT (label CONTAINS ', ')` for a plain search row (`SearchTests.swift:63-67`, `NativeWindowTests.swift:1005, 1029`, `BookmarksTests.swift:310-314`, `ImportTests.swift:369-373`).
- **The row's frame is the full 50 pt row** starting at its leading edge. `testRowsShowFavicons` screenshots the row and looks for the favicon in its first 40 pt (`NativeWindowTests.swift:1018-1034`).
- **`row.click()`** clicks the centre of that frame; the row view must take the click there.
- **`typeText` goes to whatever has keyboard focus.** It works on the existing AppKit fields because they are first responder by the time the element exists. `TabAutoCloseTests.swift:149-153` waits for `exists && isHittable` and then types at the app, not the element, so focus must already be in the field.

---

## 6. Tests

### 6.1 Unit tests (`native/ClairUITests`)

Unaffected, because they test the model or the controller's state:

- `SidebarLogicTests.swift:150-336` (`CommandBarTests`) and 338 onwards (`CommandBarDeletionTests`).
- `WindowContentTests.swift:43-50`, `SplitTests.swift:98-103, 343-348`, `SpacesTests.swift:407-410`, `SharedTabsTests.swift:156-164`.

Will break:

- `BookmarkDialogTests.swift:247-266` (`SuggestionSymbolTests`) builds the SwiftUI `SuggestionRow` to read `.symbol` and `.accessibilityText`. Point it at the helper from 4.9.

Depend on names:

- `SidebarFooterTests.swift:373-411` reads `rootView.commandBarHost` and expects a hit on the page to be a `ClickCatcherView`. Fine if the property keeps its name and the scrim is untouched.

Worth adding. Unit-test windows are plain `NSWindow`s, so they exercise the field editor but not Chromium's dispatcher. Patterns to copy: `SpacesTests.swift:238-241` calls `control(_:textView:doCommandBy:)` directly; `SpacesTests.swift:466-479` sends a real key event to a window; `ClairDialogTests.swift:340-347` checks the first responder.

1. After `controller.showCommandBar` and a settle, the window's first responder is the field editor of `clair.commandBarField`, with the URL selected in `.currentTab` mode.
2. The key function: `moveDown:` moves the selection; `insertTab:` enters keyword mode **and the field reads the rest of the text at once**; `insertTab:` with no keyword changes nothing and still returns true; `deleteBackward:` in an empty keyword-mode field leaves it and the field reads the keyword; with text, with a repeat, or with marked text it returns false; `cancelOperation:` closes; `insertNewline:` opens in the right disposition for each mode and with Shift.
3. `performKeyEquivalent` with Option+Cmd+Delete returns true whether or not the row can be deleted, and leaves the text alone; Cmd+Return submits to a new tab; Option+Delete returns false.
4. `preferredHeight` for 0 to 5 rows; and through the controller, the panel's `frame.minY` is unchanged and its height follows after suggestions are posted and the root is laid out (design D18's regression).
5. A row click submits that row; hover leaves `model.selection` alone; the × is visible only on a hovered deletable row, and clicking it deletes without closing.
6. Accessibility: the row's identifier, label, selected state and the count of custom actions.
7. Find: text changes call `find(_:forward: true)`; Return and Shift+Return; Esc closes; opening with text selects it and searches once; a second `showFind` refocuses after focus moved away and doesn't reselect while editing; previous and next are disabled when empty; the width grows with a long result.

### 6.2 Runtime tests (`tests/runtime/ClairRuntimeTests`)

None must break if the identifiers and labels hold. The ones that exercise the rewrite, and what each stresses:

| Test | Stress |
|---|---|
| `NativeWindowTests.swift:962-1034` (`CommandBarTests`) | Typing right after the field exists; Cmd+A in the field; Return; a row click; a row screenshot |
| `NativeWindowTests.swift:537-546` | Esc closes the bar in full screen and must not count as a tap: `cancelOperation:` must return true |
| `SearchTests.swift` | Cmd+L, Cmd+A, typing, a suggestion's label and click |
| `TabAutoCloseTests.swift:146-153` | App-level typing into a new incognito window's bar: focus timing |
| `RestoreTests.swift:343, 395, 438`, `SharedTabsTests.swift:219`, `DialogTests.swift:81-85` | The bar appears, or doesn't, in new and other windows; Esc closes only the bar |
| `SpacesTests.swift:158-172` | Sidebar clicks through the open bar |
| `BookmarksTests.swift:303-314`, `ImportTests.swift:365-375`, `FoldersTests.swift:364-368` | Labels; Esc |

**Not covered by any runtime test** (verified by search): find altogether, keyword mode, Option+Cmd+Delete, the ×, Shift/Cmd+Return, hover, the scrim on the page, input methods. Check these by hand with `tests/probe/`, in Light and Dark Mode and in an incognito window.

---

## 7. Traps and open questions

### 7.1 Traps

1. **Focus stolen after opening.** See 4.5. Check by hand: Cmd+N then type at once; switch to an empty Space; File > New Tab in a split; close a still's tab; open a link from another app into a new window. If the page ends up with the keyboard, fix the order (for example, open the bar from a posted task, as `OpenCommandBarWhenShown` does at BW:2091-2100) and don't bring back a retry loop.
2. **Setting `stringValue` while editing ends the edit** (`SpaceIconField.swift:205-212`). Go through `currentEditor()`.
3. **Re-making an editing field first responder** ends the edit and selects all. Guard on `currentEditor() == nil`.
4. **The field's frame changes while it is being edited** when the chip or the hint appears. AppKit should move the editor with it (from memory); verify by entering keyword mode and watching the caret.
5. **`NSColor(white:)` is not sRGB** (section 2).
6. **`fittingSize` on a plain view returns zero.** `layoutOverlays`' `fit()` helper (BRV:560-564) must not be used for the new views.
7. **`performKeyEquivalent(with:)` sees every key equivalent in the window**, including Option-modified typing keys. Return false for all but the two it owns. Mask modifiers with `.deviceIndependentFlagsMask`; arrows and keypad Enter carry extra flags.
8. **The view is removed while its field is first responder.** AppKit moves first responder to the window and sends `controlTextDidEndEditing`. Don't act on it. The model's `isClosed` guards make late calls harmless.
9. **Localization gate.** Keep each lookup's key and comment as it is so the catalog doesn't churn ("Search %@" is the hint's key). An AppKit assignment of a literal with letters to `stringValue`, `placeholderString`, `toolTip` or `title` fails `scripts/check-localization.sh`. "Tab" and "esc" are passed as values today and aren't looked up.
10. **Appearance.** Layer colors must be re-resolved in `viewDidChangeEffectiveAppearance` with `performAsCurrentDrawingAppearance`, as `TabListCell.swift:284-302` does. Incognito windows are always dark.
11. **System text features.** `NSTextField` may offer text replacement or inline predictions in a URL field. SwiftUI's field is the same control, so this is probably unchanged, but compare.
12. **Docs.** `docs/native-window.md:37` and the project `CLAUDE.md` list the command bar and find as still SwiftUI.

### 7.2 Open questions

For the owner:

1. **Shift+Tab** in the command bar: today it probably moves focus out and leaves the bar open without the keyboard. I propose swallowing it, like Tab. OK?
2. **Cmd+F while the command bar is open** opens find and moves the keyboard there, with the bar still showing. Keep as is?
3. **Hover after results change.** With indexed row views, the row under a resting pointer stays grey and shows its × at once. Today it probably waits for the pointer to move. I think the new behavior is better; say if Arc's differs.
4. **Find re-runs the previous term on opening** (1.8). It looks like an accident of the SwiftUI code. Keep it, or open without searching as Chrome does?
5. **Cmd+F while find is open and the page has the keyboard.** From memory, Chromium asks for focus through `SetFocusAndSelection()`, which Clair leaves empty (BW:421), so the field may not refocus today. Fixing that is an engine change and outside this rewrite; want it filed? **Checked, and wrong:** Chromium calls `Show` before `SetFocusAndSelection()` every time, `Show` reaches `showFind(text:)`, and on `main` the field takes the keyboard with its text selected (1.8; `design.md` D14).
6. **Arrows with modifiers, Option+Return, Ctrl+Return** (1.4): I propose plain Up/Down move the selection, modified arrows edit text, and every Return variant submits.
7. **Tab in the find field**: default key-view behavior, or swallow?

For the implementer to settle by measuring:

8. The divider's thickness and color, and so the panel's height (2.1).
9. Whether today's `.onKeyPress(.return)` submits during input-method composition (4.3), to know whether the rewrite changes behavior there.
10. Whether to keep the property names `commandBarHost` and `findHost` (two tests read the first) once they no longer hold hosting views.
