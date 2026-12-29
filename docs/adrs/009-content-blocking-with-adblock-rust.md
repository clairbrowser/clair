---
status: accepted
date: 2026-12-29
decision-makers: itsjoshpark
---

# Content blocking with adblock-rust, in the engine

## Context and Problem Statement

Arc and Dia have built-in blocking of ads, trackers and cookie banners, and Clair follows both: ads and trackers are blocked by default, and cookie banners once the user turns that on. Blocking has to work in every profile and in incognito windows, be turned on and off by switches in Clair's own interface, and use the lists the community maintains, in the syntax those lists are written in.

What reads the lists and decides what is blocked, and where does it run?

## Decision Drivers

* Most of what makes today's lists work is more than blocking requests: hiding elements by their text, scriptlets, redirects to stand-ins, pop-ups.
* A page never waits for a list, and a request check costs microseconds.
* Clair's patches to Chromium are small hooks that call its own files.
* The switches are native, and the user sees no extension they didn't install.

## Considered Options

* adblock-rust, built into the engine
* adblock-rust, linked into `ClairUI`
* Chromium's `subresource_filter`
* uBlock Origin, bundled as an extension

## Decision Outcome

Chosen option: "adblock-rust, built into the engine". It is Brave's engine, reads uBlock Origin's syntax, and runs in the browser process behind one `cxx` bridge (`engine/overlay/components/clair_content_blocking/`). The lists are the publishers' own, downloaded as uBlock Origin does, and uBlock Origin's scriptlets and stand-ins ship in the app. `ClairUI` only chooses which lists are on and which sites are excluded.

### Consequences

* Good, because Brave ships the same shape, so its code answers most questions about where to hook Chromium.
* Good, because a request is judged in the browser process, before it leaves, for frames, workers and WebSockets alike.
* Bad, because 25 crates that Chromium's tree lacks are pinned in `engine/crates.ini`, with build files of Clair's own, and each engine update has to be checked against them ([Building](../building.md)).
* Bad, because a list's address is part of the engine: one that moves needs an engine build.
* Bad, because the publishers see the IP address of everyone who uses Clair. Nothing else in the request says who asks.
* Neutral, because rules adblock-rust can't read do nothing: those that rewrite a page's body (`$replace`, HTML filtering), and a few options such as `header` and `cname`.

### Confirmation

* `scripts/engine/content-blocking.test.sh` and `ContentBlockingTests` ([Content blocking](../content-blocking.md#testing)).
* `chromium-engine`'s "The content blocking hooks": each hunk calls Clair's files and decides nothing.

## Pros and Cons of the Options

### adblock-rust, linked into `ClairUI`

* Good, because the engine key would stay put, and the crates would come from Cargo.
* Bad, because every request check would cross `ClairHost.h`, which is Objective-C on the main thread.
* Bad, because what hides elements runs in the renderer, where `ClairUI` isn't.

### Chromium's `subresource_filter`

* Good, because it's in the tree and fast.
* Bad, because it takes only some of the network rules, hides elements by none of the newer ones and runs no scriptlet, and Clair would own a converter for its format.

### uBlock Origin, bundled as an extension

* Good, because it needs no engine work and blocks the most.
* Bad, because the user sees it and can remove it, and Clair's switches would drive it through messages.
* Bad, because it needs Manifest V2, which Chromium is removing.
