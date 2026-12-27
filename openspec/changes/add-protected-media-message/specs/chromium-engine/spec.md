# Spec Delta

## ADDED Requirements

### Requirement: The protected media hook
One of Clair's hooks MAY tell Clair's code that a page asked Chromium for a DRM key system (`protected-media`). The hook SHALL only make that call, as "What Clair's Chromium hooks may do" requires of every hook: it SHALL NOT change which key systems Chromium offers or what it answers the page. Whether a message shows SHALL be decided in Clair's files.

#### Scenario: Reviewing the hook
- **WHEN** a hunk of the patch that reports key-system requests is read
- **THEN** it calls into Clair's code and decides nothing itself

#### Scenario: What the page sees
- **WHEN** a page asks for the Widevine key system in Clair
- **THEN** it gets the same answer as in the same ungoogled-chromium release without the hook
