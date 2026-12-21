# Design

## Context

See `proposal.md` for the motivation. Three facts about the code shape the approach:

- **The Space keys are ClairUI's.** `SpacesMenu` gives each of the first nine Spaces' menu items the key equivalent Ctrl+number, and `SpacesLogic.switcherItems` hard-codes `⌃` for the tooltip.
- **The tab keys are Chromium's.** `GetShortcutsNotPresentInMainMenu()` in `chrome/browser/global_keyboard_shortcuts_mac.mm` lists Cmd+1 to Cmd+8 as `IDC_SELECT_TAB_0` to `IDC_SELECT_TAB_7` and Cmd+9 as `IDC_SELECT_LAST_TAB`, each for the main digits and the number pad. The table is built once and cached, as hidden `NSMenuItem`s, and `CommandForKeyEvent` walks it before AppKit offers the event to ClairUI's menus. `space-shortcuts.patch` already edits this table for that reason.
- **The page gets most keys first.** `ClairCommandDispatcherDelegate`'s `prePerformKeyEquivalent` in `clair_native_window.mm` runs a command before the page only when Chromium reserves it, as it does Cmd+T. Everything else, the tabs' numbers and ClairUI's own menu items among them, goes to the page, and comes back to the menus only if the page leaves it. That is why a site that uses Ctrl with a number keeps it from the Spaces menu today. The one exception is Hide Sidebar, which the same method finds in the main menu by `kClairHideSidebarTag` from `ClairHost.h` and runs first.
- **The reorder drag moves one item's drawing.** `SpaceSwitcherView.drag` sets the dragged item's `dragOffset`, which moves its layers and not its view, and the drop asks `SpacesLogic.dragTarget(from:translation:centers:)` for the slot. Nothing moves the other items until the Spaces change.
- **Preferences already reach open windows.** `BrowserWindowController` observes `UserDefaults.didChangeNotification` for `ToolbarPreference`, and the engine reads `ClairCloseUnpinnedTabsAfterHours` straight from `NSUserDefaults`.

## Goals / Non-Goals

**Goals:**

- One preference that both ClairUI and the engine read, applied live.
- A patch small enough to rebase easily.
- Wording that translates without depending on English word order.
- Code shaped so that customizable shortcuts could replace it later without a data migration problem.

**Non-Goals:**

- Customizable shortcuts in general: no recorder, no conflict detection, no shortcut map.
- Changing Next and Previous Space, Next and Previous Tab, or Ctrl+Tab.
- Changing what the tab numbers select: 9 stays the last row.

## Decisions

### D1. One preferences key with two string values

`ClairSpaceShortcutModifier` in `UserDefaults` holds `"control"` or `"command"`. A missing value, or any other value, means `"control"`, in ClairUI and in the engine alike. A `SpaceShortcutPreference` type in ClairUI owns the key, the choices and the wording, as `TabAutoClosePreference` does for its row.

A string was chosen over a Boolean such as `ClairSpacesUseCommand` because it names what is stored. A later shortcuts format can then import it without guessing what `true` meant.

### D2. The patch lists the tab digits under both modifiers and filters at lookup

A new patch, `space-shortcut-modifier.patch`, makes two edits to `global_keyboard_shortcuts_mac.mm`:

1. It adds the eighteen digit rows again with Ctrl in place of Cmd.
2. In `CommandForKeyEvent`'s walk of the hidden items, it skips an item whose command is `IDC_SELECT_TAB_0` to `IDC_SELECT_TAB_7` or `IDC_SELECT_LAST_TAB` when the item's modifier is the one Spaces use.

The answer to "which modifier do Spaces use" is a small function in the patch itself, which reads the key from `NSUserDefaults` each time. It isn't an overlay file: the shortcut table is compiled into `//chrome/browser`'s own sources, which Clair's overlay target depends on, so the table can't include a file of that target. The read is cached by the system and happens once per key press that carries a modifier, so it costs nothing that matters.

A skipped event carries on to AppKit, which finds the Spaces menu item with that key equivalent. That is how Cmd+number reaches a Space.

