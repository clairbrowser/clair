# Design

## Context

See proposal.md for why, `specs/translation-sync/spec.md` and `specs/localization/spec.md` for the behavior, and [ADR 0004](../../../docs/adr/0004-how-clairs-interface-gets-its-translations.md) for the choice between a workflow, Crowdin's native integration and the ways of choosing what ships.

**Today:**
- **The catalog.** `native/ClairUI/Localizable.xcstrings`, format version 1.1, English source, about 280 entries, every one with a comment. It uses plural `variations`, `substitutions` and, on two entries, `extractionState`. It has no language but English.
- **What Xcode ships.** The build runs `xcstringstool compile` with no `--language`, and that writes an `.lproj` for every language the catalog holds (checked with a scratch catalog holding `fr` and `de`, neither in `"supported"`). `project.xcproj`'s `"supported"` is `["Base"]`.
- **The merge gate's check.** `scripts/check-localization.sh` syncs a copy of the catalog with the build's `.stringsdata` and fails when an entry differs from the committed one, an entry is missing or extra, or an entry has no comment. It compares entries, not bytes, and a missing translation fails nothing.
- **The Crowdin project.** "Clair Browser", id 951307, file-based, source `en`, 12 targets: `fr`, `es-ES`, `de`, `it`, `ja`, `ko`, `nl`, `pl`, `ru`, `zh-CN`, `zh-TW`, `pt-BR`. No files. Its "skip untranslated strings" export setting is off, and it has no language mapping.
- **What Crowdin writes.** The owner's FrontRow app syncs a String Catalog with Crowdin. Its catalog uses Xcode's identifiers as language keys (`es`, `sv`, `zh-Hans`, `zh-Hant`), keeps comments, and marks translations `translated`. With "skip untranslated strings" off, every gap holds a copy of the English marked `new` (75 of them).
- **Bots that open pull requests.** `engine-update.yml` acts as a GitHub App from the `engine-update` environment, checks out with `persist-credentials: false`, and commits as the App's bot user.

## Goals / Non-Goals

**Goals:**
- Turning a language on is a change to two lists, one in `crowdin.yml` and one in `project.xcproj`, and a download.
- Nothing about the sync lives only in Crowdin's settings: the file pattern, the languages, the export options and the schedule are in the repository.
- A bad export fails the merge gate before it can merge.

**Non-Goals:**
- Normalizing Crowdin's output to Xcode's byte layout unless the first round trip shows it differs (see Risks).
- Uploading translations from the repository to Crowdin. Crowdin is where translations are made; the catalog only receives them.
- Crowdin branches. The project tracks `main` only.

## Decisions

### D1. `crowdin.yml` describes one multilingual file

```yaml
"project_id": "951307"
"api_token_env": "CROWDIN_PERSONAL_TOKEN"
"base_path": "."
"preserve_hierarchy": true
"export_languages": []
"files": [
  {
    "source": "/native/ClairUI/Localizable.xcstrings",
    "translation": "/native/ClairUI/Localizable.xcstrings",
    "multilingual": true,
    "skip_untranslated_strings": true
  }
]
```

- **`multilingual: true` and `translation` equal to `source`**, as FrontRow's and Crowdin's documentation have it: a String Catalog holds every language, so the download writes back into the source file.
- **`project_id` is committed.** It isn't a secret, and committing it leaves the workflow one secret to read. `api_token_env` names the only credential, so the CLI reads it from the environment locally and in CI.
- **`preserve_hierarchy: true`** makes the file's path in Crowdin `native/ClairUI/Localizable.xcstrings`. Without it, Crowdin strips the common parent and the file lands at its root, which works today but would collide if a second catalog ever joined it.
- **`skip_untranslated_strings: true`** overrides the project's setting for every download, so a gap has no entry, shows English through the lookup, and stays visible in Xcode's catalog editor. The project setting is left alone, since the configuration file wins and is the one under review.
- **`update_option` is left unset.** When a string's English changes, Crowdin drops its translations, so the string shows English until it is translated again, rather than shipping a translation of the old sentence. Changing a comment doesn't change the string in Crowdin, so it keeps its translations. *Alternative:* `update_as_unapproved`, which keeps the old translations. Rejected: the project exports unapproved translations, so a stale sentence would ship.
- **The String Catalog parser's "Import translations" stays off.** Once a language ships, the catalog the workflow uploads holds its translations; importing them would only write Crowdin's own translations back over themselves, or, after a hand edit to the catalog, overwrite a translator's work. Checked on 2026-12-04: the project has no custom file format settings, and Crowdin imports a String Catalog's translations only when that setting is selected in one, so it is off.

### D2. `export_languages` is the list of shipped languages, in Crowdin's ids

`export_languages` takes Crowdin's language ids (`es-ES`, `zh-CN`, `pt-BR`), while the catalog and `"supported"` use Xcode's (`es`, `zh-Hans`, `pt-BR`). Crowdin maps one to the other when it writes the catalog, as FrontRow's shows. `docs/native-window.md` gets the table for the project's 12 languages:

