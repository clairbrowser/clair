## ADDED Requirements

### Requirement: The menu favicons hook
One of Clair's hooks MAY hand the favicons Chromium puts in its Bookmarks and History menus to Clair's code, and show the images it gets back. The hook SHALL only make that call, as "What Clair's Chromium hooks may do" requires of every hook: how a favicon is drawn SHALL be decided in Clair's files.

#### Scenario: Reviewing the hook
- **WHEN** a hunk of the patch that hooks those menus' favicons is read
- **THEN** it calls into Clair's code and decides nothing itself
