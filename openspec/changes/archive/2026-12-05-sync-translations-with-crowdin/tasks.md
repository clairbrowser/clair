# Tasks

One pull request implements this change: tasks 1.x to 4.x. Tasks 5.x run after it merges.

## 1. Setup (owner)

- [x] 1.1 Owner: create a Crowdin personal access token with the Projects, Source files & strings, Translations and Translation Status scopes (D4), and authorize the CLI on the development machine with `crowdin login` in their own terminal (D5). Verify that `crowdin config lint` passes in the repository.
- [x] 1.2 Owner: create the GitHub App with read and write access to contents and pull requests, install it on this repository only, and create the `crowdin` environment limited to `main`, with the variable `CROWDIN_APP_CLIENT_ID` and the secrets `CROWDIN_APP_PRIVATE_KEY` and `CROWDIN_PERSONAL_TOKEN` (D4). Verify that `gh api repos/clairbrowser/clair/environments/crowdin` reports custom branch policies (`deployment_branch_policy.custom_branch_policies` is `true`), that `gh api repos/clairbrowser/clair/environments/crowdin/deployment-branch-policies` lists exactly one policy, the branch `main`, and that the App is installed on no other repository.

## 2. Connect the catalog to Crowdin

- [x] 2.1 Write `crowdin.yml` as D1 has it, with an empty `export_languages`. Verify that `crowdin config lint` passes, that `crowdin config sources` lists `native/ClairUI/Localizable.xcstrings` alone, and that `crowdin config translations` resolves to the same path.
- [x] 2.2 Check the project's String Catalog parser settings (D1). Verify that "Import translations" is off.
- [x] 2.3 Upload the catalog by hand (D5): `crowdin upload sources --dryrun`, then `crowdin upload sources`. Verify that Crowdin lists `native/ClairUI/Localizable.xcstrings`, that its string count equals the catalog's entry count, that a string's comment shows as its context, and that the plural strings show their forms.
- [x] 2.4 Add D8's language check to `scripts/check-localization.sh` and extend its test. Verify that the test covers: a catalog with only `en`; a language listed in `"supported"`; a language not listed failing, with the language and its entries named; and a `project.xcproj` with trailing commas. Verify that `shellcheck -S warning` passes, and update the merge gate's description in `docs/native-window.md`.
- [x] 2.5 Prove one round trip without shipping anything: translate two strings into French and one into Brazilian Portuguese in Crowdin by hand, one of them plural, and run `crowdin download -l fr -l pt-BR` with `skip_untranslated_strings`. Verify that the catalog gains entries under `fr` and `pt-BR` for those strings only, with no copy of the English for the rest; that every other field of every entry is unchanged (`scripts/check-localization.sh --derived-data <dir>` after a `ClairUI` build reports only D8's two unlisted languages, `fr` and `pt-BR`, which also proves that check on a real export); whether its top-level `version` and `sourceLanguage` are unchanged; and how the file's layout compares with Xcode's. Add `languages_mapping` if Crowdin wrote `pt_BR` (D2), the formatting step with its script and test if the layout differs, and the top-level check and restore if Crowdin rewrote `version` or `sourceLanguage` (Risks). Record the results in design.md. Then restore the catalog with `git checkout` and delete the test translations in Crowdin.

## 3. The workflow

- [x] 3.1 Add `.github/scripts/crowdin/translation-pr.sh` (D3, D4) and `translation-pr.test.sh` beside it, run by `ci.yml`'s Linux script tests job and listed in `.github/scripts/README.md`. Verify that the test covers: a changed catalog with no open pull request (one commit on the run's `main`, force-pushed, pull request opened); a changed catalog with one open (branch rebuilt, body edited, no second pull request); an unchanged catalog with one open (closed with a comment, branch deleted); an unchanged catalog with none open (nothing happens); a skipped download treated as unchanged; and a working tree with a change outside the catalog failing without pushing. Verify that `shellcheck -S warning` passes.
- [x] 3.2 Add `.github/workflows/crowdin.yml` (D3, D4): the triggers, `permissions: {}`, the `crowdin` environment, the App's token, a checkout without persisted credentials, the guard step that reads `export_languages` with `yq`, one `crowdin/github-action@v3` step with every upload and download flag set explicitly and `push_translations: false`, and `translation-pr.sh` with the pull request's branch, base, title, commit message, body and bot identity. Verify that `actionlint` passes, that no secret is passed through `with:`, that no project id is passed besides `crowdin.yml`'s, and that the pull request's title follows Conventional Commits.
- [x] 3.3 Verify that the merge gate passes on the implementation pull request. (#347: the merge gate passed, and it merged through the queue as 2ea620f.)

## 4. Docs

- [x] 4.1 Update `docs/native-window.md`'s "Localization": add how the sync works, where translators work, the Crowdin and Xcode id table (D2), what a translation pull request is and how it merges, and replace "Adding a language" with D6's steps, including the Changie fragment and taking a language off. Verify that every command it gives runs as written.
- [x] 4.2 Add the Crowdin CLI to "Development tools" in `docs/building.md` (D7), and describe the App and the `crowdin` environment wherever the repository's settings are described. Mark ADR 0004 `accepted`. Update `CLAUDE.md`'s "Text in ClairUI" to say that translations come from Crowdin through the sync's pull request and are never edited by hand, and that shipping a language follows `docs/native-window.md`. Add `crowdin.yml` to `README.md`'s layout if it lists root files. Verify that `openspec validate --all --strict` passes.

## 5. After merging

- [x] 5.1 Start the workflow by hand (`gh workflow run crowdin.yml`). Verify that its log shows the upload, that it changed nothing in Crowdin, that it downloaded nothing and opened no pull request, and that the App's token doesn't appear in the log. (Run 47483677845, and the push run 47483615612 before it: "Shipped languages: none", the upload, no download, "Nothing to do", no pull request; the file kept its one revision of 359 strings; no token in either log. The action logs `could not lock config file //.gitconfig` at start-up, because `user: auto` runs it as the runner's user with `/` as its home; it does no git work with `push_translations: false`, so the warning is harmless.)

Deferred on 2026-12-05, when the owner asked to archive the change, to the first change that adds or changes a string, and not part of this change: when that change merges, the workflow runs on its push, and Crowdin shows the new English with its comment within minutes.

## Workflow follow-up

- The first language ships in its own pull request (D6). Its first sync after merging proves the workflow's download path: a translation made in Crowdin comes back in a pull request opened by the App, the merge gate runs on it, and it shows under `launch-clair.sh --language`. Merging that pull request then proves the stale-pull-request step: the next run finds `main` holding everything and closes nothing, since none is open; a hand-started run while one is open and `main` already has its translations closes it and deletes `l10n_crowdin`.
- After this change's pull request merges, one docs-only pull request ticks the remaining tasks, syncs the delta specs and archives the change.