| Language | Crowdin id | Xcode id |
|---|---|---|
| French | `fr` | `fr` |
| Spanish | `es-ES` | `es` |
| German | `de` | `de` |
| Italian | `it` | `it` |
| Japanese | `ja` | `ja` |
| Korean | `ko` | `ko` |
| Dutch | `nl` | `nl` |
| Polish | `pl` | `pl` |
| Russian | `ru` | `ru` |
| Chinese Simplified | `zh-CN` | `zh-Hans` |
| Chinese Traditional | `zh-TW` | `zh-Hant` |
| Brazilian Portuguese | `pt-BR` | `pt-BR` |

Crowdin lists `pt_BR` as Brazilian Portuguese's macOS locale, with an underscore, where Xcode writes `pt-BR`. FrontRow has no Brazilian Portuguese to show which Crowdin writes. Task 2.5's export (2026-12-05) settled it: Crowdin writes `pt-BR`, as Xcode does, so the file group needs no `languages_mapping`.

*Alternative:* the languages as Crowdin project targets alone (ADR 0004's second option). Rejected there.

### D3. One workflow, one job: upload, then download what's listed

`.github/workflows/crowdin.yml`, on `ubuntu-latest` (`crowdin/github-action` is a Docker action), started:
- on push to `main` touching `native/ClairUI/Localizable.xcstrings`, `crowdin.yml` or the workflow itself;
- daily, on a schedule at an odd minute, as `engine-update.yml` does;
- by hand (`workflow_dispatch`).

Each run uploads the catalog, downloads the listed languages into the checkout and then updates the pull request. The upload and download are one `crowdin/github-action@v3` step with every flag set explicitly: `upload_sources: true`, `upload_translations: false`, `download_translations` from the list, and `push_translations: false`, so the action never touches git. Running both on every trigger is what keeps an open pull request on the current English (the spec's "The English changes while a pull request is open"): a merge that changes the catalog re-uploads it and rebuilds the pull request on the new `main`. Without that, the open pull request would carry the old catalog's entries, and the merge gate would fail it in the queue.

A step before it reads the list with `yq` (installed on GitHub's Ubuntu images) and sets `download_translations` to `false` when it is empty. That guard is what makes "No language listed" hold: the CLI may treat an empty `export_languages` as no limit, and the guard doesn't depend on which.

A step after it, `.github/scripts/crowdin/translation-pr.sh` run as the App, owns the pull request. It reads `git status` on the catalog right after the download, in the same checkout of the run's `main`:
- **The catalog changed:** it commits the catalog alone on top of the run's `main` as the App's bot user, force-pushes that commit to `l10n_crowdin`, and opens the pull request, or edits the open one's body.
- **The catalog didn't change, or the guard skipped the download:** it closes any open pull request from `l10n_crowdin` with a comment saying why, and deletes the branch.

That makes "An open translation pull request matches the latest sync" hold in every case: after a run, `l10n_crowdin` is either one commit on the current `main` holding exactly this download, or gone. *Alternative:* the action's own git half (`push_translations: true`, `create_pull_request: true`) plus a step that closes a stale pull request. Rejected: the action pushes nothing when its download changes nothing, so a stale pull request stays open; and a later step can't tell from the working tree whether the action pushed, since the action may restore the original checkout. Doing the git work in our own script decides from the download itself, and the script gets a test.

`concurrency: crowdin` with `cancel-in-progress: false` queues runs, since Crowdin builds one export per project at a time and a run that waits more than 10 minutes for another's build fails.

*Alternatives:* split upload (on push) from download (on a schedule), as the action's recipes suggest. Rejected: a push that changes the catalog needs the download anyway, to rebuild an open pull request, so the split only adds a second job. A schedule more often than daily: rejected, because each force-push restarts the merge gate's macOS jobs, and translations aren't urgent.

### D4. The pull request is the App's, on `l10n_crowdin`

- **A dedicated GitHub App**, installed on this repository only, with read and write access to contents and pull requests. A pull request opened with `GITHUB_TOKEN` starts no workflows, so it could never pass the required merge gate. *Alternative:* reuse the engine update App. Rejected: one identity for two unrelated bots, and a leaked key would reach both.
- **A `crowdin` environment limited to `main`** holds `CROWDIN_APP_CLIENT_ID` (a variable), `CROWDIN_APP_PRIVATE_KEY` and `CROWDIN_PERSONAL_TOKEN` (secrets). Only `main`'s runs of this workflow reach it, never a pull request's job.
- **The checkout uses `persist-credentials: false`**, and `translation-pr.sh` pushes and calls `gh` with the App's token; a push or pull request made as the Actions bot starts no checks. Commits are authored by the App's bot user, found as `engine-update.yml` finds its own. The Crowdin step gets only the Crowdin token.
- **The job's own token gets no permissions** (`permissions: {}`): the App's token does all the writing.
- **The pull request:** branch `l10n_crowdin`, base `main`, title and commit message `chore(l10n): update translations from Crowdin`. The title becomes the squash commit, so it follows Conventional Commits. The body says the pull request is generated, which languages it carries, and that it merges like any other once its checks pass. `chore` because routine updates add no release note (D6).
- **The Crowdin token** is a personal access token of the owner's with the Projects, Source files & strings, Translations and Translation Status scopes, not a `crowdin login` token, which expires after 30 days.

### D5. The first upload is by hand

Before the workflow exists, the implementation runs the CLI's gates against the project from the development machine, in order: `crowdin config lint`, `crowdin config sources`, `crowdin config translations`, `crowdin upload sources --dryrun`, then `crowdin upload sources`. The owner authorizes the CLI with `crowdin login` in their own terminal, so the token never passes through anything that could log it. After that, the workflow's first run finds the file in place and only updates it.

### D6. Shipping a language

One pull request, by hand:
1. Add the language's Crowdin id to `export_languages`, and its Xcode id to `"supported"` in `native/ClairUI.xcodeproj/project.xcproj`.
2. `crowdin download` to bring its translations into the catalog.
3. Build `ClairUI`; the catalog check passes.
4. Run the doubled-strings pass and look at the app under `tests/probe/launch-clair.sh --language <id>`.
5. Add a Changie fragment (`added`: Clair's interface is available in that language).

From then on, the language rides the sync. Routine translation pull requests carry no fragment: a translation filling a gap in a language that already ships doesn't change what a user can do, and a fragment for every sync would bury the release notes. Taking a language off reverses the two list entries and removes its entries from the catalog, in one pull request with a `removed` fragment.

### D7. The CLI on the development machine

`brew install crowdin`, from homebrew-core. Crowdin's own tap, `crowdin/crowdin`, needs `brew trust`, and homebrew-core has the same CLI 5. `docs/building.md` lists it among the development tools, for shipping a language and checking the configuration, not for routine work.

### D8. The merge gate checks the catalog's languages against `"supported"`

`scripts/check-localization.sh` gets one more check: every language key in the catalog's `localizations` must be the development language (`en`) or listed in `"supported"` in `project.xcproj`. Otherwise it fails and names the language and the entries that hold it.

The sync alone can't guarantee that a removed language stays out. If German is taken off while a translation pull request is open and the next sync fails, that pull request can still carry a German translation on an entry the removal didn't touch, merge without a conflict, and ship, since Xcode compiles every language in the catalog. The merge gate sees the merged result in the queue, so it catches that, a hand edit, and a mistyped language in one place. *Alternatives:* compare against `export_languages`. Rejected: it uses Crowdin's ids, so the check would need D2's mapping table and would break when Crowdin adds a mapping. `"supported"` uses Xcode's ids, the same as the catalog's keys, and D6 changes both lists in the same pull request. Checking that the two lists agree is left to that pull request's review.

`project.xcproj` allows trailing commas, so the check reads `"supported"` with a parser that tolerates them, and its test covers that.

## Risks / Trade-offs

- **[Crowdin writes the catalog in its own layout]** → The merge gate compares entries, so a different indentation or key order passes, but Xcode would rewrite the file on the next build, and a later code change would carry that noise. Task 2.5's export (2026-12-05) kept Xcode's layout byte for byte: its diff against the catalog was only the added translations, so the workflow needs no formatting step. If a later export differs, the translation pull request's diff shows it.
- **[Crowdin drops or changes a field in an entry]** (`extractionState`, `substitutions`, a plural's `state`) → `check-localization.sh` fails the translation pull request, because the synced entry no longer equals the committed one. Task 2.5's export changed no field of any entry beyond the added translations (`check-localization.sh` after a `ClairUI` build reported only the two unlisted languages), and the gate catches it on every later sync.
- **[Crowdin changes the file's top-level fields]** (`version`, `sourceLanguage`) → the gate compares only `strings`, so it wouldn't notice. FrontRow's Crowdin-synced catalog is at `version` 1.0 where Clair's is 1.1, so a downgrade is plausible. Task 2.5's export kept both (`version` 1.1, `sourceLanguage` `en`), so no extra check is added; a later change to either shows in the translation pull request's diff.
- **[A Crowdin outage or an expired token]** → The workflow fails and nothing else does: translations wait, and builds, merges and releases go on. The failed run is the signal.
- **[The pull request goes stale]** if a sync fails after a catalog change merges → the merge gate fails it in the queue. The next successful sync rebuilds it; a hand-started run does the same at once.
- **[A translator writes a format specifier wrong]** (`%@` dropped, `%lld` turned into `%d`) → Crowdin's QA checks flag placeholders, but a translation can still be saved. The string would format wrongly at runtime. It's a gap the merge gate doesn't check today; adding a check for it is outside this change.
- **[Force-pushes restart checks]** → at most once a day plus once per catalog merge, each a few minutes of hosted macOS time.

## Migration Plan

1. Owner: create the App and the `crowdin` environment, and set its variable and secrets.
2. Upload the catalog by hand (D5).
3. Merge the change: the workflow's first push run uploads again (no change) and downloads nothing.
4. Ship the first language with D6, which proves the download path end to end.

Rollback: delete the workflow. The catalog keeps the translations it has; Crowdin keeps its project.

## Open Questions

- Which language ships first, and when. That is the first D6 pull request, not part of this change.
