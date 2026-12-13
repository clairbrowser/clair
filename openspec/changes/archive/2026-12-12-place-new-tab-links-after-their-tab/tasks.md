# Tasks

## 1. Placement

- [ ] 1.1 Mark every unforced link with its opener in `clair::NewTabIndex`, and place a foreground one directly after its opener's row in `ClairSpaceTabs::Insert` (design D1 to D3). Verify by the engine building in `engine.yml`.
- [ ] 1.2 Add `TabListTests.testLinksOpenedInTheForegroundFollowTheirTab`, with `target="_blank"` links in `links.html`, and update `PeekTests` for a Shift+click inside a Peek. Verify by the runtime suite passing in `quality.yml`.
- [x] 1.3 Add a Changie fragment. Verify that `.changes/unreleased/` holds it.
