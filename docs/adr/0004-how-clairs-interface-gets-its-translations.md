---
status: proposed
date: 2026-12-04
decision-makers: itsjoshpark
---

# How Clair's interface gets its translations

## Context and Problem Statement

Everything `ClairUI` shows comes from one String Catalog, `native/ClairUI/Localizable.xcstrings`, with English as its source language (`add-localization-support`). English is the only language in it today. Chromium's own menus and pages already follow the system language.

Translators work in Crowdin. The project "Clair Browser" is file-based, from English into 12 languages: French, Spanish, German, Italian, Japanese, Korean, Dutch, Polish, Russian, Simplified and Traditional Chinese, and Brazilian Portuguese. Crowdin reads a String Catalog as one multilingual file and writes each translated language back into it, under Xcode's language identifiers (`es`, `zh-Hans`), as the owner's FrontRow app shows.

Xcode compiles every language the catalog holds into `ClairUI.framework`. It passes no language list to `xcstringstool compile`, and the project's `"supported"` list doesn't filter it. So whichever languages reach the catalog ship in the next release, however much of them is translated.

How do translations get from Crowdin into the catalog, and who decides when a language ships?

## Decision Drivers

* A language ships when the owner chooses, after the checks `docs/native-window.md` asks for: the doubled-strings pass and a look under `launch-clair.sh --language`.
* Shipping a language is a user-facing change with its own Changie fragment.
* Translators can work in every language before it ships.
* Translations reach `main` through a pull request that passes the merge gate and CodeRabbit's review, like any other change.
* Nobody copies files by hand for routine updates.
* The setup lives in version control, and secrets stay out of it.
* A gap in a translation stays visible in the catalog and shows English, never a copy of the English marked as translated.

## Considered Options

* Crowdin, synced by a workflow, languages turned on in `crowdin.yml`
* Crowdin, synced by a workflow, every translated language ships
* Crowdin, synced by a workflow, a language ships once complete
* Crowdin's native GitHub integration
* No translation service

## Decision Outcome

Chosen option: "Crowdin, synced by a workflow, languages turned on in `crowdin.yml`", because it lets translators start on every language while each language ships through one deliberate pull request, which carries its checks and its Changie fragment.

* `crowdin.yml` at the repository root describes the catalog as a multilingual file. Its `export_languages` lists the languages Clair ships, by Crowdin's language ids. The list starts empty.
* `.github/workflows/crowdin.yml` uploads the catalog to Crowdin after each push to `main` that changes it. On a schedule, it downloads the listed languages, skipping untranslated strings, and keeps one pull request open from the branch `l10n_crowdin`.
* A dedicated GitHub App opens that pull request, so the merge gate runs on it. A pull request opened with the workflow's own `GITHUB_TOKEN` runs no workflows and could never pass the gate. The App's key and the Crowdin token live in a `crowdin` environment.
* To ship a language, one pull request adds it to `export_languages` and to `"supported"`, brings in its translations, passes the checks and adds a Changie fragment.

### Consequences

* Good, because the list of shipped languages is in version control, and each change to it is a reviewed pull request.
* Good, because translators can work ahead in every language without users seeing half-finished ones.
* Good, because routine translation updates arrive by themselves and pass the same merge gate as code, including `scripts/check-localization.sh`, which fails an export that changes an entry's source, comment or structure.
* Good, because the job runs on Linux and uses no macOS runner. Its pull request does use the gate's macOS jobs, as any change to the catalog does.
* Bad, because shipping a language is a manual step, and finished translations wait for it.
* Bad, because Crowdin's export becomes part of the build's input: if Crowdin changes how it writes a String Catalog, the translation pull request shows it, and the gate may fail.
* Bad, because there are two more secrets to rotate (the Crowdin token and the App's key) and one more App to maintain.
* Bad, because a translation pull request is force-pushed on every sync with changes, which restarts its checks.

### Confirmation

* `crowdin config lint`, `crowdin config sources` and `crowdin config translations` pass against the project.
* A string translated by hand in Crowdin for a listed language comes back through the workflow's pull request, passes the merge gate and shows under `launch-clair.sh --language`.
* A language not in `export_languages` never appears in the catalog.

## Pros and Cons of the Options

### Crowdin, synced by a workflow, languages turned on in `crowdin.yml`

* Good, because a language ships only when the owner lists it.
* Good, because the step that ships a language is the natural place for its checks and its Changie fragment.
* Bad, because nothing reaches users until that step is taken.

### Crowdin, synced by a workflow, every translated language ships

* Good, because translators' work reaches users without any manual step.
* Bad, because a language ships from its first translated string, mostly English, beside Chromium's fully translated menus.
* Bad, because no one runs the doubled-strings pass or looks at a language before users do.
* Bad, because a language arrives through a routine translation update, with no natural place for a Changie fragment.
* Bad, because which languages ship is decided in Crowdin's settings, outside version control.

### Crowdin, synced by a workflow, a language ships once complete

* Good, because users never see a partly translated language.
* Bad, because the workflow has to read each language's progress and pick languages itself.
* Bad, because one new English string stops a language's updates until it is translated again.
* Bad, because a language still ships without the checks.

### Crowdin's native GitHub integration

* Good, because there is no workflow to write and no secret in the repository; Crowdin's own GitHub App opens the pull requests, so the merge gate runs.
* Bad, because the sync's settings (branch, schedule, which languages) live in Crowdin's interface, outside version control and review.
* Bad, because a change to the sync, such as its pull request title, which becomes the squash commit on `main`, is made in Crowdin's settings, without a pull request.

### No translation service

* Good, because nothing new to run or pay for.
* Bad, because translators would need Xcode or hand-edited JSON, and each contribution a pull request.
* Bad, because translators get no translation memory, glossary or review workflow.
