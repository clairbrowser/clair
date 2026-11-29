# Tasks

Groups 1 and 2 change the engine key, so build the engine first and push docs afterwards, as `CLAUDE.md` describes. "CI" is the merge gate in `ci.yml`. "By hand" means launching a test build of the branch with `tests/probe/launch-clair.sh` and comparing it with `dia-reference/`, whose README indexes the screenshots and lists Dia's text rewriting; don't re-probe Dia for what they already show. `quality.yml` runs on the branch before merging (`gh workflow run quality.yml --ref <branch>`), since the change alters a dialog the runtime suite drives. D-numbers are `design.md`'s decisions.

Suggested order: 1, then 2 and 3 in parallel. Group 3 can start in `ClairUI` against `FakeHost` as soon as 1 is done, while the engine builds. Then 4 and 5.

Read `design.md` in full before starting. Verify every Chromium call it names against the engine workspace's source before using it, and update the design if one differs.

## 1. Contract and fakes

- [ ] 1.1 In `native/ClairHost.h`, change `ClairLinkRuleMatch` to `Contains`, `Prefix`, `Domain`, replace `isValidLinkRuleText:` with `isValidLinkRuleText:forMatch:`, and add `linkRuleText:forMatch:` (D6), documented as the header documents the rest. Update `ClairHostObjCxxTests.mm`. Verify that it compiles and passes in CI.
- [ ] 1.2 Give `FakeHost` Swift mirrors of D5's reading for each option and D6's rewriting, using `URLComponents`. Verify with new cases in `SettingsTests` in CI covering every row of `dia-reference/README.md`'s rewriting table.

## 2. Engine

- [ ] 2.1 In `clair_link_rule_store.{h,mm}`, replace `kExact` with `kDomain` and store it as `"domain"`, so `"exact"` is no longer read. Read prefix texts with their scheme, adding `https://` to one without, and add the domain reading and matching (D5). Verify with the runtime tests in 3.4: every scenario of `link-rules`' "Link rules", "Match options" and "Texts without a scheme".
- [ ] 2.2 Implement D6's two calls in `ClairChromiumHost` on the store's reading. Verify with the runtime tests in 3.4: the dialog shows the rewritten texts of "Texts as each option keeps them".
- [ ] 2.3 Add `ClairLinkRuleStore::Append`. In `clair_importer.mm`, read the plan's `linkRules`, resolve each to a Space after the Spaces are made, skip and count repeats, append the rest, and add `linkRules` to the summary counts (D4). Verify with the runtime tests in 4.4.
- [ ] 2.4 Build the engine with `gh workflow run engine.yml -f ref=<branch>`. Verify that `chromium-engine-<key>` is published and CI's engine check passes.
- [ ] 2.5 Update `docs/native-window.md`'s "Link rules" section: the three options, the domain match, prefix texts with a scheme, the rewriting call and the import's append. Verify that every file and decision it names exists.

## 3. Link Rules dialog

- [ ] 3.1 In `LinkRulesLogic.swift`, set the menu order and titles, add per-option placeholders, rewrite a row's text on choosing an option and on Done, check validity per option, and compare rewritten texts for duplicates and unsaved edits (D7). Verify with new cases in `SettingsTests` in CI, one for each scenario of "Link rule rows", "Link rule placeholders", "Texts as each option keeps them" and "Link rule errors", and update the existing `.exact` cases.
- [ ] 3.2 In `LinkRulesDialog.swift`, show each option's placeholder and rewrite the text when the field ends editing (D7). Check it by hand against `dia-reference/` 02 to 09. Verify that the popup, placeholders and rewriting match them.
- [ ] 3.3 Update `docs/native-window.md`'s dialog paragraph for the options and rewriting. Verify that it names only existing types.
- [ ] 3.4 In `tests/runtime/ClairRuntimeTests/LinkRulesTests.swift`, replace the "this exact URL" cases with "URLs starting with" ones, and add domains matching (subdomains, `notgoogle.com`, a host only in the query), the `http` link against an `https` prefix, a stored `"exact"` rule dropped at launch, and the dialog's rewriting. Verify with a `quality.yml` run on the branch.

## 4. Import

- [ ] 4.1 Add `ArcLinkRoutingReader` (D1) and an Arc `StorableLinkRouting.json` fixture with routes to a Space, to a Space of a second profile, to the most recent Space, to Little Arc, and with an unknown match kind. Verify with unit tests in CI that only the Space routes come over, in order, with their Arc Space IDs.
- [ ] 4.2 Add `DiaLinkRulesReader` (D2): the `global/external_link_rules` key, the query in `rowid` order, the scope mapping, and Space resolution through the sidebar read's `spaces`. Add a fixture built with `ImportFixtures`' SQLCipher writer, holding every scope and a shared-folder Space. Verify with unit tests in CI, including an unreadable database and an unticked profile.
- [ ] 4.3 Add `ImportPlan.linkRules` and fill it in `ChromiumFamilySource.makePlan` for Arc and Dia (D3). Add `ImportItemKind.linkRules` to the Arc and Dia descriptors, and the summary line to `ImportFlow`. Verify with unit tests in CI: the plan's JSON, the second step's lists ("Arc's list", "Dia's list"), and the summary.
- [ ] 4.4 Add rules to the Arc and Dia fixture homes in `tests/runtime/` and extend the import tests. Check the Link Rules dialog after an import, a routed link from another app, the summary counts, a second import counting every rule as already in Clair, an unticked profile, and a denied keychain. Verify with a `quality.yml` run on the branch.

## 5. Release notes and integration

- [ ] 5.1 Add a Changie fragment (`changie new`): link rules gain "domains matching", and "this exact URL" is removed; importing from Arc or Dia brings their link rules. Verify that it's in the PR.
- [ ] 5.2 Run the merge gate, and start `quality.yml` on the branch with the last push. Verify that CI and the quality checks pass.

## Workflow follow-up

- After the implementation PR merges, one docs-only PR ticks the tasks its last checks verified, syncs the delta specs and archives the change.
- After archiving, delete the temporary probe output in `build/probe/dia-lr/`. Keep `dia-reference/`, which moves into the archive with the change.
