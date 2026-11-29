## MODIFIED Requirements

### Requirement: Choosing profiles
The second step SHALL be titled "Import from <browser>", with the message "Select the profiles you want to import.". Its left column SHALL list what the source brings, each with an icon, with no counts or options. Its right column SHALL list the source's profiles, by their names in the source, each with a checkbox, all ticked. Once the step lists profiles, its default button SHALL be disabled while none is ticked.

#### Scenario: Before Safari's file
- **WHEN** Safari's second step shows before a file is chosen
- **THEN** its "Choose File…" button is enabled

#### Scenario: Safari's list
- **WHEN** the user has chosen Safari's export file
- **THEN** the step lists Bookmarks and History only, and the profile "Safari", ticked

#### Scenario: Chrome's list
- **WHEN** the user picks Chrome, allows access and continues
- **THEN** the step lists Pinned Tabs, Today Tabs, Bookmarks, History and Extensions, and each Chrome profile, ticked

#### Scenario: Dia profiles sharing data
- **WHEN** Dia's "Profile 2" and "Profile 3" share one data folder
- **THEN** one profile reads "Profile 2, Profile 3"

#### Scenario: None ticked
- **WHEN** the user unticks every profile
- **THEN** the default button is disabled

#### Scenario: Back
- **WHEN** the user clicks Back on Arc's second step
- **THEN** the first step shows, with Arc selected

#### Scenario: Arc's list
- **WHEN** the user picks Arc and continues
- **THEN** the step lists Spaces, Favorites, Pinned Tabs, Today Tabs, Bookmarks, History, Extensions and Link Rules

#### Scenario: Dia's list
- **WHEN** the user picks Dia and continues
- **THEN** the step lists Spaces, Favorites, Pinned Tabs, Today Tabs, Bookmarks, History, Extensions and Link Rules

### Requirement: Dia's keychain note
Dia's second step SHALL say, above its columns: "Choose Allow when your Mac asks to let Clair use “Dia Safe Storage” from your keychain." The keychain SHALL be asked only after the user clicks Import.

#### Scenario: Reading Dia's tabs
- **WHEN** the user clicks Import on Dia's last step
- **THEN** macOS asks to let Clair use "Dia Safe Storage", and once allowed, the import runs

#### Scenario: Access denied
- **WHEN** the user denies the keychain request
- **THEN** Dia's bookmarks, history and extensions are still imported, and its link rules aren't

### Requirement: Importing and its summary
Import SHALL show the import's progress in the dialog, with no buttons, until everything is done, extension installs included, and then a summary titled "Import Complete" with a count of each item imported and of what was already in Clair, with one Done button that Return and Esc choose. The summary SHALL NOT list what wasn't imported: the second step already shows what comes over.

#### Scenario: Summary
- **WHEN** an import from Arc finishes
- **THEN** the dialog shows how many Spaces, favorites, pinned tabs, Today tabs, bookmarks, history entries, extensions and link rules came over

#### Scenario: Unreadable data
- **WHEN** a source's sidebar data can't be read, for example after the source changed its format
- **THEN** everything else is imported

#### Scenario: Unreadable link rules
- **WHEN** a source's link rules can't be read
- **THEN** everything else is imported, and the summary counts no link rules

## ADDED Requirements

### Requirement: Link rules from an import
An import from Arc or Dia SHALL bring the source's link rules whose Space comes over from a ticked profile ("Spaces from an import"), each opening links in the Clair Space its source Space imported into. They SHALL follow Clair's existing rules, in the source's order, so Clair's own rules keep winning. A rule whose Space belongs to an unticked profile, or whose text Clair wouldn't accept for its match option (`link-rules`), SHALL NOT come over.

#### Scenario: Rules after Clair's own
- **WHEN** Clair has a rule opening URLs containing `meet.google` in Home, and Dia's rules open URLs containing `d1.example` in Profile 1, then domains matching `d3.example` in Work
- **THEN** the Link Rules dialog lists Clair's rule, then the `d1.example` rule opening in Clair's Space "Profile 1", then the `d3.example` rule opening in "Work"

#### Scenario: Unticked profile
- **WHEN** Arc's rule opens URLs containing `example.com` in Space 3 of Arc's profile "Work", and the user imports Arc with "Work" unticked
- **THEN** no rule for `example.com` comes over

#### Scenario: A text Clair doesn't accept
- **WHEN** Arc has a route "URL contains `?utm_source=email`, open in Space 1", which isn't a valid domain or URL
- **THEN** no rule for it comes over, and the rest of the import goes on

#### Scenario: A merged Space
- **WHEN** Clair's profile "Your Arc" already has a Space "Space 1", and Arc's rule opens URLs containing `example.com` in its "Space 1"
- **THEN** the imported rule opens links in Clair's existing "Space 1"

### Requirement: Arc's routes
An Arc route SHALL come over when it opens links in a specific Space and its only condition is that the URL contains a text, as a "URLs containing" rule with that text. A route that opens in the most recent Space or in Little Arc, one with any other condition, and Arc's default destination SHALL NOT come over, since Clair opens a link that matches no rule in the most recent window.

#### Scenario: A route to a Space
- **WHEN** Arc has a route "URL contains `a1.example`, open in Space 1"
- **THEN** Clair has a rule opening URLs containing `a1.example` in Space 1

#### Scenario: Most recent Space and Little Arc
- **WHEN** Arc has the routes "URL contains `meet.google.com`, open in Most Recent Space" and "URL contains `a7.example`, open in Little Arc"
- **THEN** neither comes over

### Requirement: Dia's rules
Each of Dia's rules SHALL come over with its own match option ("URLs containing", "URLs starting with" or "domains matching") and text. A Dia rule opening links in one of the Dia "profiles" that share a data folder SHALL open them in the Space that "profile" became.

#### Scenario: Each option
- **WHEN** Dia's rules open URLs containing `d1.example` in Profile 1, URLs starting with `https://d2.example/start` in Work, and domains matching `d3.example` in Your Chrome
- **THEN** Clair has the same three rules, with the same options and texts, opening in its Spaces "Profile 1", "Work" and "Your Chrome"

#### Scenario: Profiles sharing data
- **WHEN** Dia's "Profile 2" and "Profile 3" share one data folder, and Dia's rules open URLs containing `d4.example` in Profile 2 and `d5.example` in Profile 3
- **THEN** Clair's profile "Profile 2" holds the Spaces "Profile 2" and "Profile 3", and the rules open links in each

### Requirement: Link rules imported again
A link rule whose match option and text Clair already has SHALL be skipped, whichever Space either opens links in, and counted in the summary as already in Clair.

#### Scenario: A rule Clair already has
- **WHEN** Clair has a rule opening URLs containing `example.com` in Personal, and Dia brings one opening URLs containing `example.com` in Work
- **THEN** Clair keeps its own rule, opening in Personal, and the summary counts Dia's as already in Clair

#### Scenario: Second import
- **WHEN** the user imports Dia's rules twice
- **THEN** the second import adds no rule, and its summary counts each as already in Clair
