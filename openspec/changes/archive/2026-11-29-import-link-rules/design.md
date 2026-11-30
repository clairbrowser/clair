# Design

"`add-link-rules` D*n*" and "`add-browser-import` D*n*" below are decisions in those changes' archived `design.md`.

## Context

See proposal.md for why, and `specs/link-rules/spec.md` and `specs/browser-import/spec.md` for the behavior.

**Clair today:**
- **Rules.** `ClairLinkRuleStore` (`engine/overlay/chrome/browser/clair/clair_link_rule_store.{h,mm}`) keeps the rules in Local State's `clair.link_rules`, each with `match` (`"contains"`, `"exact"` or `"prefix"`), `text` and a Space ID. It drops a rule with an unknown match, an invalid text, an unknown Space, or a match and text already seen (`add-link-rules` D1, D3).
- **Matching.** It reads a text by prefixing `https://` when it has no scheme and parsing it with `GURL`; such a text is *scheme-free*, and its rule matches `http` and `https` alike. "contains" uses the raw text (`add-link-rules` D3).
- **The dialog.** `LinkRulesState` (`native/ClairUI/LinkRulesLogic.swift`) holds the rows and checks them on Done through `-[ClairHost isValidLinkRuleText:]`. It doesn't rewrite texts.
- **The import.** `ClairUI` reads each source into an `ImportPlan`, sent as JSON to `-[ClairHost applyImportPlan:progress:completion:]`. `clair_importer.mm` then creates profiles and Spaces by name, writes everything else and returns per-kind counts (`add-browser-import` D1, D3, D8). Dia's `tabs.db` files are decrypted in memory by `DiaSidebarReader` with a key derived from "Dia Safe Storage" and a per-database label (`add-browser-import` D5).

**What the sources keep**, read on this Mac on 2026-11-29 (Arc 1.174.3, Dia 1.58.2; `dia-reference/README.md`):

- **Arc**, `~/Library/Application Support/Arc/StorableLinkRouting.json`, plain JSON, app-wide:
  ```json
  { "version": 1,
    "rules": [ { "id": "…",
                 "sourceComponents": [ { "id": "…", "componentType":
                     { "urlMatch": { "_0": { "contains": {} }, "_1": "meet.google.com" } } } ],
                 "destination": { "space": { "_0": { "space": { "_0": "<Space ID>" } } } } } ],
    "defaultDestination": { "littleArc": { "_0": { "mostRecent": {} } } } }
  ```
  - Other destinations seen: `{"space": {"_0": {"mostRecent": {}}}}` and `{"littleArc": {"_0": {"mostRecent": {}}}}`.
  - Every condition the owner could make was `urlMatch` `contains`, and Arc's popup offers no app condition.
  - Space IDs are the `id`s of `StorableSidebar.json`'s Spaces, which `ArcSidebarReader` already reads with their profiles.
- **Dia**, `~/Library/Application Support/Dia/User Data/external_link_rules.db` (`-wal`), app-wide, SQLCipher 4 as `tabs.db`. Its key label is `global/external_link_rules`, found in Dia's binary beside `global/sync-identity-seed` and confirmed by decrypting it.
  ```sql
  CREATE TABLE external_link_destination_rules (
    host TEXT NOT NULL, match_scope TEXT NOT NULL, space_id TEXT NOT NULL,
    PRIMARY KEY (host, match_scope));
  ```
  - `match_scope` is `url_contains`, `url_starts_with` (text stored with its scheme, such as `https://d2.example/start`) or `host_and_subdomains` (a bare domain). Dia's `mergeExactHostRules` migration turned the older `exact_host` into `host_and_subdomains`.
  - There's no position column. The dialog lists rows in `rowid` order, which is the order they were added.
  - `space_id` is a `spaces.id` in some profile's `tabs.db`, so the two Spaces of a shared data folder have distinct IDs.

## Goals / Non-Goals

**Goals:**
- Clair's rules mean what Dia's do, so Dia's rules import without loss.
- The engine stays the one judge of what a text means: the dialog's rewriting, its validation and the store all use `GURL`.

**Non-Goals:**
- Arc's default destination and Little Arc (`add-link-rules` non-goals).
- Rules by source app. Arc's current UI no longer offers them.
- Dia's routing toasts and automatically created rules (`incoming_link_rule_auto_created`).
- Importing rules from Chrome or Safari, which have none.

## Decisions

### D1. Arc's routes: `ArcLinkRoutingReader`

A new reader in `native/ClairUI/Import/`, beside `ArcSidebarReader`, reads `StorableLinkRouting.json` with `JSONSerialization`. It returns rules in file order, each with Arc's Space ID, for routes that:
- have exactly one source component, a `urlMatch` whose kind is `contains`, with a non-empty text; and
- have `destination.space._0.space._0` as a Space ID.

