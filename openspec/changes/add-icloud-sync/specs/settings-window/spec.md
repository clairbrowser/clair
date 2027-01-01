# Spec Delta

## ADDED Requirements

### Requirement: Sync with iCloud card
The General page SHALL end with a card of its own holding a switch labelled "Sync with iCloud", with the subtitle "Keep your Spaces, tabs and favorites the same on all your Macs." and, below it, the status line while sync is on or has something to say (`icloud-sync`). It SHALL show "Delete from iCloud…" only while sync is on. The switch SHALL show on only once sync is on, and SHALL be disabled while Clair is looking in iCloud.

#### Scenario: The card
- **WHEN** the user opens the General page with sync off
- **THEN** the last card shows "Sync with iCloud" with its subtitle and a switch that is off, and no "Delete from iCloud…"

#### Scenario: On
- **WHEN** sync is on and everything has synced
- **THEN** the switch is on, and the card shows "Up to date" and "Delete from iCloud…"

#### Scenario: Cancelling the question
- **WHEN** the user clicks the switch, Clair asks which sidebar to use, and the user cancels
- **THEN** the switch is off

#### Scenario: VoiceOver
- **WHEN** VoiceOver reads the switch
- **THEN** it reads "Sync with iCloud", whether it's on, and the status

## MODIFIED Requirements

### Requirement: Automatically close unpinned tabs row
The General page SHALL have a card of its own below the "Shortcut for Spaces" card, with no divider between them and the same spacing as between the Advanced page's cards, and above the "Sync with iCloud" card. It SHALL hold one row labelled "Automatically close unpinned tabs" with a pop-up menu at its trailing edge offering, in this order, "Off", "12 hours", "24 hours", "3 days" and "7 days".

#### Scenario: The card
- **WHEN** the user opens the General page
- **THEN** below the "Shortcut for Spaces" card, a separate card shows "Automatically close unpinned tabs" with a pop-up menu, and only the "Sync with iCloud" card is below it

#### Scenario: The choices
- **WHEN** the user opens the pop-up menu
- **THEN** it offers "Off", "12 hours", "24 hours", "3 days" and "7 days", in that order, with the chosen one checked

#### Scenario: VoiceOver
- **WHEN** VoiceOver reads the row
- **THEN** it reads the pop-up menu as "Automatically close unpinned tabs" with its chosen value
