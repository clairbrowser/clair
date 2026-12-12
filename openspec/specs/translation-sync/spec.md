# translation-sync Specification

## Purpose

Defines how the native interface's English strings reach the translation service, how translations of the languages Clair ships come back into the repository, and the credentials that sync uses.

## Requirements

### Requirement: New English reaches translators
After a push to `main` that changes the native interface's string catalog, the translation configuration or the sync itself, the sync SHALL upload the catalog to the Crowdin project "Clair Browser" without anyone starting it, with each string's comment for translators. It SHALL also start by hand.

#### Scenario: A new string
- **WHEN** a change that adds the string "Close Tab" merges into `main`
- **THEN** within minutes the Crowdin project lists "Close Tab", with its comment, as untranslated in every one of its languages

#### Scenario: A change to the translation configuration
- **WHEN** a change that lists a new language as shipped merges into `main`
- **THEN** the sync runs on that push

#### Scenario: A change that doesn't touch the sync
- **WHEN** a change that leaves the catalog, the translation configuration and the sync unchanged merges into `main`
- **THEN** the sync doesn't run on that push

### Requirement: Only shipped languages come back
The sync SHALL bring translations into the catalog only for the languages listed as shipped in the repository's translation configuration. Translations of other languages SHALL stay in Crowdin. While no language is listed, the sync SHALL download nothing.

#### Scenario: A listed language
- **WHEN** French is listed and a translator translates "Close Tab" into French
- **THEN** the next sync's pull request adds that French translation to the catalog

#### Scenario: A language not listed
- **WHEN** German isn't listed and a translator translates "Close Tab" into German
- **THEN** no sync adds German to the catalog

#### Scenario: No language listed
- **WHEN** no language is listed
- **THEN** the sync uploads the English and opens no pull request

### Requirement: Untranslated strings stay out of the catalog
A string a shipped language hasn't translated SHALL have no entry for that language in the catalog, so it shows in English and stays visible as a gap. The sync SHALL NOT write the English text into a language's entry.

#### Scenario: A partly translated language
- **WHEN** French is listed, and Crowdin has French for "Close Tab" but not for "Copy Link"
- **THEN** after the sync the catalog has a French entry for "Close Tab" and none for "Copy Link"

### Requirement: Translations arrive as one pull request
The sync SHALL bring translations in through one pull request at a time, from the branch `l10n_crowdin` into `main`, with a Conventional Commits title. It SHALL update that pull request rather than open another. It SHALL download daily, after each push that starts the sync, and when started by hand. It SHALL NOT push to `main` or merge.

#### Scenario: A pull request is open
- **WHEN** a translation pull request is open and translators add more French translations
- **THEN** the next sync updates that pull request, and no second one opens

#### Scenario: Nothing new
- **WHEN** no translation pull request is open and the catalog already holds every translation Crowdin has for the listed languages
- **THEN** the sync opens no pull request

#### Scenario: A language is listed
- **WHEN** a change that lists French as shipped merges into `main`, and Crowdin has French translations the catalog lacks
- **THEN** the sync on that push opens or updates the translation pull request with them

### Requirement: An open translation pull request matches the latest sync
After each download, an open translation pull request SHALL contain exactly what that download brought onto the current `main`: its English and the translations of the languages listed then. When a download brings nothing that `main` lacks, or no language is listed, the sync SHALL close the open pull request and delete its branch.

#### Scenario: The English changes while a pull request is open
- **WHEN** a change to the catalog's English merges while a translation pull request is open
- **THEN** the sync rebuilds the pull request on the new `main`, so it contains the new English

#### Scenario: A language is taken off while a pull request is open
- **WHEN** a translation pull request with French and German is open, and a change that takes German off the shipped list merges
- **THEN** the sync rebuilds the pull request without German, so merging it can't bring German into the catalog

#### Scenario: The last language is taken off
- **WHEN** a translation pull request is open, and a change that leaves no language listed merges
- **THEN** the sync closes the pull request and deletes its branch

#### Scenario: Main already has everything
- **WHEN** a translation pull request is open, and `main` comes to hold every translation it carried
- **THEN** the next sync closes it and deletes its branch

### Requirement: Translation pull requests pass the merge gate
A translation pull request SHALL start the same checks as any other pull request and SHALL merge only through the merge queue, after the merge gate passes and the review approves. It SHALL change only the catalog.

#### Scenario: Checks run
- **WHEN** the sync opens a translation pull request
- **THEN** the merge gate runs on it, including the check that the catalog matches the source

#### Scenario: A broken export
- **WHEN** Crowdin's export changes a string's English, comment or structure in the catalog
- **THEN** the merge gate fails on the translation pull request

### Requirement: The merge gate rejects languages that don't ship
The merge gate SHALL fail any change, translation pull requests included, that leaves the catalog holding a language that isn't among the project's languages, so a language can't reach a build without being added.

#### Scenario: A stale pull request brings back a removed language
- **WHEN** German is taken off the project's languages while a translation pull request that adds a German translation is open, and that pull request is queued
- **THEN** the merge gate fails it

#### Scenario: A shipped language
- **WHEN** French is among the project's languages and a translation pull request adds French translations
- **THEN** this check passes

### Requirement: Translation sync credentials
The sync's Crowdin token and the credentials that open its pull request SHALL be available only to jobs in a `crowdin` environment limited to `main`. No credential SHALL be committed. The pull request SHALL be opened by a GitHub App, not the workflow's own token.

#### Scenario: A pull request's jobs
- **WHEN** a pull request's checks run
- **THEN** none of them can read the Crowdin token or the App's private key

#### Scenario: The configuration file
- **WHEN** someone reads the repository's translation configuration
- **THEN** it names the Crowdin project and the environment variable that holds the token, and holds no token
