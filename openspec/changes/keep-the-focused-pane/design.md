# Design

## Context

While a split's pages are open, the pane focused last is the one Chromium counts as active last (`ClairSplits::LastFocusedPane`), and the session keeps those times. Closed pages have none.

## Decisions

- **D1. The split's record keeps its focused pane once its pages go.** `focus` is 1 for the trailing pane and is left out for the leading one, so a record without it, an older Clair's too, means the leading pane. It's an index, as the panes' own is, and swapping the panes swaps it. It's the split's own, as its ratio and name are, so it's in the record and not among what belongs to one Mac (ADR 8).
- **D2. It's written as the split leaves the window or closes,** from the pane `LastFocusedPane` gives, and only when it changed: clicking between the panes writes nothing. A pane taken out, or replaced by a tab, writes it first, so the split that comes back has it.
- **D3. An opening split's pages count as looked at in the record's order.** The focused pane's page counts as looked at now and the other's just before, so `LastFocusedPane` stays the one rule, whatever opens the split. This replaces giving both the same time. It holds when one page is still open too. Never an old time: it also decides when an unused tab closes.
- **D4. A split's pages reopen in another profile together.** A pinned split's reopened one by one and met again later, with nothing to say which was focused. Now both go through the path a Today split's do, which takes the focused pane first: only that one is shown, and the other counts as looked at before.
- **D5. The dragged row's own row is one place, for every kind.** Its upper half can be in the folder above, and an open folder's lower half is in that folder, so halves can't say "where it is".

## Risks

- A crash while the split shows leaves its record as it was. The session then brings the pages back, with their own times.
