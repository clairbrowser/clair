---
status: accepted
date: 2026-12-31
decision-makers: itsjoshpark
---

# Clair's export has a format of its own

## Context and Problem Statement

Clair › Export Clair Data… saves a user's Spaces, tabs, bookmarks, history, extension list and settings to a file that the import reads back, on this Mac or another. Users keep these files, so every later version of Clair has to read what an earlier one wrote.

What should the file be, and how can it change?

## Decision Drivers

* A file must outlive the Clair, and the Chromium, that wrote it.
* It must hold no cookie, password or sign-in.
* The user should be able to take their bookmarks elsewhere.
* Most changes to it shouldn't need an engine build.

## Considered Options

* A .zip of files in a format of Clair's own
* A copy of the data folder
* One JSON file
* The import plan's JSON, as it crosses `ClairHost.h`

## Decision Outcome

Chosen option: "A .zip of files in a format of Clair's own".

* **The files.** `clair.json` has the profiles, their Spaces and sidebar, and the link rules. `settings.json` has Clair's settings. Each profile has a folder with `Bookmarks.html`, `History.json`, `extensions.json`, and `icons.json` with `icons/`. What refers to each other is in one file, so that no reference crosses files.
* **Formats others use, where there are some.** `Bookmarks.html` is Netscape's, which browsers import, and `History.json` has the shape of Safari's.
* **`clair.json` nests, and holds no IDs.** A profile's directory and a Space's ID mean nothing on another Mac ([ADR 008](008-saved-sidebar-data-is-shaped-for-sync.md)).
* **Its names are its own,** apart from the preferences' keys and the contract's fields, so those can change.
* **It has a version.** A new optional field keeps it; readers ignore fields they don't know. It goes up only when an older Clair would import the file wrongly, and a Clair refuses a version above its own, asking for an update. Every version stays readable, and the unit tests keep a file of each.
* **The engine gathers and `ClairUI` writes,** as in an import `ClairUI` reads and the engine writes.

### Consequences

* Good, because a change to the format is a change to `ClairUI` alone, unless it needs data the engine doesn't gather yet.
* Good, because a user can open the file and see what's in it.
* Bad, because the file isn't encrypted, so anyone who has it can read it. The dialog says so.
* Bad, because every new setting and kind of item has to be added to the export. A unit test fails for a preferences key that is neither exported nor named as left out.
* Neutral, because an import adds to what Clair has, by name and address. It isn't a restore, and duplicates come back as one.

## Pros and Cons of the Options

### A copy of the data folder

* Good, because it holds everything, with no code for each kind.
* Bad, because it holds cookies and saved sign-ins, whose key is in the old Mac's keychain.
* Bad, because it can only be opened by a Chromium at least as new as the one that wrote it.

### One JSON file

* Good, because there is nothing to pack.
* Bad, because history and icons make it large, and no other browser could read its bookmarks.

### The import plan's JSON

* Good, because it exists.
* Bad, because the contract would then be a format users keep, and could never change.
