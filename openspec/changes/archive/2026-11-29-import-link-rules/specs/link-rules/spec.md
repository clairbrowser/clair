## MODIFIED Requirements

### Requirement: Link rules
Clair SHALL keep an ordered list of link rules, app-wide and across launches. Each rule SHALL have a match option, a text and a destination Space. The match options SHALL be "URLs containing", "URLs starting with" and "domains matching". No two rules SHALL have the same match option and text.

#### Scenario: Rules kept across launches
- **WHEN** the user saves a rule opening URLs containing `example.com` in a Space named Work, and quits and relaunches Clair
- **THEN** the Link Rules dialog lists that rule

#### Scenario: No rules
- **WHEN** Clair has never stored any rules
- **THEN** the rule list is empty, and every link opens as it would without link rules

#### Scenario: A rule stored with a removed option
- **WHEN** Clair's stored rules hold one matching "this exact URL", from before that option was removed, and Clair launches
- **THEN** that rule is gone from the Link Rules dialog, and the other rules stay in order

### Requirement: Match options
A rule SHALL match a link's URL, ignoring its fragment: "URLs containing" when the URL contains the rule's text, ignoring case; "URLs starting with" when the URL starts with the text read as a URL; "domains matching" when the URL's host is the rule's domain or a subdomain of it. Host names SHALL compare without regard to case.

#### Scenario: Containing
- **WHEN** a rule opens URLs containing `meet.google` in Work, and a link to `https://Meet.Google.com/abc-defg-hij` arrives from another app
- **THEN** it opens in Work

#### Scenario: Exact URL
- **WHEN** a rule opens URLs starting with `https://example.com/inbox` in Work, and links to `https://example.com/inbox#top` and `https://example.com/inbox/old` arrive from another app
- **THEN** both open in Work: with "this exact URL" removed, a URL and the pages below it match together

#### Scenario: Starting with
- **WHEN** a rule opens URLs starting with `https://github.com/acme` in Work, and links to `https://github.com/acme/app/pull/1` and `https://gist.github.com/acme` arrive from another app
- **THEN** the first opens in Work, and the second matches no rule

#### Scenario: Domains matching
- **WHEN** a rule opens domains matching `google.com` in Work, and links to `https://google.com/maps`, `https://Mail.Google.com/` and `http://docs.google.com/d/1` arrive from another app
- **THEN** all three open in Work

#### Scenario: Not the domain
- **WHEN** a rule opens domains matching `google.com` in Work, and links to `https://notgoogle.com/` and `https://example.com/?u=google.com` arrive from another app
- **THEN** neither matches a rule

### Requirement: Texts without a scheme
A "URLs containing" text without a scheme SHALL match `http` and `https` links alike, and "domains matching" SHALL match both schemes. A "URLs starting with" text SHALL always hold a scheme ("Texts as each option keeps them"), and SHALL match only links with that scheme.

#### Scenario: Either scheme
- **WHEN** a rule opens URLs containing `example.com/inbox` in Work, and links to `http://example.com/inbox` and `https://example.com/inbox` arrive from another app
- **THEN** both open in Work

#### Scenario: Starting with, its own scheme
- **WHEN** a rule opens URLs starting with `https://example.com/inbox` in Work, and a link to `http://example.com/inbox` arrives from another app
- **THEN** it matches no rule

### Requirement: Link rule rows
Each row SHALL show the word "Open", a popup of the match options in the order "URLs containing", "URLs starting with", "domains matching", a text field, the word "in", a popup of Spaces, and an × button labelled "Remove Link Rule" that removes the row. The Spaces popup SHALL show each Space's icon and name, grouped under its profile's name when there's more than one profile. "Add Rule" SHALL append a row matching "URLs containing" with an empty, focused field and the first Space.

#### Scenario: Adding a rule
- **WHEN** the user chooses Add Rule
- **THEN** a row appears at the bottom of the list with "URLs containing", an empty focused field and the first Space

#### Scenario: Match popup
- **WHEN** the user opens a row's match popup
- **THEN** it lists "URLs containing", "URLs starting with" and "domains matching", in that order

#### Scenario: Removing a rule
- **WHEN** the user clicks a row's × button
- **THEN** the row disappears, and the others keep their order

#### Scenario: Spaces of several profiles
- **WHEN** Clair has Spaces in the profiles Personal and Work, and the user opens a row's Space popup
- **THEN** it lists each profile's name followed by that profile's Spaces, each with its icon and name

### Requirement: Link rule errors
The error line SHALL say "Enter a valid domain or URL." when a row's text isn't a valid domain or URL, or, for "domains matching", isn't a valid domain; "Each domain or URL and matching option can only appear once." when two rows have the same match option and text; and "Choose a Space for each rule." when a row's Space was deleted while the dialog was open. The error line SHALL go when the user edits a row.

#### Scenario: Invalid text
- **WHEN** a row's field holds `not a url` and the user chooses Done
- **THEN** the dialog stays open with "Enter a valid domain or URL." under the list, and no rule is saved

#### Scenario: Invalid domain
- **WHEN** a row matching "domains matching" holds `not a domain` and the user chooses Done
- **THEN** the dialog stays open with "Enter a valid domain or URL." under the list

#### Scenario: Duplicate rule
- **WHEN** two rows both match "URLs containing" `example.com` and the user chooses Done
- **THEN** the dialog stays open with "Each domain or URL and matching option can only appear once."

#### Scenario: Space deleted while open
- **WHEN** a row opens links in Work, Work is deleted while the dialog is open, and the user chooses Done
- **THEN** the dialog stays open with "Choose a Space for each rule."

## ADDED Requirements

### Requirement: Link rule placeholders
A row's field SHALL have no placeholder for "URLs containing", `https://example.com/path` for "URLs starting with" and `example.com` for "domains matching".

#### Scenario: Placeholders
- **WHEN** the user chooses Add Rule, then "URLs starting with", then "domains matching", leaving the field empty
- **THEN** the field shows no placeholder, then `https://example.com/path`, then `example.com`

### Requirement: Texts as each option keeps them
When the user chooses "URLs starting with" for a row, or leaves its field, a text without a scheme SHALL gain `https://`, and a bare domain a trailing `/`. When the user chooses "domains matching", or leaves its field, a text that reads as a URL SHALL become its host. "URLs containing" SHALL keep the text as typed, and a text that reads as neither a URL nor a domain SHALL stay as typed.

#### Scenario: Choosing "URLs starting with"
- **WHEN** a row matching "URLs containing" holds `example.com/inbox` and the user chooses "URLs starting with"
- **THEN** the field reads `https://example.com/inbox`

#### Scenario: Leaving the field
- **WHEN** a row matching "URLs starting with" holds `example.com` and the user tabs out of its field
- **THEN** the field reads `https://example.com/`

#### Scenario: Another scheme typed
- **WHEN** a row matching "URLs starting with" holds `http://example.com/inbox` and the user tabs out of its field
- **THEN** the field still reads `http://example.com/inbox`

#### Scenario: Choosing "domains matching"
- **WHEN** a row matching "URLs starting with" holds `https://mail.example.com/inbox?x=1` and the user chooses "domains matching"
- **THEN** the field reads `mail.example.com`

#### Scenario: Choosing "URLs containing"
- **WHEN** a row matching "URLs starting with" holds `https://example.com/p?q=1` and the user chooses "URLs containing"
- **THEN** the field still reads `https://example.com/p?q=1`

#### Scenario: Not a domain
- **WHEN** a row matching "domains matching" holds `not a domain` and the user tabs out of its field
- **THEN** the field still reads `not a domain`
