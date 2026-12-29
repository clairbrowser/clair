## ADDED Requirements

### Requirement: Moving a split to a Space of another profile
A split moved to a Space of another profile, in Today or pinned, SHALL be a split there, with its panes in their order, its ratio and the pane focused last focused. Its pages SHALL reopen as a tab's does ("Moving a tab to a Space of another profile").

#### Scenario: The shown split
- **WHEN** a window shows a split of "News" and "Docs", focused on "News", and the user moves it to "Work", which uses another profile
- **THEN** the window shows "Work" on the split, both pages reopened in its profile, with "News" focused

#### Scenario: A pinned split that isn't shown
- **WHEN** a pinned split was last focused on "News", its leading pane, the window shows another tab, and the user moves it to "Work" and later clicks its row there
- **THEN** the split shows with "News" focused
