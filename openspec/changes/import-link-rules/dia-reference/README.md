# Link Rules in Dia 1.58.2: reference screenshots

Probed on 2026-11-29 in Dia 1.58.2 (`company.thebrowser.dia`) with
`tests/probe/`, at 2 px per point, on the owner's test rules. Every edit was
discarded, so Dia's stored rules didn't change. The dialog's layout and
measurements are unchanged from `add-link-rules`'s `dia-reference/`; these
show only what changed since Dia 1.57.1: the match options, the placeholders
and how a row's text is rewritten.

Keep these screenshots: they stay with the change when it's archived.

| File | Shows |
|---|---|
| 01-dia-rules.jpg | The owner's rules: "URLs starting with" texts shown with `https://`, a "domains matching" rule with a bare domain. |
| 02-dia-match-menu.jpg | The match popup: URLs containing, URLs starting with, domains matching. "this exact URL" is gone. |
| 03-dia-new-rule-no-placeholder.jpg | Add Rule's new row: "URLs containing" with an empty, focused field and no placeholder. |
| 04-dia-starts-with-placeholder.jpg | The empty row switched to "URLs starting with": placeholder `https://example.com/path`, and no text added. |
| 05-dia-starts-with-scheme-added.jpg | `d7.example/x` typed under "URLs starting with", then Tab: the field reads `https://d7.example/x`. |
| 06-dia-domains-from-url.jpg | That row switched to "domains matching": the field reads `d7.example`, the host alone. |
| 07-dia-starts-with-from-containing.jpg | `d8.example/y` under "URLs containing", switched to "URLs starting with": `https://d8.example/y` at once. |
| 08-dia-domains-url-typed.jpg | `https://d10.example/path` typed under "domains matching", then Tab: `d10.example`. |
| 09-dia-invalid-domain-error.jpg | `not a domain` under "domains matching" stays as typed; Done shows "Enter a valid domain or URL." in amber. |

## Text rewriting (from the accessibility tree)

| Row's option | Text | Event | Field reads |
|---|---|---|---|
| URLs starting with | (empty) | option chosen | (empty), placeholder `https://example.com/path` |
| URLs starting with | `d7.example/x` | Tab | `https://d7.example/x` |
| URLs starting with | `d12.example` | Tab | `https://d12.example/` |
| URLs starting with | `http://d9.example/z` | Tab | `http://d9.example/z` |
| URLs containing → URLs starting with | `d8.example/y` | option chosen | `https://d8.example/y` |
| URLs starting with → domains matching | `https://d7.example/x` | option chosen | `d7.example` |
| domains matching | `https://d10.example/path` | Tab | `d10.example` |
| domains matching → URLs containing | `d10.example` | option chosen | `d10.example` |
| URLs containing | `https://d11.example/p?q=1` | Tab | unchanged |
| URLs containing → URLs starting with | `https://d11.example/p?q=1` | option chosen | unchanged |
| URLs containing → domains matching | `https://d11.example/p?q=1` | option chosen | `d11.example` |
| domains matching → URLs starting with | `d11.example` | option chosen | `https://d11.example/` |
| domains matching | `not a domain` | Tab | unchanged |

Placeholders: none for "URLs containing", `https://example.com/path` for
"URLs starting with", `example.com` for "domains matching".

## Stored rules

Read on this Mac on 2026-11-29 (Arc 1.174.3, Dia 1.58.2) from the owner's
test rules. `design.md` D1 and D2 describe the formats.

- **Arc**, `StorableLinkRouting.json`: six routes, every condition
  `urlMatch` `contains`; destinations `space(space(<Space ID>))`,
  `space(mostRecent)` and `littleArc(mostRecent)`; `defaultDestination`
  `space(mostRecent)`. Arc's popup offered no app condition.
- **Dia**, `external_link_rules.db` (SQLCipher, key label
  `global/external_link_rules`): `url_contains`, `url_starts_with` (texts
  stored with `https://`) and `host_and_subdomains` (bare domains), each
  with a `space_id` from a profile's `tabs.db` `spaces` table, including
  the two Spaces of a shared data folder.
