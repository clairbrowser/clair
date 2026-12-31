# chromium-engine Specification

## Purpose

Defines Clair's engine baseline. Clair is a build of a specific ungoogled-chromium release with that release's privacy defaults and feature removals intact, and it can move to any newer ungoogled-chromium release on its own schedule.

## Requirements

### Requirement: Built from a pinned ungoogled-chromium release
Each Clair build SHALL come from exactly one tagged ungoogled-chromium release, with its full patch series, binary pruning and domain substitution applied, and SHALL record the tag in its source tree. The one exception is a list in Clair's source of files that domain substitution leaves out. It SHALL hold only files that name the Chrome Web Store's addresses, its update responses' XML namespace or Google's update service's address, for services "Google services Clair turns back on" allows.

#### Scenario: Engine release is identifiable from source
- **WHEN** the Clair source at a release tag is inspected
- **THEN** it identifies exactly one ungoogled-chromium tag, for example `156.0.8078.47-1`, as the engine the release was built from

#### Scenario: Patch that does not apply fails the build
- **WHEN** any ungoogled-chromium, macOS or Clair patch fails to apply cleanly during a build
- **THEN** the build stops with an error naming the patch and produces no app bundle

#### Scenario: Files left out of domain substitution
- **WHEN** the list of files that domain substitution leaves out is read
- **THEN** every file on it names the Chrome Web Store's addresses, the XML namespace of its update responses, or the update service's address and nothing else, and a file on it that no longer exists in ungoogled-chromium's substitution list stops the build with an error naming it

### Requirement: ungoogled-chromium privacy defaults preserved
Clair SHALL ship ungoogled-chromium's default settings and Google-service removals unchanged, except for the password and autofill settings that Clair turns off, the default search engine, search suggestions and site searches that `search-engine` specifies, third-party cookies, and the Google services that "Google services Clair turns back on" allows. Clair MUST NOT re-enable any other Google service integration that ungoogled-chromium removes or disables.

#### Scenario: Default settings match ungoogled-chromium
- **WHEN** a fresh Clair profile is compared with a fresh profile of the same ungoogled-chromium release
- **THEN** the defaults documented by ungoogled-chromium match, for example preload pages disabled, except that Clair's default search engine is Google, its search suggestions are on, its site searches are listed and third-party cookies are blocked only in incognito windows

#### Scenario: No Google service traffic on an idle first launch
- **WHEN** Clair is launched for the first time with default settings and left on its new tab page with no user navigation
- **THEN** its only requests to Google are the certificate data check to Google's update service and the downloads it points to, and none go to Safe Browsing, sync, sign-in, metrics, extension updates, variations servers or Google Search, including no preconnection to the search engine

#### Scenario: Google contacted only for store extensions
- **WHEN** the user has installed an extension from the Chrome Web Store
- **THEN** Clair contacts Google's extension servers and its extension update service only to download that extension and to check it for updates, and contacts no other Google service besides the certificate data check

#### Scenario: Component updater stays off
- **WHEN** a profile with store extensions has run its extension update checks
- **THEN** those checks named only extensions, and Clair has made no component update check besides the certificate data check

#### Scenario: Component updater checks only the revocation list
- **WHEN** Clair has run its component update checks
- **THEN** each check named only the certificate revocation list and the PKI metadata component, and no other component was checked, downloaded or updated

### Requirement: Browser behavior as in ungoogled-chromium outside Clair's interface
Apart from what Clair's own capabilities specify (`app-identity`, `native-layer`, `software-updates`, `browser-window`, `sidebar`, `command-bar`, `spaces`, `profiles`, `link-rules`, `extensions`, `browser-import`, `search-engine`) and the password and autofill features it turns off, Clair SHALL behave as its ungoogled-chromium release: page rendering, settings, `chrome://` pages, each profile's data, history, extensions' APIs, and the menus and shortcuts the native window keeps.

#### Scenario: Stock browser UI
- **WHEN** a user opens a window in a bare engine build
- **THEN** it shows Chromium's standard tab strip, toolbar and menus, as the same ungoogled-chromium release does on macOS

