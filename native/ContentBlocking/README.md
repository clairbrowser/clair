# Content blocking's bundled files

What Clair ships for content blocking. `package.sh` copies them into `Clair.app/Contents/Resources/ContentBlocking/`. [`scripts/update-bundled-lists.sh`](../../scripts/update-bundled-lists.sh) writes all of them, so don't edit them by hand. [Content blocking](../../docs/content-blocking.md) says what they're for and when to refresh them.

| File | What it is | Credit and licence |
|---|---|---|
| `easylist.txt` | [EasyList](https://easylist.to/), as published | The EasyList authors. [GPL-3.0-or-later or CC BY-SA 3.0-or-later](https://easylist.to/pages/licence.html) |
| `easyprivacy.txt` | [EasyPrivacy](https://easylist.to/), as published | The EasyList authors, under the same licences |
| `query-filter.json` | [Brave's list](https://github.com/brave/adblock-lists/blob/master/brave-lists/query-filter.json) of the parameters that only track the user, as published | The Brave Authors. [MPL-2.0](https://github.com/brave/adblock-lists/blob/master/LICENSE) |
| `resources.json` | The scriptlets and redirect resources of [uBlock Origin](https://github.com/gorhill/uBlock), converted to adblock-rust's format | Raymond Hill and uBlock Origin's contributors. [GPL-3.0](https://github.com/gorhill/uBlock/blob/master/LICENSE.txt) |
| `ublock-version` | The uBlock Origin release `resources.json` is from. It isn't copied into the app | |
