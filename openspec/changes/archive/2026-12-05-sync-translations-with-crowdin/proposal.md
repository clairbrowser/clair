# Proposal

## Why

`add-localization-support` made every piece of `ClairUI`'s text a lookup in one String Catalog and left the translations, and the service that collects them, for later. Translators now have a Crowdin project, "Clair Browser" (file-based, English into 12 languages), with nothing in it, and nothing moves strings between it and the repository. Moving them by hand would mean someone uploading the catalog after every string change and copying translations back.

Xcode compiles every language the catalog holds, whatever the project's `"supported"` list says. So whatever reaches the catalog ships, however little of it is translated. The sync has to let translators work in every language while a language ships only when the owner decides, after the checks `docs/native-window.md` asks for and with its own release note. [ADR 0004](../../../../docs/adr/0004-how-clairs-interface-gets-its-translations.md) records the choice.

## What Changes

- **`crowdin.yml` at the repository root** describes the catalog to Crowdin as one multilingual file and names the project. It holds no secret. Its `export_languages` lists the languages Clair ships, by Crowdin's language ids. The list starts empty: this change ships no language.
- **English goes to Crowdin by itself.** A workflow uploads the catalog after each push to `main` that changes it, so translators see new and changed strings, with each string's comment as context, within minutes of a merge.
- **Translations of shipped languages come back by themselves.** The same workflow, daily and after each such push, downloads the listed languages, leaving out untranslated strings, and keeps one pull request open from the branch `l10n_crowdin`. The pull request goes through the merge gate, CodeRabbit and the merge queue like any other. While no language is listed, the workflow downloads nothing.
- **A dedicated GitHub App opens that pull request**, so the merge gate runs on it. It and the Crowdin token are only available in a new `crowdin` environment, limited to `main`.
- **Shipping a language is one pull request**: it adds the language to `export_languages` and to `"supported"` in `project.xcproj`, brings in its translations, passes the doubled-strings pass and a look under `launch-clair.sh --language`, and adds a Changie fragment. Routine translation updates carry no fragment.
- **`docs/native-window.md`** describes the sync and replaces "Adding a language" with those steps. `CLAUDE.md` mentions where translations come from.

Out of scope:
- Shipping any language. Each is its own pull request once its translations are ready.
- Crowdin's project settings beyond what the sync needs: workflow, reviewers, glossary, machine translation, pre-translation.
- Translator context beyond the catalog's comments, such as screenshots.
- Chromium's own text, which Chromium already translates.
- Right-to-left languages, which `localization` rules out.

## Capabilities

### New Capabilities

- `translation-sync`: how the catalog's English reaches Crowdin, how translations of shipped languages come back into the repository, what a translation pull request contains, and the credentials the sync uses.

### Modified Capabilities

- `localization`: "English only until a language is added" changes, so that a language ships only once it is turned on for the sync, and only the translations of turned-on languages reach the catalog.

## Impact

- **New files:** `crowdin.yml`, `.github/workflows/crowdin.yml`, `.github/scripts/crowdin/translation-pr.sh` with its test, and `docs/adr/0004-how-clairs-interface-gets-its-translations.md`.
- **Workflows:** the new workflow runs on Linux (`crowdin/github-action` is a Docker action) and adds no macOS job. Its pull requests change only `native/ClairUI/Localizable.xcstrings`, so the merge gate runs its macOS jobs on them, as on any catalog change, and `scripts/check-localization.sh` checks each export. That script also gains a check that the catalog holds no language missing from `"supported"`, so a stale translation pull request can't bring back a language that was taken off.
- **Repository settings (owner):** a GitHub App installed on this repository only, with read and write access to contents and pull requests; a `crowdin` environment limited to `main` holding the App's client ID, its private key and a Crowdin personal access token.
- **Crowdin (owner):** the project's first source file, uploaded by the CLI. Its "skip untranslated strings" export setting is overridden by `crowdin.yml`.
- **Development machine:** the Crowdin CLI, installed from homebrew-core, for shipping a language and for checking the configuration. `docs/building.md` lists it among the development tools.
- **Specs and docs:** `translation-sync` (new), `localization`, `docs/native-window.md`, `docs/building.md`, `CLAUDE.md` and `README.md`'s layout table if it lists root files.
- **Release notes:** none for this change. No user sees a difference until a language ships.