Alternatives considered:

- **Rebuild the cached table when the preference changes.** The table and its menu items are `NoDestructor` statics that Chromium leaks on purpose; making them mutable is a larger patch in the same file and conflicts more easily.
- **Handle the tab digits in ClairUI and drop them from Chromium's table.** That duplicates what `ExecuteTabCommand` already does through Chromium's command path, which `CLAUDE.md` rules out.
- **Read the preference once at launch.** Simpler, but the spec asks for a live change, and the toolbar and auto-close preferences already apply live.

This keeps its own patch file rather than growing `space-shortcuts.patch`, so each stays focused.

### D3. ClairUI asks one place for a Space's keys

`SpacesLogic` gets one function that answers the keys for the Space at an index, given the modifier: the symbol and digit for the tooltip, and the key equivalent and modifier mask for the menu. `SpacesMenu.rebuild()` and `switcherItems` both call it, and neither names `⌃` or `.control` any more.

This is the seam for customizable shortcuts later: that work would change the function's body, not its callers.

### D4. The window model carries the modifier

`BrowserWindowController` reads the preference into the model in the same `UserDefaults.didChangeNotification` observer that refreshes the toolbar preference, setting it only when it differs. The footer reads it in its layout pass when it builds the switcher's items, so the tooltip follows through observation with nothing telling it.

`SpacesMenu` rebuilds on the same notification. It already rebuilds in `menuNeedsUpdate`, but a key equivalent has to be right before the menu is ever opened.

### D5. The row is a picker with a subtitle

The row sits in a `Section` of its own in `GeneralSettingsView`, between the first and the auto-close picker's, so it shows as a separate card. It is a `Picker` with the `.menu` style whose label is a `VStack` of the title and the subtitle, in the fonts and colours the default browser row uses for its title and subtitle. Its accessibility identifier is `clair.spaceShortcutPicker`.

An info button with a popover was considered and dropped: Settings has none, a subtitle is always visible, and VoiceOver reads it with the row.

### D6. Four strings, none joined from pieces

| String | Lookup |
|---|---|
| Label | `Shortcut for Spaces` |
| Ctrl choice | `⌃1, ⌃2, ⌃3…` |
| Cmd choice | `⌘1, ⌘2, ⌘3…` |
| Subtitle | `Tabs use %@` |

The subtitle ends without a full stop, since the choice it interpolates ends in an ellipsis. The subtitle is one lookup that interpolates the other choice's localized title, so a language places the keys where its grammar wants them. The choices are lookups too, although they hold no words: list separators and the ellipsis differ between languages. Each gets a translators' comment saying the symbols are key caps and must stay.

The label is a noun phrase, not "Switch Spaces with", because a label that needs the menu's value after it to finish the sentence only works in languages with English's word order.

### D7. The number keys run before the page

**Spaces.** `ClairHost.h` gets a second tag, `kClairSpaceItemTag`, which `SpacesMenu` puts on every Space's item; only the first nine have a key equivalent. In `prePerformKeyEquivalent`, after the Hide Sidebar check, the delegate looks in the main menu for an item with that tag whose key equivalent fires for the event, asks the item's target whether it's enabled, since an item's own state is only as fresh as its menu's last showing, sends its action and answers handled. The page then never sees the key.

The existing keyboard-lock check stays ahead of it, so a page that holds the keyboard lock in full screen still gets every key. An event that matches no enabled item carries on as before, which is how a number past the last Space, and any number in a window without Spaces, still reaches the page.

The engine doesn't work out the modifier for this: it reads it off the menu item, which ClairUI keeps current (D4). The tag is one value for all nine items, since the item's action already knows its Space.

**Tabs.** `ExecuteCommand` in `clair_native_window.mm` lets only Chromium's reserved commands through when it is called before the first responder. It gains one exception: `IDC_SELECT_TAB_0` to `IDC_SELECT_TAB_7` when the shown Space has a row at that index, and `IDC_SELECT_LAST_TAB` when it has any row. `ClairBrowserWindow` answers that from the same list of rows `ExecuteTabCommand` builds, through one small method, so the two can't disagree. A number past the last row isn't let through, so it reaches the page.