#### Scenario: Settings unchanged
- **WHEN** a user opens `chrome://settings` in the native window
- **THEN** it shows the same settings and defaults as the same ungoogled-chromium release, apart from Clair's identity and versions, the search defaults `search-engine` specifies, and the absent "Autofill and passwords" and "On startup" sections

#### Scenario: Links from other apps without rules
- **WHEN** Clair has no link rules and a link arrives from another app
- **THEN** it opens where the same ungoogled-chromium release would open it

### Requirement: Changes to Chromium limited to hooks and identity
Clair's patches to existing Chromium source files SHALL be limited to macOS build fixes, identity and branding, versioning, hooks, the Google services "Google services Clair turns back on" allows (restoring their code, routing their requests through it and limiting what they send), the search defaults `search-engine` specifies, and native messaging folders (`extensions`). Other behaviour Clair adds SHALL live in the native layer or in new source files added to the Chromium tree.

#### Scenario: Reviewing Clair's patch series
- **WHEN** the patches in `engine/patches/clair/` and `engine/patches/helium/` are listed
- **THEN** each one is a build fix, an identity or branding change, a versioning change, a hook, the store and update restoration, the default search engine and its suggestions, or the native messaging folders, and none implements the updater, the update menu or the native window

#### Scenario: Reviewing the store restoration
- **WHEN** a patch that restores a Google service is read
- **THEN** the service is on "Google services Clair turns back on"'s list, and each hunk puts back code that ungoogled-chromium's patches removed for it, routes its requests through that code, or removes data from what it sends, and adds no other behavior

#### Scenario: Reviewing the native messaging folders
- **WHEN** the patch that sets the native messaging folders is read
- **THEN** it only makes them Google Chrome's, creates the user's only where Chrome's data folder is, and leaves Apple Passwords' helper out, and Chromium's checks of the registration and of the extension are unchanged

### Requirement: What Clair's Chromium hooks may do
Clair's hooks SHALL only redirect to Clair's code or switch a Chromium feature off. They load the native layer, hand browser windows and extension alerts to Clair, register its component extensions and preferences, tag its tabs in saved sessions, free its shortcuts, turn off or hide passwords, autofill, extensions' uninstall pages, Dock profiles, the import, Name Window and New Isolated Window menu items, restore the last session by default, and offer other apps' links to its link rules first.

#### Scenario: Reviewing a window hook
- **WHEN** a hunk of the native-window hook patch is read
- **THEN** it calls into Clair's overlay files or the native layer, makes Chromium skip UI the native window replaces, or switches off a feature Clair removes, and any behavior is in Clair's files

#### Scenario: Reviewing a session hook
- **WHEN** a hunk of a patch to Chromium's session code is read
- **THEN** it calls into Clair's overlay files to write or read a tag on a tab, and decides nothing itself

#### Scenario: Reviewing the link rules hook
- **WHEN** the hunk that hooks links from other apps is read
- **THEN** it hands each link to Clair's overlay files and opens only the links they leave, as Chromium would, and decides nothing itself

#### Scenario: Reviewing the extension alert hook
- **WHEN** the hunk that hooks Chromium's blocklisted-extension alert is read
- **THEN** it hands the alert to Clair's overlay files, and decides nothing itself

#### Scenario: Reviewing the importer hook
- **WHEN** a hunk of the patch that hides Chromium's import menu item is read
- **THEN** it removes that menu item, and adds no other behavior

#### Scenario: Reviewing the Name Window hook
- **WHEN** a hunk of the patch that hides Chromium's Name Window menu item is read
- **THEN** it removes that menu item and the separator it leaves doubled, and adds no other behavior

#### Scenario: Reviewing the Dock profiles hook
- **WHEN** a hunk of the patch that removes the Profiles section from the Dock menu is read
- **THEN** it removes that section and the separator after it, and adds no other behavior

#### Scenario: Reviewing the New Isolated Window hook
- **WHEN** a hunk of the patch that hides Chromium's New Isolated Window menu item is read
- **THEN** it removes that menu item, and adds no other behavior

### Requirement: The protected media hook
One of Clair's hooks MAY tell Clair's code that a page asked Chromium for a DRM key system (`protected-media`). The hook SHALL only make that call, as "What Clair's Chromium hooks may do" requires of every hook: it SHALL NOT change which key systems Chromium offers or what it answers the page. Whether a message shows SHALL be decided in Clair's files.