Every other route is left out without a note, since the summary lists nothing that wasn't imported. That covers `mostRecent`, `littleArc`, any other match kind, any other component, and several components. `defaultDestination` is ignored.

A missing or unparseable file yields no rules, and the rest of the import goes on ("Unreadable link rules").

*Alternative:* mapping a route to the most recent Space as a rule with no Space. Rejected: a rule without a Space is what having no rule already does.

### D2. Dia's rules: `DiaLinkRulesReader`

It reuses `DiaSidebarReader`'s key derivation and in-memory decryption (`rootKey`, `databaseKey`, `decrypt(database:key:)`, `MemoryDatabase`):

- **Key.** `databaseKey(rootKey:label: "global/external_link_rules")`, from the same "Dia Safe Storage" secret the sidebar read already holds. The keychain is asked once, as today.
- **Query.** `SELECT host, match_scope, space_id FROM external_link_destination_rules ORDER BY rowid`, only after `PRAGMA quick_check`, and only when the table has those columns. Otherwise the reader returns no rules.
- **Match.** `url_contains` becomes contains, `url_starts_with` prefix, and `host_and_subdomains` and the legacy `exact_host` become domain. Any other scope is left out.
- **Space.** The sidebar read already opens every ticked profile's `tabs.db`. It now also returns each `spaces.id` with its folder and title, so a rule resolves to `(profile folder, Space title)`. A rule whose `space_id` isn't in a ticked profile is left out.

`DiaSidebarReader` keeps one decryption path; the new reader is a few lines on top of it.

### D3. Rules in the plan

`ImportPlan` gains a top-level, ordered `linkRules`. It isn't per profile, because Arc's and Dia's rules are app-wide and their order crosses profiles:

```json
"linkRules": [
  { "match": "contains" | "prefix" | "domain", "text": "…",
    "profile": "<source profile key>", "space": "<Space name in the source>" } ]
```

- `profile` is a `Profile.sourceKey` in the same plan, and `space` the name its Space came over with. Arc's Space IDs resolve through `ArcSidebarReader`'s Spaces and their profiles; Dia's through D2.
- `ImportItemKind` gains `.linkRules` ("Link Rules", symbol `arrow.triangle.branch`), listed by the Arc and Dia descriptors only, after Extensions.
- The plan's `version` stays 1. `ClairUI` and the engine ship together, and the field is optional.

### D4. The engine appends them

`clair_importer.mm` handles `linkRules` once every profile is done, just before the summary. The import runs each profile through all its steps, extension installs included, before the next, so this is the first point at which every profile's Spaces exist. As each profile's Spaces are made, it records them by the plan profile's `sourceKey` and the planned Space's name.

1. For each rule, it finds the Clair Space recorded for its plan profile and Space name: the one the import created, or the existing Space of that name it merged into (`add-browser-import` D8 step 2). A rule that doesn't resolve, such as one whose profile couldn't be imported, is skipped, as is one whose text its option doesn't accept (D5).
2. A rule whose match and text equal an existing Clair rule's, or an earlier imported one's, is counted as already in Clair. Equality uses the texts as D6 reads them, so `example.com` and `example.com ` are the same.
3. `ClairLinkRuleStore::Append(rules)` adds the rest after the existing ones and saves once. The store's existing checks drop anything invalid.
4. The summary JSON gains `linkRules` in its imported and already-in-Clair counts. `ImportFlow`'s summary lines gain ("link rule", "link rules").

*Alternative:* writing the rules from `ClairUI` with `replaceLinkRules:` once the import returns. Rejected: `ClairUI` doesn't know which Space IDs the import created or merged into, and the summary would need a second source of counts.

### D5. Matching

In `clair_link_rule_store.mm`, with `LinkRuleMatch` becoming `{kContains, kPrefix, kDomain}`:

- **contains:** unchanged (`add-link-rules` D3). It uses the raw text, compared in lower case against the link's comparison form, without the scheme when the text has none.
- **prefix:** the text is read with its scheme. A stored or imported text without one gets `https://` when it's read, so the rule always has a scheme (`link-rules` "Texts without a scheme"). It matches when the link's spec, without its fragment, starts with the text's canonical spec. `GURL` lowercases the host and gives a bare domain its `/`, so `https://example.com` doesn't match `https://example.com.evil.net`.
- **domain:** the text is read as `GURL("https://" + text)`. It's valid when that gives an `http(s)` URL whose host is non-empty, is not an IP address, and is the whole text once lowercased: no scheme, path, port, query or user. It matches an `http` or `https` link whose host equals the domain or ends with `.` + domain.
- **Stored form.** `match` is stored as `"contains"`, `"prefix"` or `"domain"`. `"exact"` is no longer read, so the store drops such a rule at load and stops writing it at the next save (`link-rules` "A rule stored with a removed option").

### D6. The contract: one reading of a text

