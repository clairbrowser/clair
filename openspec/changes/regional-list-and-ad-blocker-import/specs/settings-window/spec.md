# Spec Delta

## MODIFIED Requirements

### Requirement: The lists dialog
The lists dialog SHALL be one of Clair's dialogs (`dialogs`), titled "Customize Ad Block Lists", with the four sections of `content-blocking`'s catalog under the headings "Ad Blockers", "Trackers", "Cookie Banners" and "Regional Ad Blockers", in a list that scrolls. Each list SHALL be a row with a checkbox and the list's name. Its one button, Done, SHALL stay below the scrolling list; Return and Esc SHALL choose it, and it SHALL close the dialog.

#### Scenario: Sections
- **WHEN** the dialog opens for a new user on a Mac in English with the United States region
- **THEN** the lists of Ad Blockers and Trackers are checked, and those of Cookie Banners and Regional Ad Blockers aren't

#### Scenario: Done
- **WHEN** the user presses Return
- **THEN** the dialog closes and the Privacy page shows
