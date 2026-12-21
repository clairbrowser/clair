# Design

## Context

See `proposal.md` for the motivation. Three facts about the code shape the approach:

- **The Space keys are ClairUI's.** `SpacesMenu` gives each of the first nine Spaces' menu items the key equivalent Ctrl+number, and `SpacesLogic.switcherItems` hard-codes `⌃` for the tooltip.
- **The tab keys are Chromium's.** `GetShortcutsNotPresentInMainMenu()` in `chrome/browser/global_keyboard_shortcuts_mac.mm` lists Cmd+1 to Cmd+8 as `IDC_SELECT_TAB_0` to `IDC_SELECT_TAB_7` and Cmd+9 as `IDC_SELECT_LAST_TAB`, each for the main digits and the number pad. The table is built once and cached, as hidden `NSMenuItem`s, and `CommandForKeyEvent` walks it before AppKit offers the event to ClairUI's menus. `space-shortcuts.patch` already edits this table for that reason.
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

The answer to "which modifier do Spaces use" comes from a new overlay file, `engine/overlay/chrome/browser/clair/clair_space_shortcut.{h,mm}`, which reads the key from `NSUserDefaults` each time. The read is cached by the system and happens once per key press that carries a modifier, so it costs nothing that matters.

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

## Risks / Trade-offs

- **Ctrl+number no longer reaches pages when Cmd is chosen for Spaces.** Chromium's table takes a listed key before the page sees it, as it does for Cmd+number today. → Accepted: the user chose it, and few sites use Ctrl+number on macOS.
- **`GetDefaultMacAcceleratorForCommandId` returns the first row for a command.** With the Ctrl rows added after the Cmd rows it still answers Cmd for a select-tab command, whatever the preference. → Clair shows these accelerators nowhere, so the Ctrl rows go after the Cmd rows and the function is left alone.
- **Number pad digits for Spaces.** Chromium lists the number pad's key codes separately for tabs, while a Spaces menu item has one key equivalent, as today with Ctrl. → Not specified and not tested; the number pad behaves for Spaces as AppKit matches it.
- **The patch can conflict on an engine update.** → It touches one function and adds rows beside the ones `space-shortcuts.patch` already sits next to; the cost is accepted.
- **Two readers of one key can disagree on a bad value.** → Both treat anything but `"command"` as Ctrl, and a unit test and an engine comment pin that rule.

## Migration Plan

None. A profile with no stored value behaves as today. Rolling back to a build without the setting ignores the key.
