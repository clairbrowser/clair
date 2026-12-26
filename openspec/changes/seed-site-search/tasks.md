# Tasks

One branch and one pull request. Groups 1 and 2 change the engine key: finish both, push, and start one engine build before the runtime tests.

## 1. The site searches in the engine

- [ ] 1.1 Add `engine/overlay/chrome/browser/clair/clair_site_search.{h,mm}` with the 17 sites of D5 in order, each with its list version, a comment on how to add a site later, Amazon's store and Wikipedia's edition chosen as D9 says, and `AddSiteSearchesWhenLoaded`, which follows D3 and D4. Verify by reading it against `TemplateURLService` in Chromium's source, and by the engine build and task 3.2.
- [ ] 1.2 Register `clair.site_searches_version` in `RegisterProfilePrefOverrides` (`clair_window_hooks.mm`). Verify by task 3.2's relaunch tests.
- [ ] 1.3 Add `engine/patches/clair/site-search.patch` (D2), made with quilt against `build/base`, with a header saying why the hook is there, and list it in `engine/patches/series`. Verify that the pull request's patch check applies the series with no fuzz.
- [ ] 1.4 Ask the author to search once, signed in, on Drive, Gmail, Calendar, Docs, Dropbox, Figma and LinkedIn with D5's addresses. Correct any that doesn't show results, here and in the code. Verify that each of the seven is confirmed or corrected in D5. Open the 13 Amazon stores D9 couldn't check in a browser, which needs no account, and note in D9 that each shows results.

## 2. The offer in the command bar

- [ ] 2.1 Add the partial match to `-resultChanged` in `clair_autocomplete.mm` (D6). Verify by the engine build and task 3.3.
- [ ] 2.2 Make `CommandBarModel` keep what Tab took from the text and put it back on Delete (D7), with tests in `native/ClairUITests/CommandBarPanelTests.swift`: a whole keyword, part of one, a keyword followed by a query, and capitals. Verify that `ClairUI`'s unit tests pass locally.
- [ ] 2.3 Push, start `gh workflow run engine.yml -f ref=<branch>`, and wait for it. Verify that it passes and publishes the key's engine.

## 3. Runtime tests

- [ ] 3.1 Add `SiteSearchTests` to `tests/runtime/ClairRuntimeTests/` and to a runtime group, with the sites' hosts mapped to `run.sh`'s server as `SearchTests` does for Google, so nothing reaches them. Verify that `run.sh prepare` builds it and the check that groups name real classes passes.
- [ ] 3.2 Test the seeding on the packaged app: a new profile's settings page lists the 17 as active; a removed site and a deactivated one stay so after a relaunch; a profile with no `clair.site_searches_version` that holds the user's own `github.com`, a deactivated `reddit.com` and a collected `youtube.com` ends as D4 says; and a profile at the list's version is given nothing, though a site is missing. With one version there is no update to test end to end: read D3's comparison for a profile at an earlier version. Verify that they pass locally, under the screen lock.
- [ ] 3.3 Test the offer: `wiki`, Tab, `Arc`, Return requests Wikipedia's search address; `you`, Tab, Delete leaves `you`; `d`, `do` and `dro` offer Drive, Docs and Dropbox; `you are here` and `duck` offer nothing; and the server got no request for a site before Return. Verify that they pass locally, with `SearchTests` and the existing command bar tests.
- [ ] 3.4 By hand, on a copy from `tests/probe/launch-clair.sh`: a guest window and an incognito window offer YouTube, and a site visited once shows its icon in the field. Verify by a screenshot of each.

- [ ] 3.5 Test the local addresses with the test copy's `AppleLocale` and `AppleLanguages` set, as `Harness.swift` sets them: `de_DE` and German give `amazon.de` and `de.wikipedia.org`; `en_DE` and English give `amazon.de` and `en.wikipedia.org`; `nb_NO` and Norwegian give `amazon.com` and `no.wikipedia.org`; and a profile made as `en_US` keeps `amazon.com` when relaunched as `de_DE`. Verify that they pass locally, and read the rest of the two tables against D9.

## 4. Documentation and release note

- [ ] 4.1 Update `docs/product.md` (Asana and `twitter.com` left out of Arc's list on purpose; collected sites stay inactive), `docs/reference/arc-window.md` (Arc's list of sites) and `docs/building.md` where it describes Clair's patches. Verify that every file and link they name exists.
- [ ] 4.2 Add a Changie fragment (`changie new`): the command bar can search 17 well-known sites with Tab, from the first letters. It doesn't say where to change them. Verify that the fragment is in `.changes/unreleased/`.

## Workflow follow-up

- Sync the delta specs into `openspec/specs/`, merging with `add-content-blocking`'s edit if that landed first, then delete this change's folder in the same pull request.
- Open the pull request as `feat(command-bar): search well-known sites with Tab`.