#### Scenario: Reviewing the hook
- **WHEN** a hunk of the patch that reports key-system requests is read
- **THEN** it calls into Clair's code and decides nothing itself

#### Scenario: What the page sees
- **WHEN** a page asks for the Widevine key system in Clair
- **THEN** it gets the same answer as in the same ungoogled-chromium release without the hook

### Requirement: The menu favicons hook
One of Clair's hooks MAY hand the favicons Chromium puts in its Bookmarks and History menus to Clair's code, and show the images it gets back. The hook SHALL only make that call, as "What Clair's Chromium hooks may do" requires of every hook: how a favicon is drawn SHALL be decided in Clair's files.

#### Scenario: Reviewing the hook
- **WHEN** a hunk of the patch that hooks those menus' favicons is read
- **THEN** it calls into Clair's code and decides nothing itself

### Requirement: Engine updates without third-party macOS packaging
Clair SHALL be able to move to any newer ungoogled-chromium release tag without waiting for a matching `ungoogled-chromium-macos` release. Moving to a new tag SHALL only require changing the pinned engine tag, plus adjusting a macOS or Clair patch where one no longer applies.

#### Scenario: Security patch release
- **WHEN** ungoogled-chromium publishes a new patch-level tag for the Chromium major version Clair already uses, and all of Clair's patches still apply
- **THEN** a Clair release on that tag can be produced by changing only the pinned engine tag, with no other source changes

### Requirement: Passwords and autofill turned off
Clair SHALL NOT offer to save passwords and SHALL NOT fill saved passwords, addresses or payment methods into pages, whatever the profile's earlier settings were. The "Autofill and passwords" section of `chrome://settings` SHALL be hidden. Passwords saved before this change SHALL stay in the profile and viewable at `chrome://password-manager`, so the user can export them to a password manager.

#### Scenario: Signing in to a site
- **WHEN** the user submits a sign-in form with a username and password
- **THEN** Clair offers no prompt to save the password, and none is saved

#### Scenario: Filling an address form
- **WHEN** the user focuses an address field in a form, in a profile that has saved addresses
- **THEN** no autofill suggestions appear

#### Scenario: Settings page
- **WHEN** the user opens `chrome://settings`
- **THEN** it has no "Autofill and passwords" section

### Requirement: Third-party cookies
By default Clair SHALL allow third-party cookies in regular windows and block them in incognito windows, as Chromium does, since sites such as Microsoft Teams can't sign in without them. This SHALL also hold for a profile made by an earlier version whose setting was never changed. A profile's own choice SHALL be kept.

#### Scenario: A site that signs in through third-party cookies
- **WHEN** a page in a regular window, in a profile whose third-party cookie setting was never changed, embeds a frame from another site that sets and reads a `SameSite=None; Secure` cookie, as Microsoft Teams' sign-in does
- **THEN** the frame's cookie is saved and sent, and the same page in an incognito window has it blocked

#### Scenario: Third-party cookies blocked by choice
- **WHEN** the user has chosen to block third-party cookies in a profile's settings
- **THEN** they stay blocked in that profile's regular windows too

### Requirement: Google services Clair turns back on
Clair SHALL turn back on a Google service that ungoogled-chromium removes or disables only if it is the Chrome Web Store, a feed that protects users from harm, or Google Search with its suggestions, and only through a change that adds it to this requirement's list. Each service SHALL send Google only what it needs to work, with no usage, activity, device or identifying data beyond the cookies `search-engine` allows.

#### Scenario: The services Clair turns back on
- **WHEN** the Google services Clair turns back on are listed
- **THEN** they are the Chrome Web Store's pages and installs, store extension update checks with the flags they return, Chromium's certificate revocation list (CRLSet), Chromium's PKI metadata component (the CT log list, static key pins and Chrome Root Store), and Google Search with its search suggestions, and nothing else

#### Scenario: Proposing another service
- **WHEN** a change proposes turning on another Google service that ungoogled-chromium removes
- **THEN** the service is the store's or protects users from harm, the change says what each request sends and why each field is needed, and it adds the service to "The services Clair turns back on"

