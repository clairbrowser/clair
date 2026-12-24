# Arc's ad block settings: reference

Captured on 2026-12-12 in Arc 1.177.0 with `screencapture -l` (window IDs from
`build/probe/bin/windows Arc`), at 2 px per point. Clair's Customize… dialog
copies this dialog's **sections, rows and controls**. Its look is Clair's own
dialogs' (`dialogs` spec).

Keep the screenshot while the change is open. Before the change's folder is
deleted, what a later change would need of these notes moves to
`docs/reference/`, with the picture if it's needed to read them.

| File | Shows |
|---|---|
| screenshots/ad-block-settings-dialog.jpg | "Advanced Ad Block Settings", a sheet on Settings › General, scrolled to the top. A message with a "Learn more" link, then sections of checkbox rows, each row with an (i) button at its trailing edge, and Done (↩) at the bottom trailing corner. The list scrolls; Done doesn't. |

## What the dialog lists

| Section | Rows, in order | Checked in a new Arc |
|---|---|---|
| Ad Blockers | EasyList; uBlock - Ads; uBlock - Unbreak | all |
| Trackers | EasyPrivacy; uBlock - Privacy | all |
| Cookie Banners | EasyList - Cookie Notices; uBlock – Cookie Notices | none |
| Regional Ad Blockers | EasyList - Polska lista, then the rest (not captured, and Arc has shut down, so they can't be: task 2.1 takes them from the bundled catalog below) | none |

Settings › General, behind the dialog, has a card titled "Arc's Ad Blocker"
with a "Turn Off All" button, rows "Block Ads", "Block Trackers" and "Block
Cookie Banners" with a switch each, and "Advanced Ad Block Settings…".

## What Arc keeps on disk

- **The catalog** is `manifest.json` in the app's `ARCClients_BlockListClient`
  bundle: for each list an ID, a display name, a type (`generic`, `privacy`,
  `cookies`, `regional`), an info URL, and one or more download URLs, all
  through Arc's own mirror. The bundled copy is older than the dialog: it
  names 10 non-regional lists (AdGuard's among them) and 35 regional ones.
  The dialog's catalog comes from the mirror.
- **Bundled lists:** `EasyList.txt` and `EasyPrivacy.txt`, for the first run.
- **State** is `BlockList.json` in Arc's data folder: `enabledBlockLists`
  (IDs), `excludedDomains` (the per-site switch), and for each list its
  files' text, `etag` and `lastUpdated`. A list is several files when its
  publisher splits it, as uBlock's is.
- **Refresh** follows each file's `! Expires:` header (4 to 7 days) with a
  conditional request on its ETag.

## The regional lists in Arc's bundled catalog

Task 2.1's source for the regional rows, since the dialog's own can no
longer be captured. Polska lista; RU AdList; Adblock
List for Albania; Adblock List for Bulgaria; AdGuard Chinese; EasyList Czech
and Slovak; EasyList Germany; Eesti saitidele kohandatud filter; Liste AR;
AdGuard Spanish/Portuguese; EasyList Spanish; Adblock List for Finland;
AdGuard Français; Greek AdBlock Filter; Dandelion Sprout's Serbo-Croatian
filters; hufilter; ABPindo; EasyList Hebrew; IndianList; PersianBlocker;
Icelandic ABP List; EasyList Italy; AdGuard Japanese; List-KR; EasyList
Lithuania; Latvian List; Macedonian adBlock Filters; AdGuard Dutch; Dandelion
Sprout's nordiske filtre; ROad Block List Light; Frellwit's Swedish Filter;
Slovenian List; EasyList Thailand; AdGuard Turkish; ABPVN List.
