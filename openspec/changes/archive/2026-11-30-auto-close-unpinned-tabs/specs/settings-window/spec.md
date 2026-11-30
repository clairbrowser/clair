# Spec Delta

## ADDED Requirements

### Requirement: Automatically close unpinned tabs row
The General page SHALL end with a card of its own below the card holding the default browser and "Location bar" rows, with no divider between them and the same spacing as between the Advanced page's cards. It SHALL hold one row labelled "Automatically close unpinned tabs" with a pop-up menu at its trailing edge offering, in this order, "Off", "12 hours", "24 hours", "3 days" and "7 days".

#### Scenario: The card
- **WHEN** the user opens the General page
- **THEN** below the first card, a separate card shows "Automatically close unpinned tabs" with a pop-up menu

#### Scenario: The choices
- **WHEN** the user opens the pop-up menu
- **THEN** it offers "Off", "12 hours", "24 hours", "3 days" and "7 days", in that order, with the chosen one checked

#### Scenario: VoiceOver
- **WHEN** VoiceOver reads the row
- **THEN** it reads the pop-up menu as "Automatically close unpinned tabs" with its chosen value

### Requirement: Automatically close unpinned tabs preference
The pop-up menu SHALL show and change when Clair closes idle Today tabs (`tab-auto-close`), one choice for the whole app kept across launches. It SHALL show "3 days" when no value is stored, or when the stored value isn't one of the five. A change SHALL apply without relaunching Clair.

#### Scenario: Default
- **WHEN** Clair has no stored value for the preference and the user opens the General page
- **THEN** the menu shows "3 days"

#### Scenario: Choosing a time
- **WHEN** the user chooses "12 hours", quits and relaunches Clair, and opens the General page
- **THEN** the menu shows "12 hours"

#### Scenario: Turning it off
- **WHEN** the user chooses "Off"
- **THEN** the menu shows "Off", and no Today tab closes automatically from then on