`native/ClairHost.h`:

```objc
typedef NS_ENUM(NSInteger, ClairLinkRuleMatch) {
  ClairLinkRuleMatchContains = 0,
  ClairLinkRuleMatchPrefix = 1,
  ClairLinkRuleMatchDomain = 2,
} NS_SWIFT_NAME(LinkRuleMatch);

// in ClairHost
// The text as `match` keeps it (link-rules "Texts as each option keeps them"):
// prefix adds https:// to a text without a scheme and canonicalises it;
// domain reduces a URL to its host; otherwise, or when the text doesn't
// read, it is returned trimmed and unchanged.
- (NSString *)linkRuleText:(NSString *)text forMatch:(ClairLinkRuleMatch)match
    NS_SWIFT_NAME(linkRuleText(_:for:));
// Replaces -isValidLinkRuleText:. Validity now depends on the option (D5).
- (BOOL)isValidLinkRuleText:(NSString *)text forMatch:(ClairLinkRuleMatch)match
    NS_SWIFT_NAME(isValidLinkRuleText(_:for:));
```

- Both are in the engine, on `GURL`, beside D5's reading, so the dialog shows exactly what the store keeps. `FakeHost` mirrors them with `URLComponents` for unit tests, as it does today (`add-link-rules` D4).
- The values are renumbered with no gap. Nothing persists the raw values: the store keeps strings, and Clair isn't released.

### D7. The dialog

`LinkRulesLogic.swift` and `LinkRulesDialog.swift`:

- **Options.** `LinkRuleMatch.menuOrder` is `[.contains, .prefix, .domain]`, titled "URLs containing", "URLs starting with" and "domains matching".
- **Placeholders.** A new `LinkRuleMatch.placeholder`: `nil`, `"https://example.com/path"` and `"example.com"`. `LinkRulesState.placeholder` goes.
- **Rewriting.** Choosing an option replaces the row's text with `host.linkRuleText(text, for: match)`. So does the field ending editing (Tab, a click elsewhere, Return), through the field's focus change. An empty field stays empty, so choosing an option on a new row adds nothing, as in `04-dia-starts-with-placeholder.jpg`.
- **Done.** It rewrites every row the same way before its checks (`add-link-rules` D5), so a row still being edited is saved as it would show. The duplicate check compares rewritten texts. The validity check calls `isValidLinkRuleText(_:for:)`.
- **Unsaved edits.** A rewrite counts as an edit only when it changes the text. Opening the dialog on stored rules, which are already in their kept form, starts with no edits.

### D8. Privacy

Nothing new is read before Import (`browser-import` "Import privacy"). `StorableLinkRouting.json` and `external_link_rules.db` are read when the plan is made, after Import. Dia's is decrypted in memory, and its plaintext is zeroed when done, as for `tabs.db` (`add-browser-import` D5). Neither file is copied into the import's private folder: the plan carries the rules themselves.

### D9. Tests

- **Unit (`ClairUITests`):**
  - an Arc `StorableLinkRouting.json` fixture with every destination and condition seen, plus an unknown match kind;
  - a Dia `external_link_rules.db` fixture built with `ImportFixtures`' SQLCipher writer and the new label, with every scope and a shared-folder Space;
  - the plan's `linkRules` order and Space names;
  - `LinkRulesState`'s rewriting, placeholders and Done against `FakeHost`.
- **Runtime (`tests/runtime/`):**
  - `LinkRulesTests` replaces its "this exact URL" cases with "URLs starting with" ones, and adds domains matching, the `http` versus `https` prefix case, and the dialog's rewriting;
  - the import tests add rules to the Arc and Dia fixture homes and check the dialog's list, the routed links and the summary counts, including a second import.

## Risks / Trade-offs

- **[Dia renames the table or the key label]** → The reader returns no rules and the import goes on ("Unreadable link rules"). The label and schema are pinned in the fixtures, so a Dia update that changes them shows up as an import test against a real Dia, not a crash.
- **[Arc rules of a kind Clair never saw]** → D1 imports only the shape it knows and skips the rest, silently, like the other skipped Arc features.
- **["URLs starting with" no longer matches `http` for an `https` text]** → It follows the scheme the user sees in the field. A user who needs both adds a rule for each, or uses "domains matching".
- **[Dropping "this exact URL" loses a user's rules]** → Clair isn't released (no migration, per the owner). An exact URL is now a "URLs starting with" rule, which also matches pages below it.
- **[Rewriting surprises a user mid-edit]** → It only runs on choosing an option or leaving the field, never while typing, as Dia does.

## Migration Plan

No data migration: `"exact"` rules are dropped at load. The engine key changes (`ClairHost.h`, `clair_link_rule_store.mm`, `clair_importer.mm`), so the implementation PR needs an engine build before its checks pass. A rollback to an older Clair drops `"domain"` rules, which it can't read.
