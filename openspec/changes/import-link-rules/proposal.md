# Proposal

## Why

Arc's Air Traffic Control and Dia's Link Rules are what make several Spaces worth having for many people: a Meet link opens in Work, a Spotify link in Personal. Clair's import (`browser-import`) brings their Spaces over but leaves their rules behind, so they have to rebuild every rule by hand, and Arc stops working on 2026-12-22. Dia has also changed its rules since Clair copied them: Dia 1.58.2 offers "domains matching" in place of "this exact URL", and its most common rules are per domain. Clair can't express those, so it can't import them faithfully.

## What Changes

- **Dia's match options:** the Link Rules dialog offers, in Dia's order, "URLs containing", "URLs starting with" and "domains matching", as Dia 1.58.2 does.
  - **"domains matching"** (new) matches a link whose host is the domain or one of its subdomains, over `http` or `https`. Its field shows a domain only: a URL typed or carried over from another option becomes its host.
  - **"URLs starting with"** always holds a full URL: a text without a scheme gets `https://`, as soon as the option is chosen or the field is left, and the scheme then counts when matching.
  - Each option has Dia's placeholder: none for "URLs containing", `https://example.com/path` for "URLs starting with" and `example.com` for "domains matching".
  - **BREAKING:** "this exact URL" goes. Rules stored with it are dropped. Clair hasn't been released, so nothing migrates.
- **Importing link rules:** an import from Arc or Dia brings the rules that point at the Spaces it imports.
  - Arc's routes that open in a specific Space come over as "URLs containing" rules. Routes to Little Arc or the most recent Space, and Arc's default destination, don't, since Clair already opens unmatched links in the most recent window.
  - Dia's rules come over with their own option, from its encrypted `external_link_rules.db`, read with the "Dia Safe Storage" key that the import already asks for.
  - Imported rules follow Clair's own, in the source's order, so Clair's existing rules keep winning. A rule whose option and text Clair already has is skipped and counted as already in Clair.
  - Arc's and Dia's second step lists "Link Rules", and the summary counts them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `link-rules`: the match options become Dia's current three. "domains matching" is added and "this exact URL" removed. "URLs starting with" texts always carry a scheme, each option reads and rewrites its text as Dia's does, and the rows' placeholders follow Dia.
- `browser-import`: Arc's and Dia's link rules come over with their Spaces, listed on the second step, counted in the summary and skipped on a repeat import.

## Impact

- `native/ClairHost.h`: **BREAKING** for the contract. `ClairLinkRuleMatch` loses `Exact` and gains `Domain`, and the host gains a call that returns a text as an option keeps it. The engine key changes, so this needs an engine build.
- `engine/overlay/chrome/browser/clair/clair_link_rule_store.{h,mm}`: the domain match, prefix texts read with their scheme, and the stored match `"domain"`; `"exact"` is no longer read.
- `engine/overlay/chrome/browser/clair/clair_importer.mm`: appends a plan's link rules once its Spaces exist, and counts them.
- `native/ClairUI/LinkRulesLogic.swift`, `LinkRulesDialog.swift`: the options, placeholders and text rewriting.
- `native/ClairUI/Import/`: an Arc routing reader, a Dia rules reader, the plan's `linkRules`, the "Link Rules" item and summary line, and fixtures.
- `tests/runtime/ClairRuntimeTests/LinkRulesTests.swift` and the import tests: the new options and the imported rules.
- A Changie fragment (user-facing).
