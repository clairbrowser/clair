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

### Requirement: Number shortcuts come before the page
A number shortcut that has a Space to show or a row to select SHALL act whatever the page does with the key, and the page SHALL NOT receive it. This SHALL hold for the Spaces' and the tabs' shortcut alike, whichever modifier the preference gives each. A number with no Space or row to act on SHALL go to the page as any other key, as SHALL the Spaces' numbers in a window without Spaces. A page that holds the keyboard lock in full screen SHALL still receive every key.

#### Scenario: A page that uses the Spaces' key
- **WHEN** the preference is Ctrl, a window shows the first of three Spaces, its page handles Ctrl+2 and prevents its default, and the user presses Ctrl+2 with the page focused
- **THEN** the window shows the second Space, and the page receives no key event for it

#### Scenario: A page that uses the tabs' key
- **WHEN** the preference is Ctrl, a window shows "Work", whose rows are X, Y and Z, X is active, its page handles Cmd+2 and prevents its default, and the user presses Cmd+2 with the page focused
- **THEN** Y is active, and X's page receives no key event for it

#### Scenario: Cmd chosen for Spaces
- **WHEN** the preference is Cmd, a window shows the first of three Spaces, whose rows are X, Y and Z, its page handles Cmd+2 and Ctrl+3 and prevents their defaults, and the user presses Cmd+2, comes back, and presses Ctrl+3, each with the page focused
- **THEN** the window shows the second Space and then, back in the first, Z is active, and the page receives neither key

#### Scenario: The last tab
- **WHEN** the preference is Ctrl, a window's rows are X, Y and Z, X is active, its page handles Cmd+9, and the user presses Cmd+9 with the page focused
- **THEN** Z is active, and the page doesn't receive the key

#### Scenario: A number past the last Space
- **WHEN** the preference is Ctrl, there are three Spaces, the page handles Ctrl+5, and the user presses Ctrl+5 with the page focused
- **THEN** the page receives the key, and the window shows the same Space

#### Scenario: A number past the last row
- **WHEN** the preference is Ctrl, a window's rows are X, Y and Z, the page handles Cmd+5, and the user presses Cmd+5 with the page focused
- **THEN** the page receives the key, and the active tab stays the same

#### Scenario: A window without Spaces
- **WHEN** the preference is Ctrl, an incognito window's page handles Ctrl+2, and the user presses Ctrl+2 with the page focused
- **THEN** the page receives the key

#### Scenario: Keyboard lock
- **WHEN** a page in full screen holds the keyboard lock and the user presses Ctrl+2 and then Cmd+2
- **THEN** the page receives both keys, and neither the Space nor the active tab changes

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