#### Scenario: A convenience service
- **WHEN** a Google service would only add convenience, such as sync, sign-in, translation, field trials, downloading media components, or Google Search's other features such as Lens, the doodle or the new tab page's search box
- **THEN** this requirement doesn't allow it, and turning it on needs a change that amends this requirement first

#### Scenario: What a turned-on service sends
- **WHEN** a request from a service on the list is captured
- **THEN** it carries only the fields its change named, and no install or device identifiers, usage pings or hardware and OS details beyond the platform and architecture

### Requirement: Certificate revocation data kept current
Clair SHALL fetch Chromium's certificate revocation list (CRLSet) from Google's update service about a minute after launch and every five hours after that, as Chrome does, and SHALL apply the newest list it has to every certificate it verifies. It SHALL keep the last list it fetched, and use it from launch, until a newer one arrives.

#### Scenario: A revoked intermediate
- **WHEN** a site's certificate chains through an intermediate certificate that the current list revokes
- **THEN** Clair refuses the connection with Chromium's revoked-certificate error, as Chrome does

#### Scenario: First launch
- **WHEN** Clair is launched for the first time and has a network connection
- **THEN** it has fetched the list and applies it within a few minutes, with no user action

#### Scenario: Offline
- **WHEN** Clair has fetched a list before and is launched with no network connection
- **THEN** it applies the list it has

### Requirement: Certificate transparency and key pins kept current
Clair SHALL fetch Chromium's PKI metadata component in the same check as the certificate revocation list, and SHALL apply its Certificate Transparency log list, static key pins and Chrome Root Store when they're newer than the engine's own. It SHALL keep the last component it fetched, and use it from launch, until a newer one arrives.

#### Scenario: An engine older than 10 weeks
- **WHEN** Clair runs on an engine whose compiled-in CT log list and pins are more than 10 weeks old, and it has fetched the current component
- **THEN** it still requires CT for publicly trusted certificates and still enforces the static key pins, as Chrome does

#### Scenario: A certificate that isn't logged
- **WHEN** a site presents a publicly trusted certificate with no proof that it was logged in CT
- **THEN** Clair refuses the connection with Chromium's CT error

#### Scenario: A pinned domain
- **WHEN** a site on the static pin list presents a certificate from an authority its pins don't allow
- **THEN** Clair refuses the connection with Chromium's pinning error

#### Scenario: First launch
- **WHEN** Clair is launched for the first time and has a network connection
- **THEN** it has fetched the component and applies it within a few minutes, with no user action

#### Scenario: Offline
- **WHEN** Clair has fetched the component before and is launched with no network connection
- **THEN** it applies the component it has

### Requirement: HSTS preload list enforced at any age
Clair SHALL enforce the HSTS preload list compiled into its engine however old the engine is.

#### Scenario: An engine older than 10 weeks
- **WHEN** Clair runs on an engine built more than 10 weeks ago, and the user opens `http://` on a domain in the preload list
- **THEN** Clair loads it over HTTPS without sending a plain-HTTP request, as Chrome does with a current build

#### Scenario: A certificate error on a preloaded domain
- **WHEN** a domain in the preload list presents an invalid certificate, whatever the engine's age
- **THEN** Clair's certificate error offers no way to proceed

### Requirement: What a certificate data check sends
A certificate data check SHALL send only each component's ID and version, the hash of the package Clair has for it, Clair's Chromium version and channel, the platform and architecture, and random per-request IDs, over HTTPS only. Both components SHALL share one request. It SHALL NOT send the language or any field "What a store update check sends" in `extensions` rules out, and Clair SHALL send no report after a component installs.

#### Scenario: Reading a revocation check
- **WHEN** a certificate data check is captured
- **THEN** its body names the revocation list's and the PKI metadata component's IDs and versions, the Chromium version and channel, `mac` and `arm64`, and nothing this requirement rules out

#### Scenario: Plain HTTP refused
- **WHEN** Google's update service answers with download addresses over both HTTP and HTTPS
- **THEN** Clair downloads each component over HTTPS only, and makes no check over plain HTTP

#### Scenario: List updated as a patch
- **WHEN** Clair has a component and a newer one is published
- **THEN** Clair downloads a patch to the version it has when Google offers one, or the full component when it doesn't