The exception is in the overlay and not in Chromium's `IsReservedCommandOrKey`, which would need another patch and would also reserve the keys in Chromium's own windows, which Clair doesn't show.

Alternatives considered:

- **Mark the Spaces' keys as reserved in Chromium.** `IsReservedCommandOrKey` reserves Chromium commands, and showing a Space isn't one; adding a command for it needs a larger patch for what the overlay can already do.
- **Catch the key in ClairUI with an event monitor.** That is a second key path beside `CommandDispatcher`, and it would run even under the keyboard lock.

### D8. The items a drag has passed take a drawing offset too

On each drag step, `SpaceSwitcherView.drag` asks `SpacesLogic.dragTarget` for the slot the item would land in, from the items' resting centres, which is what the drop already asks. Every item between the dragged item's own slot and that slot gets a `dragOffset` of the dragged item's width, toward the slot it left; every other item gets none. A new function in `SpacesLogic` answers these offsets from the widths, the dragged index and the target, so the rule is tested without a view.

The offset is the dragged item's width, not a fixed pitch, because a compact strip has one wide item among narrow ones.

It reuses `dragOffset`, so no view moves and no constraint changes during the press: taking a view out of its place loses the press, as the code's comment on the dragged item says. A passed item's offset changes over `SpaceSwitcherView.motion`, eased as the switcher's other changes, and at once when `reducesMotion` answers true. The dragged item's own offset still follows the pointer without animation.

**The drop.** The drop asks for the new order at once and leaves every item drawn where the drag left it. When the new Spaces arrive and the strip is laid out, each item that made room is laid out where it was already drawn, so its offset goes without a move, or, if its slide was still under way, it finishes the slide from where it shows. The dropped item's offset is set to where it was let go and animates to zero, into the gap. A move that changes nothing puts every item back after a second.

**Esc.** Every offset animates back to zero.

Alternatives considered:

- **Reorder the stack view's arranged subviews during the drag.** It makes room without offsets, but it moves the dragged view under the press, and the model's order would disagree with the strip's until the drop.
- **Move the Space in the model on each step.** Every window's switcher and the Spaces menu would follow a drag that Esc may still cancel, and each step would be written to disk.

Arc's drag wasn't measured for this change: the slides take the switcher's own motion, and an item is passed once the dragged one is nearer its slot than any other, which is the rule the drop already used.

## Risks / Trade-offs

- **A site can no longer use Ctrl or Cmd with a number.** With D7 a page gets neither, for as many Spaces and rows as there are; Chrome and Arc let a page take Cmd with a number. → Intended: the author asked that Clair's shortcuts always win. A page still gets a number that has nothing to act on, and every key under the keyboard lock.
- **A strip that scrolls.** With more Spaces than fit, the drag still works only among the items in sight and doesn't scroll the strip, as `match-arc-space-indicators` left it. → Unchanged; the offsets apply to the items in sight.
- **`ClairHost.h` changes.** → The new tag is additive, and the header is already an engine input, so it only changes the engine key, which the patch does anyway.
- **`GetDefaultMacAcceleratorForCommandId` returns the first row for a command.** With the Ctrl rows added after the Cmd rows it still answers Cmd for a select-tab command, whatever the preference. → Clair shows these accelerators nowhere, so the Ctrl rows go after the Cmd rows and the function is left alone.
- **Number pad digits for Spaces.** Chromium lists the number pad's key codes separately for tabs, while a Spaces menu item has one key equivalent, as today with Ctrl. → Not specified and not tested; the number pad behaves for Spaces as AppKit matches it.
- **The patch can conflict on an engine update.** → It touches one function and adds rows beside the ones `space-shortcuts.patch` already sits next to; the cost is accepted.
- **Two readers of one key can disagree on a bad value.** → Both treat anything but `"command"` as Ctrl, and a unit test and an engine comment pin that rule.

## Migration Plan

None. A profile with no stored value behaves as today. Rolling back to a build without the setting ignores the key.
