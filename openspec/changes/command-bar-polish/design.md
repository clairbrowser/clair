# Design

## Context

The command bar is one `CommandBarModel` on one autocomplete session of the engine, shown by `CommandBarPanelView`.

## Decisions

- **The engine holds the list, not ClairUI.** Each update gives new suggestion IDs and forgets the old ones, so a list ClairUI kept by itself couldn't be opened. `-holdSuggestions` stops Chromium's query, as the omnibox does on Up and Down, and from then on sends only icons and the list without rows that are gone.
- **A background tab keeps the session.** `-openSuggestion:disposition:` ends the session for every disposition but `NewBackgroundTab`, and opens the page again rather than switch to an open tab.
- **The split is made in the engine,** by a new disposition, through the same call as a dropped tab's split. Chromium knows which open tab a row stands for; ClairUI doesn't.
- **The address in the field is Chromium's own form** (`fieldText`), which is safe to show and means the same page typed back.
- **The site's colour** comes from a table keyed by the host the engine searches (`keywordSearchURL`), since the user can change the keyword; then from the engine's icon; then the accent.
- **The glow is a layer's shadow** whose radius and opacity animate, so it needs no filter and no window of its own.

## Risks

- A new engine is needed before the merge.
