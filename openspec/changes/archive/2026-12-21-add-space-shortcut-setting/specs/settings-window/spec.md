# Spec Delta

## ADDED Requirements

### Requirement: Shortcut for Spaces row
The General page SHALL have a card of its own between the first card and the "Automatically close unpinned tabs" card, holding one row labelled "Shortcut for Spaces" with a pop-up menu at its trailing edge offering, in this order, "⌃1, ⌃2, ⌃3…" and "⌘1, ⌘2, ⌘3…".

#### Scenario: The row
- **WHEN** the user opens the General page
- **THEN** a card of its own shows "Shortcut for Spaces" with a pop-up menu, below the first card and above the "Automatically close unpinned tabs" card

#### Scenario: The choices
- **WHEN** the user opens the pop-up menu
- **THEN** it offers "⌃1, ⌃2, ⌃3…" and "⌘1, ⌘2, ⌘3…", in that order, with the chosen one checked

### Requirement: Shortcut for Spaces subtitle
Under the "Shortcut for Spaces" label, a subtitle SHALL name the keys that select tabs: "Tabs use ⌘1, ⌘2, ⌘3…" while the menu shows the Ctrl keys, and "Tabs use ⌃1, ⌃2, ⌃3…" while it shows the Cmd keys. The label and the subtitle SHALL each read whole without the menu's value.

#### Scenario: The subtitle follows the choice
- **WHEN** the menu shows "⌃1, ⌃2, ⌃3…" and the user chooses "⌘1, ⌘2, ⌘3…"
- **THEN** the subtitle changes from "Tabs use ⌘1, ⌘2, ⌘3…" to "Tabs use ⌃1, ⌃2, ⌃3…"

#### Scenario: VoiceOver
- **WHEN** VoiceOver reads the row
- **THEN** it reads the pop-up menu as "Shortcut for Spaces" with its chosen value, and the subtitle with it

#### Scenario: Another language
- **WHEN** Clair runs in a language whose verb comes last and the user opens the General page
- **THEN** the label and the subtitle are each a whole phrase in that language, and neither depends on the menu coming after it

### Requirement: Shortcut for Spaces preference
The pop-up menu SHALL show and change which of Ctrl and Cmd the number keys take to show a Space (`spaces`, "Number shortcuts for Spaces and tabs"), one choice for the whole app kept across launches. It SHALL show "⌃1, ⌃2, ⌃3…" when no value is stored, or when the stored value is neither choice. A change SHALL apply without relaunching Clair.

#### Scenario: Default
- **WHEN** Clair has no stored value for the preference and the user opens the General page
- **THEN** the menu shows "⌃1, ⌃2, ⌃3…"

#### Scenario: Kept across launches
- **WHEN** the user chooses "⌘1, ⌘2, ⌘3…", quits and relaunches Clair, and opens the General page
- **THEN** the menu shows "⌘1, ⌘2, ⌘3…"

#### Scenario: A value that isn't a choice
- **WHEN** the stored value is neither choice and the user opens the General page
- **THEN** the menu shows "⌃1, ⌃2, ⌃3…", and Ctrl with a number shows a Space

## MODIFIED Requirements

### Requirement: Automatically close unpinned tabs row
The General page SHALL end with a card of its own below the "Shortcut for Spaces" card, with no divider between them and the same spacing as between the Advanced page's cards. It SHALL hold one row labelled "Automatically close unpinned tabs" with a pop-up menu at its trailing edge offering, in this order, "Off", "12 hours", "24 hours", "3 days" and "7 days".

#### Scenario: The card
- **WHEN** the user opens the General page
- **THEN** below the "Shortcut for Spaces" card, a separate card shows "Automatically close unpinned tabs" with a pop-up menu, and it is the page's last

#### Scenario: The choices
- **WHEN** the user opens the pop-up menu
- **THEN** it offers "Off", "12 hours", "24 hours", "3 days" and "7 days", in that order, with the chosen one checked

#### Scenario: VoiceOver
- **WHEN** VoiceOver reads the row
- **THEN** it reads the pop-up menu as "Automatically close unpinned tabs" with its chosen value
