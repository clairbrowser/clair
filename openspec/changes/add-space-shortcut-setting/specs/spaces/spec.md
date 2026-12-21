# Spec Delta

## ADDED Requirements

### Requirement: Number shortcuts for Spaces and tabs
The number keys with one of Ctrl and Cmd SHALL show the first nine Spaces, and with the other SHALL select tabs: 1 to 8 the row of that number, and 9 the last row. Which is which SHALL follow the "Shortcut for Spaces" preference (`settings-window`): Ctrl for Spaces and Cmd for tabs unless the user chose Cmd for Spaces. A change SHALL apply to every open window at once.

#### Scenario: The default
- **WHEN** no value is stored for the preference, a window shows the first of three Spaces, and the user presses Ctrl+3 and then Cmd+2
- **THEN** the window shows the third Space, and then its second row is active

#### Scenario: Cmd for Spaces
- **WHEN** the preference is Cmd, a window shows the first of three Spaces, and the user presses Cmd+3
- **THEN** the window shows the third Space, and its active tab is the one the Space shows, not its third row

#### Scenario: Ctrl for tabs
- **WHEN** the preference is Cmd, a window shows "Work", whose rows are X, Y and Z, and the user presses Ctrl+2
- **THEN** Y is active, and the window still shows "Work"

#### Scenario: The last tab
- **WHEN** the preference is Cmd, a window shows "Work", whose rows are X, Y and Z, X is active, and the user presses Ctrl+9
- **THEN** Z is active

#### Scenario: Changing it while a window is open
- **WHEN** a window shows the first of three Spaces, the user chooses "⌘1, ⌘2, ⌘3…" in Settings, and then presses Cmd+2 in the window
- **THEN** the window shows the second Space, without a relaunch

#### Scenario: More than nine Spaces
- **WHEN** the preference is Cmd and there are ten Spaces
- **THEN** no number key shows the tenth Space

### Requirement: Named number shortcuts mean the chosen keys
Where a requirement of any capability names Ctrl+1 to Ctrl+9 for Spaces, or Cmd+1 to Cmd+9 for tabs, it SHALL mean the keys the "Shortcut for Spaces" preference gives Spaces or tabs, which are those keys by default. The Spaces menu SHALL show the keys in use beside each of the first nine Spaces, and they SHALL work before the menu is first opened.

#### Scenario: The menu's keys follow the preference
- **WHEN** the user chooses "⌘1, ⌘2, ⌘3…" in Settings and opens the Spaces menu
- **THEN** the second Space's item shows ⌘2

#### Scenario: Reordering with Cmd chosen
- **WHEN** the preference is Cmd, the Spaces are "Home", "Work" and "Travel", the user drags "Travel" before "Home" in the switcher, and presses Cmd+1
- **THEN** the window shows "Travel"

#### Scenario: A tab and its Peek with Cmd chosen
- **WHEN** the preference is Cmd, the second tab has a Peek, and the user presses Ctrl+2
- **THEN** the second tab is active and shows its Peek, as `peek` says of Cmd+2 by default
