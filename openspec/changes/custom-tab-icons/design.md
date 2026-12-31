# Design

## Context

See `proposal.md` for the motivation and `specs/` for the behavior.

- **A custom name is the model.** A pin's is in its record in `clair.pins` (`ClairPinStore`). A Today tab's is in its `SpaceTag` (`ClairSpaceTabs`) and in the session's `clair_name` tag. Binding a tab to a pin moves the name into the record, and unbinding moves it back.
- **A pin already has an "icon"**, the page's favicon kept as a PNG in `Clair Pin Icons`, which `ClairPinStore::SetIcon` writes. The custom one is a different thing beside it.
- **Spaces already pick an emoji.** `IconPickerView` opens macOS's picker over an invisible field and keeps one emoji (`SpaceIcon.edit(for:)`).
- **Icons travel as `NSImage?`** in `ClairUI`: `PinsLogic.icon(of:tab:)` and `rowIcon(of:tab:)`, and `tab.favicon` read directly in about ten places. `FaviconDrawing` rounds their corners and recolors a black or white glyph.
- **Tabs are copied in three places:** `ClairBrowserWindow::DuplicateTab`, `ClairSplits::CopyOfPin` for a pin whose page isn't open, and `BrowserWindowController.duplicate(pin:)`, which opens such a pin's URL as any new tab. The menu bar has no Chromium Tab menu, so nothing else duplicates a tab.

## Goals / Non-Goals

**Goals:**

- One path for the name and the icon, so that no move or copy can carry one and lose the other.
- A saved format that sync can send as it is (ADR 008).

**Non-Goals:**

- A stored form for anything but an emoji. A glyph set would add its own key.
- Changing how favicons are fetched, kept or drawn.

## Decisions

### 1. The custom icon is a string beside the name

`Pin` gains `custom_icon`, stored as `"icon"` in the pin's record and left out when empty; `SpaceTag` gains the same, saved in the session tag `clair_icon`. Both hold the emoji itself, as a Space's record does, cleaned by the same rule: trimmed, and dropped whole over 64 bytes, since a cut emoji is a different one. `CleanIcon` becomes a static function of `ClairSpaceStore` so that the three share it.

- *Rejected: drawing the emoji into the pin's PNG.* It would lose the favicon that Remove Icon brings back, the next page load would overwrite it, and ADR 008 leaves the PNGs out of sync.
- *Rejected: keeping it in `ClairUI`'s user defaults by tab.* Tab IDs don't outlast a launch.

The favicon is still kept up to date under a custom icon, so removing it shows the page's current one.

### 2. The contract gives the emoji, not a picture

`ClairTab` and `ClairPin` gain `customIcon`, a nullable string, and the host gains `setIcon(_:forTab:)` and `setIcon(_:forPin:)`, worded as the calls for a name. A bound tab's is its pin's. `favicon` and `icon` keep their meaning, so history, bookmarks and the command bar need no change.

- *Rejected: the engine returning the emoji drawn as `favicon`.* `ClairUI` couldn't tell it from a favicon, and would round its corners and recolor ⚫️.

### 3. The name and the icon move together in the engine

The functions that take a tab's name to carry it (`NewPin`, `Create`, `SetRestoredPinTag`, `OpenTabInSpace`, and the binding and unbinding code) take a small struct, `TabLook { name, icon }`, in its place, and `Pin` and `SpaceTag` hold one. It is in `clair_pin_store.h`: a file of its own would need a line in a Chromium patch. A path that is missed then fails to compile instead of dropping the icon. It covers pinning, unpinning, pinning a split, a tab reopened in another profile, a tab whose contents Chromium replaced, and session restore. `ClairPinStore::DuplicateFolder` and Restore Last Closed Tab copy whole records, and need nothing.

### 4. Every copy is made in the engine, which gives it the look

`DuplicateTab` and `CopyOfPin` set the source's `TabLook` on the copy, so each caller gets it: Duplicate, a duplicated split, and the copies splits take. `MakeDuplicate` takes the split's name and sets it once the split exists.

`BrowserWindowController.duplicate(pin:)` stops opening a closed pin's URL itself. It calls `openCopy(ofPin:)`, which splits use already, and activates the tab it returns.

- *Rejected: `ClairUI` setting the name and icon after each copy.* `duplicateTab:` and the split calls return no tab, and the row would show for a moment without them.

### 5. `ClairUI` carries a `TabIcon`

`enum TabIcon { case favicon(NSImage), emoji(String) }` replaces `NSImage?` as what `PinsLogic.icon` and `rowIcon` return and what the rows, tiles, chips, cards and drags hold. One new function, `PinsLogic.icon(of: tab)`, replaces the direct reads of `tab.favicon` in every place the `tab-icons` spec lists. `PageIconView.Icon` gains `.emoji`, drawn as text, centred at the favicon's size, without `FaviconDrawing`.

What needs an image (a menu item, `IconColor`'s main colour, a drag's picture) takes `EmojiImage.image(of:size:)`, cached by emoji and size, since `IconColor` caches by image identity. A menu's image is never a template.

`PinsLogic.rowIcon` returns the custom icon first, so a pinned tab away from its pinned URL shows it, and Back to Pinned URL's hover shows the same one.

### 6. The picker is the Space's, over the row's icon

`Change Icon…` sets `model.iconEdit`, a tab or a pin, as `model.renaming` holds a rename. The row or tile it names puts an `IconPickerView` over its `PageIconView`, with the header's dashed square, and begins picking. `IconPickerView` takes its accessibility label from its owner instead of always reading "Space Icon", and `SpaceIcon` becomes `EmojiIcon`, as it is no longer only a Space's. `TabIconPicker` holds it with the square, and leaves the row or tile to draw the icon.

- `iconEdit` and `renaming` clear each other, and `iconEdit` joins `sidebarHold`'s `.editing`.
- A chosen emoji comes back through the model as a changed tab or pin, which updates the row in place. The picker view must survive that update, and be cancelled when its cell is reused for another row.
- The end of an edit goes through `returnKeyboardToPage()`, as a rename's does.

- *Rejected: a dialog for favorites, as Rename… has.* The dialog is there because a tile has no title to edit in place. It does have its icon.

## Risks / Trade-offs

- [A row's cell is reloaded or reused while the picker is open, which would end the edit or give the emoji to another tab] → The edit is keyed by the tab's or pin's ID, not by the row, and a unit test changes the list during an edit.
- [An older Clair opens data saved by a newer one] → It ignores the unknown key and drops it at its next save, so custom icons are lost and nothing else is.
- [`TabIcon` touches many views at once] → The change is mechanical and the compiler finds each place. The places that read `tab.favicon` directly aren't found that way, so a task lists them by search.
- [`openCopy(ofPin:)` opens its tab in the background, so activating it is a second step] → Splits already do both. The new tab stays at the top of Today, as the spec asks.
- [The runtime suite can't pick from macOS's emoji picker, which runs in another process] → Unit tests cover the picker, as for Spaces. The runtime test writes the icon into the saved data and checks what the engine does with it.

## Migration Plan

Nothing is converted: the keys are optional, and data without them reads as no custom icon. `ClairHost.h` and the overlay change together, so the branch needs its engine build before `ClairUI` can be tried against it. Going back is reverting the pull request.
