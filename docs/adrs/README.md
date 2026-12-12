# Architecture decision records (ADRs)

Clair's architecture decisions. Each file is one ADR, in the [MADR](https://adr.github.io/madr/) form, with `status`, `date` and `decision-makers` in its front matter.

## File naming

`NNN-<kebab-case-short-name>.md`: the three-digit ADR number, then a slug from the title (for example [`001-where-to-build-the-chromium-engine.md`](001-where-to-build-the-chromium-engine.md)).

## Index

| ADR                                                                  | Decision                                                 | Date       | Status   |
| -------------------------------------------------------------------- | -------------------------------------------------------- | ---------- | -------- |
| [1](001-where-to-build-the-chromium-engine.md)                       | Where to build the Chromium engine                       | 2026-10-31 | Accepted |
| [2](002-how-clairs-interface-integrates-with-chromium.md)            | How Clair's interface integrates with Chromium           | 2026-11-01 | Accepted |
| [3](003-ci-cd-shaped-by-hosted-macos-runner-limits.md)               | CI/CD shaped by hosted macOS runner limits               | 2026-12-02 | Accepted |
| [4](004-how-clairs-interface-gets-its-translations.md)               | How Clair's interface gets its translations              | 2026-12-04 | Accepted |
| [5](005-how-the-browser-window-is-laid-out-and-kept-up-to-date.md)   | How the browser window is laid out and kept up to date   | 2026-12-09 | Accepted |
| [6](006-one-sender-for-web-notifications.md)                         | One sender for web notifications                         | 2026-12-11 | Accepted |

## Adding or updating an ADR

1. Take the next ADR number.
2. Add `docs/adrs/NNN-<kebab-case-short-name>.md` with the same front matter and sections as its siblings.
3. Link related ADRs with relative paths (for example `[ADR 001](001-where-to-build-the-chromium-engine.md)`).
4. If the decision replaces part or all of an older ADR, set `status` on **both** ADRs and say in each what is replaced and what remains.
5. Add a row to the index table in this README.

## Related repo pointers

| What                                           | Where                                                                                      |
| ---------------------------------------------- | ------------------------------------------------------------------------------------------ |
| Building the engine and the app                | [`docs/building.md`](../building.md)                                                       |
| The self-hosted Mac that builds the engine     | [`docs/runner.md`](../runner.md)                                                           |
| The native window and how it meets Chromium    | [`docs/native-window.md`](../native-window.md)                                             |
| Releasing                                      | [`docs/releasing.md`](../releasing.md)                                                     |
| Planned changes and specs (separate from ADRs) | [`openspec/changes/`](../../openspec/changes/), [`openspec/specs/`](../../openspec/specs/) |
