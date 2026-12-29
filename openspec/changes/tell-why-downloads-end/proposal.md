## Why

Chromium holds a file that came over plain HTTP, or from a page that did, until the user keeps it, and cancels one silently when a secure page starts it over HTTP. The question says nothing of what's in the file, and the cancelled file only left a nameless "Cancelled" row. Other downloads that fail say "Failed", or "Cancelled" though the user cancelled nothing, and the downloads button doesn't mark them, so the user can't tell why a file never came.

## What Changes

- Chromium's insecure download check is off: such files download as any other.
- **BREAKING** (the `ClairHost.h` contract): Clair asks nothing about a download any more, so `needsDecision`, `warningText` and `-keepDownload:` go, with Keep, Delete and the warned row.
- A download that ended in any way but by finishing or by the user's own cancel stays in the list with its name and a short reason, such as "Disk full". The contract gains `failure` and `failureText`, and the name falls back to the one the address gives.
- "Cancelled" alone means that the user cancelled it.
- The downloads button marks a failed download as unseen, as it does a finished one.

## Capabilities

### Modified Capabilities

- `sidebar`: the downloads list's rows, menus and button.

## Impact

- Engine: two patches (`no-insecure-download-check.patch`, `cancelled-download-reason.patch`), `ClairDownloads`, `ClairHost.h`. It needs an engine build.
- `ClairUI`: `DownloadsLogic`, `DownloadsList`, `DownloadMenu`, the string catalog.
