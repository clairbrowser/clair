# Spec Delta

## MODIFIED Requirements

### Requirement: Where a matched link opens
A matched link SHALL open in a new foreground tab of the rule's Space, in its Space's profile, in the most recently active window that isn't incognito, guest or blank, which switches to that Space. With no such window open, a new window showing that Space SHALL open with the link.

#### Scenario: A matching link from another app
- **WHEN** a window shows the Space Personal, a rule opens URLs containing `example.com` in Work, and the user clicks a link to `https://example.com/` in another app
- **THEN** Clair comes to the front, the window switches to Work, and a new tab showing `https://example.com/` is active in Work

#### Scenario: Work uses another profile
- **WHEN** Work uses the profile Work, a rule opens URLs containing `example.com` in Work, and a matching link arrives from another app
- **THEN** the page opens in the Work profile, signed in as that profile is

#### Scenario: No window open
- **WHEN** no browser window is open and a matching link arrives from another app
- **THEN** a new window opens showing the rule's Space, with the link in a new tab
