# Spec Delta

## MODIFIED Requirements

### Requirement: Find in page
Cmd+F SHALL open a floating find field at the top-trailing corner of the card. It SHALL highlight matches as the user types, show the active match's position and the total, step through matches with Return, Shift+Return, Cmd+G and Shift+Cmd+G, and close with Esc. Pressing Cmd+F while the field is open SHALL put the keyboard in the field and select its text, wherever the keyboard was.

#### Scenario: Finding text
- **WHEN** the user presses Cmd+F on a page containing "clair" three times and types "clair"
- **THEN** the field shows "1 of 3", the first match is selected, and Cmd+G moves to "2 of 3"

#### Scenario: Closing find
- **WHEN** the user presses Esc in the find field
- **THEN** the field closes, the highlights are cleared, and focus returns to the page

#### Scenario: Cmd+F with the field open
- **WHEN** the find field is open holding "clair", the user clicks in the page and presses Cmd+F
- **THEN** the keyboard is in the find field with "clair" selected, and typing replaces it

## ADDED Requirements

### Requirement: Find takes text from the page and the system
When text is selected in the page, Cmd+F SHALL put the selection, without the white space at its ends, in the find field, all selected, and show its matches without scrolling the page, when what is left is 1 to 250 UTF-16 code units long, Chromium's own limit, unless the field is open and holds text the user typed. Text that another app puts on the system's find pasteboard while the field is open SHALL replace the field's text.

#### Scenario: Cmd+F with text selected
- **WHEN** the user selects the word "clair" in a page that contains it three times and presses Cmd+F
- **THEN** the find field opens holding "clair", all selected, with its count out of 3, and the page doesn't scroll

#### Scenario: Cmd+F after typing in the field
- **WHEN** the find field is open, the user has typed "arc" in it, selects "clair" in the page and presses Cmd+F
- **THEN** the field still holds "arc", selected

#### Scenario: Cmd+F after emptying the field
- **WHEN** the find field is open, the user has typed "arc" in it and deleted it, selects "clair" in the page and presses Cmd+F
- **THEN** the field holds "clair", all selected

### Requirement: Find keeps the keyboard's place across tabs
Switching to a tab whose find field is open SHALL show the field and leave the keyboard where that tab had it: in the page, or in the field.

#### Scenario: Returning to a tab left with the keyboard in its page
- **WHEN** find is open in two tabs, the user clicks in the first tab's page, switches to the second tab and then back
- **THEN** the find field shows in the first tab, the keyboard is in its page, and typing doesn't change the field

#### Scenario: Returning to a tab left with the keyboard in find
- **WHEN** find is open in two tabs, the keyboard is in the first tab's find field, and the user switches to the second tab and then back
- **THEN** the keyboard is in the first tab's find field