### Requirement: The onboarding hook
Clair's hooks MAY also hold browser windows back while onboarding is unfinished (`onboarding`). That hook SHALL only ask Clair's code whether a browser window may open and tell it that the startup window was held back, as "What Clair's Chromium hooks may do" requires of every hook.

#### Scenario: Reviewing the onboarding hook
- **WHEN** a hunk of the patch that holds browser windows back for onboarding is read
- **THEN** it asks Clair's overlay files whether a browser window may open, or tells them the startup window was held back, and decides nothing itself

#### Scenario: Onboarding finished
- **WHEN** onboarding is finished and Chromium creates a browser window
- **THEN** the hook lets it open, and Chromium behaves as it does without the hook

### Requirement: The data reset hook
Clair's hooks MAY also tell Clair's code that the browser has finished shutting down, so a reset the user confirmed can delete the data (`data-reset`), and that a quit was called off, so the reset is dropped. That hook SHALL only make those calls, as "What Clair's Chromium hooks may do" requires of every hook.

#### Scenario: Reviewing the data reset hook
- **WHEN** a hunk of the patch for the data reset is read
- **THEN** it calls Clair's overlay files once the browser has shut down or when a quit is called off, or compiles them, and decides nothing itself

#### Scenario: A quit without a reset
- **WHEN** Clair quits and the user hasn't confirmed a reset
- **THEN** the hook deletes nothing, and Chromium quits as it does without it

### Requirement: The site search hook
One of Clair's hooks MAY hand each profile's search engines to Clair's code as Chromium creates them, for `search-engine`'s site searches. The hook SHALL only make that call. Which sites are added, and when, SHALL be decided in Clair's files.

#### Scenario: Reviewing the site search hook
- **WHEN** the hunk that hooks a profile's search engines is read
- **THEN** it calls into Clair's overlay files, and decides nothing itself

### Requirement: The content blocking hooks
Clair's hooks MAY also hand web pages' requests, responses and WebSocket connections, their navigations, the windows they open, and the frames a renderer creates, to Clair's content blocking (`content-blocking`). Those hooks SHALL only pass what they're given to Clair's code and act on its answer, as "What Clair's Chromium hooks may do" requires of every hook. Which requests are blocked and what a frame hides SHALL be decided in Clair's files.

#### Scenario: Reviewing a content blocking hook
- **WHEN** a hunk of a patch that hooks requests or frames for content blocking is read
- **THEN** it calls into Clair's overlay files and decides nothing itself

#### Scenario: Nothing on
- **WHEN** no content blocking list is on and a page loads
- **THEN** the hooks let every request through, and the page makes the same requests and renders as in the same ungoogled-chromium release

### Requirement: The extension name check
Clair MAY make Chromium's extension installer refuse an extension approved without a prompt when its name isn't the one the approval gives (`browser-import`, "An extension from a Clair export is the one shown"). An approval SHALL give a name only from Clair's files, and without one the installer SHALL behave as Chromium's.

#### Scenario: An install from the Chrome Web Store's page
- **WHEN** the user adds an extension from the store
- **THEN** no name is checked, and it installs as in the same ungoogled-chromium release

### Requirement: Rust crates Clair adds to the engine
Clair MAY build Rust crates into the engine that Chromium's tree doesn't carry, for `content-blocking` only. Each SHALL be named with its exact version and checksum among the engine's inputs, fetched from crates.io by the engine build and never at run time, and listed with its licence in `chrome://credits`.

#### Scenario: Reviewing the engine's crates
- **WHEN** the engine's inputs are read
- **THEN** each crate Clair adds has a pinned version and a checksum, and the engine build fails if a download doesn't match

#### Scenario: Credits
- **WHEN** a user opens `chrome://credits`
- **THEN** it lists adblock-rust and each crate Clair added, with their licences

### Requirement: Build files of Chromium's own crates
Clair's patches MAY also change the build file of a crate Chromium's tree has, only so that the crates above can use it: to let it be linked outside tests, or to turn on one of its features. It SHALL change none of the crate's code. Such a change counts as a build fix for "Changes to Chromium limited to hooks and identity".

#### Scenario: Reviewing a crate's build file
- **WHEN** a hunk that changes the build file of one of Chromium's crates is read
- **THEN** it lifts a restriction on who can use the crate or turns on a feature of it, and changes none of its code
