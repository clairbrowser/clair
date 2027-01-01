# release-distribution Specification

## Purpose

Defines how a Clair release is produced and published. It covers packaging, signing and notarizing the app, packaging it, publishing it to GitHub Releases, and announcing it to installed copies through the appcast, so that each release can be installed and trusted on a clean Mac.

## Requirements

### Requirement: Signed and notarized disk image
Each release SHALL be distributed as a DMG containing `Clair.app` and a shortcut to `/Applications`. The app SHALL be signed with Clair's Developer ID Application certificate using the hardened runtime. The app and the DMG SHALL be notarized by Apple, with the notarization ticket stapled to both.

#### Scenario: Opening the download on a clean Mac
- **WHEN** a user downloads the release DMG with a browser on a Mac that has never run Clair, opens it, drags `Clair.app` to Applications and launches it
- **THEN** macOS opens Clair after only the standard "downloaded from the internet" confirmation, with no warning about an unidentified developer or malware

#### Scenario: Gatekeeper assessment
- **WHEN** `spctl --assess --type execute` is run on the shipped `Clair.app`, and `stapler validate` on the app and the DMG
- **THEN** all checks pass and identify Clair's Developer ID team

### Requirement: GitHub release per version
Each release SHALL be published as a GitHub Release on `clairbrowser/clair`, tagged `v<version>` (for example `v0.1.0`). The release SHALL include:
- the DMG
- the delta update files
- SHA-256 checksums for every asset
- release notes that state the Clair version, the build number, the ungoogled-chromium version and the engine key

#### Scenario: Release page contents
- **WHEN** a user opens the GitHub Release for `v0.1.0`
- **THEN** it shows the release notes, the Clair version and build number, the ungoogled-chromium version, the DMG, and a checksum for each asset

#### Scenario: Tag matches shipped source
- **WHEN** the source at tag `v0.1.0` is built
- **THEN** it reports version `0.1.0` and the same build number and engine version as the published release

### Requirement: Appcast published after release assets
The appcast entry for a release SHALL be published to `main` only after the GitHub Release and all its assets exist. No published appcast entry may point to a missing file.

#### Scenario: Failed release leaves the appcast unchanged
- **WHEN** a release run fails before the GitHub Release and its assets are fully uploaded
- **THEN** `.sparkle/appcast.xml` on `main` is unchanged, and installed copies are not offered the failed release

#### Scenario: Appcast entry links resolve
- **WHEN** any appcast entry on `main` is followed
- **THEN** its full download and each delta download resolve to an existing asset on a GitHub Release

### Requirement: Appcast entry contents
Each appcast entry SHALL include:
- the build number and the display version
- a minimum macOS version of 15.6
- a link to the full DMG with its EdDSA signature and length
- delta entries with signatures for up to the three previous releases
- the release notes as HTML

#### Scenario: New release with deltas
- **WHEN** a release is published after at least three earlier releases
- **THEN** its appcast entry lists delta updates from each of the three previous build numbers, each with its own EdDSA signature

### Requirement: Release validation before publishing
The release process SHALL refuse to publish, and change nothing, when any of these is true:
- the new build number is not greater than the newest appcast entry
- `.changes/unreleased/` holds no Changie fragments
- `.changes/<version>.md` or the tag `v<version>` already exists

#### Scenario: Build number not increasing
- **WHEN** a release is started whose build number is not greater than the newest build number in the appcast
- **THEN** the release fails before building, with an error saying Sparkle would never offer it

#### Scenario: Missing release notes
- **WHEN** a release is started while `.changes/unreleased/` holds no fragments
- **THEN** the release fails before building, with an error asking for fragments

### Requirement: Manual release with version bump choice
A release SHALL be started manually, by choosing auto, patch, minor or major. The new version SHALL be derived from the latest released version. With auto, a `New` fragment SHALL bump the minor version, and fragments of any other kind SHALL bump the patch version.

#### Scenario: Patch bump
- **WHEN** a release is started with a patch bump and the latest release is `0.1.0`
- **THEN** the new release is `0.1.1`

#### Scenario: Minor bump
- **WHEN** a release is started with a minor bump and the latest release is `0.1.3`
- **THEN** the new release is `0.2.0`

#### Scenario: Auto bump with a new feature
- **WHEN** a release is started with auto, the latest release is `0.1.3`, and the fragments include a `New` one
- **THEN** the new release is `0.2.0`

#### Scenario: Auto bump with only fixes
- **WHEN** a release is started with auto, the latest release is `0.1.3`, and the only fragments are `Fixed` ones
- **THEN** the new release is `0.1.4`

### Requirement: Release notes from Changie fragments
Each user-facing change SHALL add a Changie fragment. A release SHALL batch the fragments into `.changes/<version>.md` and `CHANGELOG.md` and stamp the version into `version.txt`, all in the release commit. A dry run SHALL change none of these on `main`.

The notes SHALL be one list with a `- <Kind>: <text>` line per fragment and no kind headings, grouped by kind in the order `New`, `Changed`, `Fixed`, `Updated`, and oldest first within a kind, with no blank line between groups.

#### Scenario: Notes grouped by kind
- **WHEN** a release is published with a `Fixed` fragment, then a `Changed` one, then a `New` one
- **THEN** its notes list the `New` line, then the `Changed` line, then the `Fixed` line, as one list with no headings

#### Scenario: Release commit
- **WHEN** a release of `0.1.1` is published with two fragments in `.changes/unreleased/`
- **THEN** its release commit adds both to `.changes/0.1.1.md` and `CHANGELOG.md`, removes the fragments, and sets `version.txt` to `0.1.1`

#### Scenario: Notes reach both destinations
- **WHEN** a release is published
- **THEN** the GitHub Release and the appcast entry both show the notes from `.changes/<version>.md`

