# Spec Delta

## ADDED Requirements

### Requirement: Troubleshooting submenu
Help › Troubleshooting SHALL be a submenu holding Restore Sidebar…, which opens the Restore Sidebar dialog (`sidebar-backup`). It SHALL be enabled whether or not a browser window is open.

#### Scenario: Restore Sidebar
- **WHEN** the user chooses Help › Troubleshooting › Restore Sidebar…
- **THEN** the Restore Sidebar dialog shows

#### Scenario: Without a window
- **WHEN** no browser window is open and the user chooses it
- **THEN** a browser window opens with the dialog on it

## MODIFIED Requirements

### Requirement: Help menu items
The menu bar's Help menu SHALL offer Visit Website, then Improve Translation, then Send Feedback, then, after a divider, Troubleshooting ›, beside the search field macOS adds to it. It SHALL offer nothing else.

#### Scenario: The items
- **WHEN** the user opens the Help menu
- **THEN** it offers Visit Website, Improve Translation, Send Feedback and, below a divider, Troubleshooting ›, in that order
