# help-menu Specification

## Purpose

The menu bar's Help menu points people to Clair's website and to where they can help Clair: translating it in Crowdin and sending feedback on GitHub, in place of Chromium's help page. Its Troubleshooting submenu puts an earlier sidebar back.

## Requirements

### Requirement: Help menu items
The menu bar's Help menu SHALL offer Visit Website, then Improve Translation, then Send Feedback, then, after a divider, Troubleshooting ›, beside the search field macOS adds to it. It SHALL offer nothing else.

#### Scenario: The items
- **WHEN** the user opens the Help menu
- **THEN** it offers Visit Website, Improve Translation, Send Feedback and, below a divider, Troubleshooting ›, in that order

### Requirement: Chromium's help item is gone
The Help menu SHALL have no Clair Help item, Chromium's link to its help page, and its shortcut, Shift+Cmd+/, SHALL NOT open that page.

#### Scenario: No Clair Help
- **WHEN** the user opens the Help menu
- **THEN** it has no Clair Help item

#### Scenario: The shortcut
- **WHEN** the user presses Shift+Cmd+/ in a browser window
- **THEN** no help page opens

### Requirement: Visit Website
Help › Visit Website SHALL open `https://clairbrowser.com/` in a new foreground tab of the most recently active browser window, or in a new browser window when none is open. It SHALL be enabled whether or not a browser window is open.

#### Scenario: With a window
- **WHEN** a browser window is open and the user chooses Help › Visit Website
- **THEN** the window shows `https://clairbrowser.com/` in a new tab

#### Scenario: Without a window
- **WHEN** no browser window is open and the user chooses Help › Visit Website
- **THEN** a new browser window opens on `https://clairbrowser.com/`

### Requirement: Improve Translation
Help › Improve Translation SHALL open `https://crowdin.com/project/clairbrowser` in a new foreground tab of the most recently active browser window, or in a new browser window when none is open. It SHALL be enabled whether or not a browser window is open.

#### Scenario: With a window
- **WHEN** a browser window is open and the user chooses Help › Improve Translation
- **THEN** the window shows `https://crowdin.com/project/clairbrowser` in a new tab

#### Scenario: Without a window
- **WHEN** no browser window is open and the user chooses Help › Improve Translation
- **THEN** a new browser window opens on `https://crowdin.com/project/clairbrowser`

### Requirement: Send Feedback
Help › Send Feedback SHALL open `https://github.com/clairbrowser/clair/issues/new/choose` in a new foreground tab of the most recently active browser window, or in a new browser window when none is open. It SHALL be enabled whether or not a browser window is open.

#### Scenario: With a window
- **WHEN** a browser window is open and the user chooses Help › Send Feedback
- **THEN** the window shows `https://github.com/clairbrowser/clair/issues/new/choose` in a new tab

#### Scenario: Without a window
- **WHEN** no browser window is open and the user chooses Help › Send Feedback
- **THEN** a new browser window opens on `https://github.com/clairbrowser/clair/issues/new/choose`

### Requirement: Troubleshooting submenu
Help › Troubleshooting SHALL be a submenu holding Restore Sidebar…, which opens the Restore Sidebar dialog (`sidebar-backup`). It SHALL be enabled whether or not a browser window is open.

#### Scenario: Restore Sidebar
- **WHEN** the user chooses Help › Troubleshooting › Restore Sidebar…
- **THEN** the Restore Sidebar dialog shows

#### Scenario: Without a window
- **WHEN** no browser window is open and the user chooses it
- **THEN** a browser window opens with the dialog on it