### Requirement: Credentials checked before packaging
The release process SHALL check its signing and notarization credentials before packaging. It SHALL stop when the Developer ID identity is missing, the certificate has expired, Apple rejects the App Store Connect API key, or the provisioning profile is missing, has expired, is for another app, doesn't allow Clair's iCloud container and push notifications, or doesn't list the signing certificate. It SHALL warn when the certificate has fewer than 30 days left.

#### Scenario: Expired certificate
- **WHEN** a release reaches packaging with an expired Developer ID certificate
- **THEN** it stops before packaging, with an error saying the certificate expired and how to replace it

#### Scenario: Certificate close to expiry
- **WHEN** a release reaches packaging with a certificate that has 20 days left
- **THEN** it warns about the expiry and continues

#### Scenario: Rejected API key
- **WHEN** a release reaches packaging with an App Store Connect API key that Apple rejects
- **THEN** it stops before packaging, with an error naming the API key secrets

#### Scenario: A renewed certificate with the old profile
- **WHEN** the certificate's secret was updated and the profile still lists only the earlier certificate
- **THEN** the release stops before packaging, with an error saying to make a profile with the new certificate and which secret to update

#### Scenario: A profile for another app
- **WHEN** the profile's App ID isn't `com.clairbrowser.clair`
- **THEN** the release stops before packaging, with an error naming both IDs

### Requirement: Build-only dry run
The release process SHALL offer a dry-run mode that packages, signs and notarizes the app but creates no tag, GitHub Release or appcast change.

#### Scenario: Dry run
- **WHEN** a dry-run release is started
- **THEN** a signed, notarized DMG is available as a workflow artifact, and no tag, release or appcast change is made

### Requirement: Secrets never exposed
Signing certificates, notarization credentials, the Sparkle EdDSA private key and the deploy key that pushes release commits SHALL be provided only as encrypted secrets of a `release` environment that is limited to `main`. They MUST NOT appear in the repository, in build logs, in any published artifact, or on the self-hosted runner's disk after a job ends.

#### Scenario: Inspecting a release's logs and assets
- **WHEN** a release run's logs and every published asset are searched for the private key or the certificate password
- **THEN** neither is found

### Requirement: Disk image window layout
When the release DMG is opened in Finder, its window SHALL open at a fixed size, with large icons and no toolbar, sidebar or status bar unless the viewer's own Finder settings show them. It SHALL show only `Clair.app` on the left and the `Applications` shortcut on the right, side by side and fully visible.

#### Scenario: Opening the DMG
- **WHEN** a user opens the release DMG in Finder
- **THEN** its window shows `Clair.app` on the left and `Applications` on the right at their fixed positions, both fully visible without scrolling or resizing, with no toolbar, sidebar or status bar unless the viewer's own Finder settings show them

#### Scenario: Layout files stay hidden
- **WHEN** a user opens the release DMG in Finder, with hidden files not shown
- **THEN** the window shows no items other than `Clair.app` and `Applications`

### Requirement: Disk image background
The DMG window SHALL show a light background that tells the user to drag `Clair.app` onto `Applications`, in words and with an arrow pointing from one to the other. The background SHALL be sharp on both standard and Retina displays.

#### Scenario: Background on a Retina display
- **WHEN** the release DMG is opened on a Retina display
- **THEN** the background is drawn at twice its point size, with no blur, and its arrow points from `Clair.app` to `Applications`

#### Scenario: Labels in both appearances
- **WHEN** the release DMG is opened with macOS set to Light, then to Dark appearance
- **THEN** the "Clair" and "Applications" labels Finder draws under the icons are readable against the background in both

#### Scenario: Background on a standard display
- **WHEN** the release DMG is opened on a non-Retina display
- **THEN** the background is drawn at its point size and lines up with the icons as it does on a Retina display

### Requirement: Disk image volume icon
The mounted release DMG SHALL show Clair's app icon as its volume icon, in place of the generic disk icon.

#### Scenario: Mounted volume
- **WHEN** the release DMG is mounted
- **THEN** the window's title bar shows the volume named Clair with Clair's app icon, and so do the Finder sidebar and the desktop wherever the viewer's Finder settings show disks there

### Requirement: Layout leaves installs and updates unchanged
The window layout SHALL change only how the DMG looks. Dragging `Clair.app` to `Applications` SHALL install the same signed app as before, and a Sparkle update from the DMG SHALL install only `Clair.app`.

#### Scenario: Installing by drag
- **WHEN** a user drags `Clair.app` from the release DMG onto `Applications` and opens it
- **THEN** the installed app passes `codesign --verify --strict` and opens after only the standard "downloaded from the internet" confirmation

#### Scenario: Updating from the DMG
- **WHEN** Sparkle installs an update from a release DMG with the layout
- **THEN** only `Clair.app` is replaced, and no background, layout or volume icon file is copied into `/Applications`

#### Scenario: The DMG stays notarized
- **WHEN** `spctl --assess -vv --type open --context context:primary-signature` and `xcrun stapler validate` are run on the release DMG
- **THEN** the assessment passes as a notarized Developer ID and names Clair's team, and the stapled ticket validates

### Requirement: Releases can use iCloud
Each release's `Clair.app` SHALL be signed for Clair's iCloud container and for push notifications, with the provisioning profile that allows both embedded. A package built without the profile, as every local and test one is, SHALL carry none of those entitlements and SHALL launch.

#### Scenario: A release
- **WHEN** a released Clair is installed on a Mac signed in to iCloud
- **THEN** it launches, and "Sync with iCloud" can be turned on

#### Scenario: An ad hoc package
- **WHEN** Clair is packaged without a signing identity
- **THEN** it launches, and its signature has no iCloud or push entitlement
