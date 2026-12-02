# Tasks

Group 1 is phase 1: the check only, one pull request, no engine build. Group 2 is phase 2, a second pull request that changes the engine key, so build its engine first and push docs afterwards, as `CLAUDE.md` describes. "CI" is the merge gate in `ci.yml`. "The check" is `scripts/check-localization.sh`. `quality.yml` runs on phase 2's branch before merging (`gh workflow run quality.yml --ref <branch>`), since it changes menus the runtime suite drives. D-numbers are `design.md`'s decisions.

Read `design.md` in full before starting. No task changes what an English user reads.

## 1. The merge gate

- [x] 1.1 Add the verbatim check to the check (D4): a `Text(verbatim:` literal with a letter in its own characters fails, naming the file and line. Verify with new cases in `scripts/check-localization.test.sh`: a word fails; "/", a number, an interpolation with signs around it and a value pass; an escape such as `\n` alone passes.
- [x] 1.2 Add the AppKit check to the check (D4), for the forms D4 lists. Verify with new cases in the test file, one failing and one passing for the label, button, alert and assignment forms, and by running the check over `native/ClairUI`: it passes, or what it finds is wording that becomes a lookup in this task, or a false match that narrows the pattern.
- [x] 1.3 Update what the check enforces in `docs/native-window.md`'s "Localization" section, in `CLAUDE.md`'s rule for new strings and in the check's own header. Verify that each names the two new checks and that every file and option they name exists.
- [ ] 1.4 Run the merge gate. Verify that CI passes, the script tests and the check among them.

## 2. The engine's text

- [ ] 2.1 Add `ClairEngineText` and `+textFor:name:` to `native/ClairHost.h`, and answer it in `ClairUIMain` from the catalog, with a comment for each string that says where it shows and, for the notice, to keep `|esc|` (D1, D3). Verify in CI with `EntryPointTests` cases: each text's English, the malware sentence with a name in it, and an unknown value answering with an empty string; and that the check passes with the six strings in the catalog.
- [ ] 2.2 Add `clair::EngineText` to `clair_native_layer.{h,mm}` with the engine's English for each text, used when there is no entry point, no such selector or an empty answer (D1). Call it for the Bookmarks item's two titles, the hidden-pointer notice and the malware alert's two sentences (D3). Verify every Chromium call against the engine workspace's source, and that the engine compiles in 2.4.
- [ ] 2.3 Name the first Space from `clair::EngineText` (D2). First find the earliest caller of `ClairSpaceStore::Get()` in the engine workspace's source and confirm it runs after `StartNativeLayer` sets the entry point; if one runs earlier, move or defer that caller until the entry point is set, since a store made earlier has already saved the English name, and update D2. Verify with the runtime test in 2.5.
- [ ] 2.4 Build the engine with `gh workflow run engine.yml -f ref=<branch>`. Verify that `chromium-engine-<key>` is published and CI's engine check passes.
- [ ] 2.5 Add a runtime test that launches a new installation with `NSDoubleLocalizedStrings` set and finds the first Space named "Home Home" and the Bookmarks menu's first item reading "Bookmark This Page… Bookmark This Page…" (D5), in the shortest group of `quality.yml`'s matrix. Verify with a `quality.yml` run on the branch, and compare the three groups' durations as `CLAUDE.md` asks.
- [ ] 2.6 Update `docs/native-window.md`: the method, the texts it serves, the engine's fallback, and the couldn't-start alert as the one text left in English. Verify that every file and symbol it names exists.
- [ ] 2.7 Run the merge gate, and start `quality.yml` on the branch with the last push. Verify that CI and the quality checks pass.

## Workflow follow-up

- After phase 2's implementation PR merges, one docs-only PR ticks the tasks its last checks verified, syncs the delta specs and archives the change.
