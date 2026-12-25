# Spec Delta

## MODIFIED Requirements

### Requirement: The command bar opens over the new tab page
The logo and the shortcuts SHALL stay as they are while the command bar is open: they SHALL NOT hide, move or fade when it opens, shows suggestions or closes. The command bar SHALL draw over them.

#### Scenario: A launch
- **WHEN** Clair launches with no tab to show, with the command bar open
- **THEN** the logo and the shortcuts show behind the command bar, where they show with it closed

#### Scenario: Typing
- **WHEN** the user types in that command bar and it lists five suggestions
- **THEN** the suggestions cover part of the logo and the shortcuts, which don't move

## ADDED Requirements

### Requirement: A window with no tab shows the logo and shortcuts
A regular window with no tab (`spaces`, "A window with no tab") SHALL show in its page area the logo and shortcuts a new tab page shows, by the same rules: the same rows, the same key caps, the same sizes at which the list and then the logo give way, and neither a control.

#### Scenario: A new window
- **WHEN** the user presses Cmd+N and then Esc
- **THEN** the new window's page area shows the grey logo with the four shortcut rows below it, centred, and nothing else

#### Scenario: After the last tab closes
- **WHEN** the user closes the only tab a window could show and presses Esc
- **THEN** the page area shows the logo and the shortcuts where a new tab page shows them

#### Scenario: A tab shows
- **WHEN** a window shows no tab and the user selects the tab "Docs"
- **THEN** the logo and the shortcuts go, and "Docs" shows
