# Design

## Context

ungoogled-chromium's `first-run-page.patch` adds a header, `chrome/browser/ui/webui/ungoogled_first_run.h`, holding the page's HTML and its WebUI config, and three lines elsewhere: `ChromeBrowserMainParts` adds `chrome://ungoogled-first-run` to the first run tabs, `RegisterChromeWebUIConfigs()` registers the page's config, and `ChromeURLHosts()` lists its host. The header is in no `BUILD.gn` source list: it's compiled only through `chrome_web_ui_configs.cc`, which includes it.

## Goals / Non-Goals

**Goals:**
- No first run tab, and no page at `chrome://ungoogled-first-run`.
- A patch that rarely needs fixing when ungoogled-chromium changes the page.

**Non-Goals:**
- A first run page of Clair's own.

## Decisions

### D1. One Clair patch takes the three lines away and leaves the header
`no-first-run-page.patch` removes the first run tab, the header's include with the config's registration, and the host from `ChromeURLHosts()`. Without the include, nothing compiles the header, so the page's text, including its `Application Support/Chromium` dictionaries folder, isn't in the build, and `verify-app.sh`'s check for other browsers' folders keeps passing.

*Alternatives:* deleting the header in the patch: rejected, as the patch would hold the page's whole text and break whenever ungoogled-chromium edits it, for no change to the build. Dropping ungoogled-chromium's patch from its series: rejected, as `build.sh` applies upstream's series as it comes, and filtering it is a new mechanism for one patch. Keeping the page but not opening it: rejected, as a page about ungoogled-chromium has no place in Clair.

## Risks / Trade-offs

- [ungoogled-chromium changes the lines around the three it adds] → the patch stops applying and the patch check names it; the fix is a context update.
- [ungoogled-chromium opens the page from somewhere else] → the runtime test, which forces a first run and loads the URL, fails.
