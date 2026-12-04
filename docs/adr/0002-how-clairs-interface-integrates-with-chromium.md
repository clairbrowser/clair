---
status: accepted
date: 2026-11-01
decision-makers: itsjoshpark
---

# How Clair's interface integrates with Chromium

## Context and Problem Statement

Clair is a browser in Arc's style on ungoogled-chromium. Its window has to feel native on macOS, and Chromium's own window doesn't. Compiling Chromium takes hours ([ADR 0001](0001-where-to-build-the-chromium-engine.md)), so work on the interface must not need a compile.

The first plan, on 2026-10-29, was to build the interface in Chromium's C++ Views and WebUI, with no Swift. We replaced it the same day, after comparing Dia and Crest. Chromium has loaded our Swift framework since 2026-11-01, and that framework has drawn the browser window since 2026-11-07.

Where does Clair's interface live, and how does it reach Chromium?

## Decision Drivers

* The interface feels as native as Arc's.
* A change to the interface builds in minutes, with no engine build.
* The browser stays Chromium's: `Browser`, tabs, session restore, commands, profiles and extensions.
* Our changes to Chromium stay small enough to carry over to each Chromium update.

## Considered Options

* C++ Views and WebUI inside Chromium's window
* A Swift app that embeds Chromium as a framework, as Dia and Arc do
* A Views window with native content
* A native framework that Chromium loads, behind one Objective-C contract, as Crest does

## Decision Outcome

Chosen option: "A native framework that Chromium loads, behind one Objective-C contract, as Crest does", because it is the only option that gives us a fully native window, keeps Chromium's browser as it is, and lets the interface build without Chromium.

Chromium owns the process and keeps the browser. At start-up it loads `ClairUI.framework`, a Swift framework, and hands it every normal browser window to draw. The two sides reach each other only through one header, `native/ClairHost.h`, which states its own rules. There is one mode: packaged Clair has no way back to Chromium's window.

How the two halves fit together is in [`docs/native-window.md`](../native-window.md). What must hold is in the `native-layer`, `browser-window` and `chromium-engine` specs in `openspec/specs/`.

### Consequences

* Good, because `ClairUI` builds and runs its unit tests in minutes against a fake host, without Chromium.
* Good, because session restore, commands, shortcuts, profiles and extensions run through Chromium's own code.
* Good, because the design is proven: Crest ships it on Chromium 156, and Chromium's own `WebUIBrowserWindow` shows what a window without a `BrowserView` must supply.
* Bad, because every change to the contract needs an engine build.
* Bad, because there is no fallback window. The updater lives in `ClairUI` too, so a broken native window is fixed only by a new release.
* Bad, because Chromium code that assumes a `BrowserView` needs a hook at each place, and each hook is checked again on every Chromium update.
* Bad, because Chromium features the native window doesn't host, such as side panels, tab search and EyeDropper, are unavailable until we build them natively.
* Bad, because we never wrote up the measurements the UX spike was meant to give: the edit-to-run time and how native the window feels against Arc. Daily use confirmed the choice.

### Confirmation

* The merge gate builds `ClairUI` and runs its unit tests against a fake host, with no Chromium.
* `native/ClairHost.h` is part of the engine key, so a change to the contract can't merge before its engine is built.
* The runtime suite drives the packaged app through its native window.

## Pros and Cons of the Options

### C++ Views and WebUI inside Chromium's window

* Good, because it needs no second language and no contract.
* Bad, because the window, its title bar and its event handling stay Chromium's.
* Bad, because every change to the interface is an engine build.
* Neutral, because the only reason recorded for dropping it is the comparison of Dia and Crest.

### A Swift app that embeds Chromium as a framework, as Dia and Arc do

* Good, because the app owns the process and its windows.
* Bad, because Clair would need its own start-up, app delegate, session restore and menus, and an API of about 200 headers, before it could show a window.
* Bad, because that is more than a small development team can build, and then keep working on every Chromium update.

### A Views window with native content

* Good, because Chromium's bubbles would anchor to it without changes.
* Bad, because the window, its title bar, traffic lights, full screen and event handling stay Chromium's, and those are what Arc's layout has to replace.

### A native framework that Chromium loads, behind one Objective-C contract, as Crest does

* Good, because the window is fully native and the browser behind it stays Chromium's.
* Good, because the interface builds and is tested without Chromium.
* Bad, because the contract is an engine input, and each addition to it costs an engine build.
* Bad, because Chromium expects its own window in many places, and each one needs a hook.
