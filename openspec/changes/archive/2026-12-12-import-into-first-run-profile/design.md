# Design

## Context

`ClairSpaceStore::Load` creates "Home", in the default profile (`chrome::kInitialProfile`), whenever it has no Space, and Chromium makes and loads that profile on its first run, before `clair::HoldsStartupLaunch` holds the window back for onboarding (add-onboarding D2). `ClairImport::NextProfile` creates a profile for each ticked source profile with no Clair profile of its name, and `FindOrCreateSpace` adds each Space after the existing ones. So an import in onboarding always leaves the default profile and "Home" first, and Get Started opens a window on "Home".

## Decisions

### D1. The first run's profile is a placeholder, claimed once

A Local State boolean beside onboarding's own, `clair.first_run_profile_unclaimed`, false by default, is set with `clair.onboarding_unfinished` on Chromium's first run (`clair::StartOnboarding`) and cleared by Get Started (`clair::FinishOnboarding`) and by a `ClairUI` that can't show onboarding. `clair::ClaimFirstRunProfile()` clears it and returns whether it was set while onboarding is unfinished, so it answers yes once.

`ClairImport` asks it whenever a planned profile is about to use the default profile: Safari's export into Clair's only profile, a source profile whose name the default profile has, or a profile it would create. In the last case, a yes makes the import rename the default profile to the source profile's name (`ClairProfiles::Rename`) and import into it, in place of `ClairProfiles::Create`. The import treats it as a profile it created, so one left with no Space gets one named after it. Later profiles of the same import, and later imports, find it claimed and create profiles as before, and a repeat import finds the renamed profile by its name.

The pref is in Local State, so quitting before Get Started keeps it: the next launch's import can still claim the placeholder, and one that already did doesn't claim it again.

*Alternatives.* Not making the default profile or "Home" until Get Started: Chromium makes and loads its initial profile before any Clair code can decide, and the Space store has always at least one Space. Deleting the default profile and "Home" at Get Started: the profile is loaded and held by the startup launch, `DeleteProfileHelper` would have to switch the last used profile and the held launch's profile first, and a profile that an earlier import in the same onboarding wrote into, such as Safari's, would need its own exception.

### D2. The first Space the import brings into it takes over "Home"

When the claim answers yes and the store's only Space is in the default profile, as on a first run where no window has opened, the import keeps that Space's ID. `FindOrCreateSpace` gives the first Space it's asked for in that profile the ID, renamed to the source Space's name, with its icon, counted as imported, before looking for a Space of the same name. Pinned tabs, folders and Today tabs follow through the ID as for any created Space, kept Today tabs (add-onboarding D5) included, and the window that Get Started opens shows it, since it's the Space last shown. A claim that brings no Space, as Safari's, leaves "Home" as it is.

## Risks / Trade-offs

- [A launch with `--app` before Get Started opens a window in the default profile, whose data an import would then rename] → such launches are rare before onboarding is finished, and the data stays the user's own.
- [The renamed default profile keeps the directory "Default"] → profiles are known by their ID and name (add-tab-folders D13), never by directory, so nothing shows it.
