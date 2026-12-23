# Tasks

## 1. The shared rules of a drag

- [ ] 1.1 In `BrowserSplitViewController`, give the divider's limits, taking a placement's chosen width into the model and storing a moved width one method each, for both edges, and move `resetSidebarWidth()`'s guard on the collapsed item to the docked double-click (design D2); verify `SidebarPaneTests` still passes unchanged

## 2. Holding the reveal

- [ ] 2.1 Give `SidebarRevealController` a hold that stops it concealing the sidebar, and that looks where the pointer is when it's cleared (design D4); verify with `SidebarPaneTests` tests that a held reveal stays when the pointer moves away, and that clearing the hold with the pointer away conceals it and with the pointer in the area keeps it

## 3. The revealed sidebar's edge

- [ ] 3.1 Add `RevealedSidebarEdge` over the panel's trailing edge, shown while the panel is, with its resize pointer and its accessibility (design D1, D5); verify `theWindowLaysOutSoundlyWithTheSidebarHiddenAndRevealed` passes with it, and that the edge is hidden while the sidebar is docked, hidden or sliding away
- [ ] 3.2 Track its drag and its double-click from `BrowserRootViewController`, through the shared placement, holding the reveal meanwhile (design D2, D3); verify with `SidebarPaneTests` tests for each scenario of "Resizing the revealed sidebar": a drag to 300 points gives 300 in the panel, the model and the preferences, and 300 once docked; the limits are 164 and 500; in a 500-point window an outward drag stops at the page's minimum and chooses nothing; a double-click from 400 gives 228
- [ ] 3.3 Name the edge in `docs/native-window.md`, in "The window and the sidebar's pane"

## 4. Checks

- [ ] 4.1 In the packaged app, with the probe: hide the sidebar, reveal it, drag `clair.revealedSidebarEdge` outwards and inwards, let go on the edge and far past it, double-click it, and dock it; verify each scenario of both requirements, and that the docked edge still drags
- [ ] 4.2 Run `tests/probe/resize-walk.sh --states hidden,revealed`; verify it reports no layout fault
- [ ] 4.3 Add the Changie fragment

## Workflow follow-up

- Sync the delta into `openspec/specs/sidebar/spec.md` and archive the change, with its `dia-reference/`, in the same pull request.
