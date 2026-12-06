# Research for `migrate-window-to-appkit`

Four briefs, written before the work started from `main` at `aa6330b6`. Each records a surface's exact values and behavior, a proposed AppKit structure, the tests that pin it, and its traps. `../design.md` holds the decisions made since and wins where the two differ; its D18 answers each brief's open questions.

| Brief | Covers | Phases |
|---|---|---|
| `brief-overlays-animation.md` | The notice popup, the toast and the link status, Peek's buttons, infobars, the crashed page, the tab switcher, the tooltip, the dragged page card, the springs, and the hosting code | 1, 2, 3 |
| `brief-toolbar.md` | The page toolbar, a split's pane headers and Peek's toolbar | 4 |
| `brief-popovers.md` | The Site Control Center, the downloads list and how popovers are presented | 1, 5 |
| `brief-command-bar-find.md` | The command bar, find, and how keys reach a field in the window | 6, 7 |

How to read their marks: a claim marked **unverified** was read from the code and not run; one marked **from memory** is about Chromium or AppKit and wasn't read in the source; one marked **measured** came from a throwaway program on macOS 27.2, outside Clair. `design.md` D3 says what to do with an unverified claim: measure it on `main` first, and match.
