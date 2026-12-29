## Context

Clair is built without Safe Browsing (`safe_browsing_mode=0`). Every place where Chromium 156 rates a download as dangerous is compiled out with it: `DownloadTargetDeterminer::GetDangerLevel` returns `NOT_DANGEROUS`, `CheckDownloadUrl` answers the same at once, and `IsDownloadReadyForCompletion` starts no check. So `DownloadItem::IsDangerous()` is never true, and the insecure download check was the only thing left that made Clair ask.

## Goals / Non-Goals

**Goals:** no question about how a file came; no download that ends without saying why.

**Non-Goals:** a download that never starts, as when a site isn't allowed to start several: Chromium's own permission covers it, and there is no download to list.

## Decisions

- **The check is turned off where its answer is read,** in `ChromeDownloadManagerDelegate::GetInsecureDownloadStatus`. An early return in `GetInsecureDownloadStatusForDownload` would leave code that can't be reached, which Chromium's build refuses, and deleting its body would leave a dozen unused helpers.
- **The engine says whether the user cancelled.** Chromium records two others as the user's: a download it found no place for, as a file downloaded onto itself, and one an extension cancels. A patch keeps the first's reason on the download, and a hook tells `ClairDownloads` of the second. Ending the first as interrupted instead was rejected: Chromium closes the empty tab a download came in only once the download has a path or is cancelled.
- **Chromium's words where they fit.** `failureText` is its short message, already in its language. `ClairUI` words what doesn't fit a row: "No connection" ("Network disconnected"), "File not available" ("No file"), "Cancelled by an extension", and "Failed" for the rest ("Shutdown", "Download error").
- **A failure is seen as a finished file is.** One that goes on again is unseen when it next ends.

## Risks / Trade-offs

- [A file changed on its way over plain HTTP isn't pointed out] → the author's decision; macOS still marks and checks a downloaded app as it's opened.
