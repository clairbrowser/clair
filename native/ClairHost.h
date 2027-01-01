// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.
//
// ClairHost.h: the one contract between Chromium and Clair's native layer,
// ClairUI.framework.
//
// Chromium loads ClairUI.framework from Clair.app/Contents/Frameworks once it
// has built the main menu, takes the bundle's principal class, checks that it
// conforms to ClairUIEntryPoint, and calls +startWithHost: with its
// implementation of ClairHost. From then on, Chromium asks the entry point for
// a ClairWindow for every normal browser window it creates (+windowForBrowser:),
// handing it a ClairBrowser. ClairUI reaches Chromium only through the host and
// those browsers, and Chromium reaches ClairUI only through the entry point and
// the windows it returns.
//
// The header is plain Objective-C, so Chromium includes it from Objective-C++
// and Swift imports it as the ClairHost module (native/module.modulemap).
// Every call happens on the main thread.
//
// Rules for the window contract:
// - Push, coalesced. Chromium tells each ClairWindow, and the host's Spaces
//   observers, what changed, at most once per run-loop turn for each tab and
//   each Space. ClairUI never polls.
// - Snapshots, not pointers. Tabs, suggestions, downloads, extension actions
//   and infobars reach ClairUI as immutable value objects with IDs. A command
//   naming an ID that no longer exists does nothing.
// - Closing. ClairUI never closes a browser window itself: it calls
//   -requestClose, which runs Chromium's beforeunload flow. Chromium tells the
//   ClairWindow -browserDidClose when the window really closes, and the
//   ClairBrowser then ignores every call.
// - Activation. ClairUI never activates the app or orders the window front;
//   Chromium shows and activates its windows itself.
//
// It is an engine input (scripts/engine/engine-key.sh): a change here needs a new
// engine, so keep it small and add to it only what ClairUI needs.

#ifndef CLAIR_NATIVE_CLAIR_HOST_H_
#define CLAIR_NATIVE_CLAIR_HOST_H_

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

// Why relaunching Clair now, without asking, would interrupt the user. Each
// set bit is one reason; none set means a silent relaunch is safe. The reasons
// and values are Chromium's `smart_restart::RestartabilityState::
// SmartRestartStateFactor`, which the host returns as they are; a bit Chromium
// adds later passes through unnamed.
typedef NS_OPTIONS(NSUInteger, ClairRelaunchBlockers) {
  ClairRelaunchBlockersNone = 0,
  // An incognito or guest window is open; it doesn't come back after a
  // relaunch.
  ClairRelaunchBlockersIncognitoWindow = 1 << 0,
  // A page the user has interacted with has a `beforeunload` handler, so
  // quitting could ask "Leave site?".
  ClairRelaunchBlockersUnloadPrompt = 1 << 1,
  // A download is in progress; quitting would cancel it.
  ClairRelaunchBlockersDownloadInProgress = 1 << 2,
  // Audio is playing.
  ClairRelaunchBlockersAudioPlaying = 1 << 3,
  // A web app window is open.
  ClairRelaunchBlockersAppWindow = 1 << 4,
} NS_SWIFT_NAME(RelaunchBlockers);

// A tab's ID: Chromium's tab handle, stable for the tab's lifetime and never
// reused while Clair runs.
typedef NSInteger ClairTabID NS_SWIFT_NAME(TabID);

// No tab, as in a window whose last tab is closing.
static const ClairTabID ClairTabIDNone = -1;

// A browser window's ID, stable for its lifetime and never reused while Clair
// runs.
typedef NSInteger ClairBrowserID NS_SWIFT_NAME(BrowserID);

// No browser window.
static const ClairBrowserID ClairBrowserIDNone = 0;

// A Space's ID, a UUID string that never changes.
typedef NSString *ClairSpaceID NS_SWIFT_BRIDGED_TYPEDEF NS_SWIFT_NAME(SpaceID);

// A profile's ID: the base name of its directory in Clair's data folder, such
// as "Default" or "Profile 1", which never changes.
typedef NSString *ClairProfileID NS_SWIFT_BRIDGED_TYPEDEF NS_SWIFT_NAME(ProfileID);

// A pin's ID: the UUID string of a pinned tab or favorite, which never changes.
typedef NSString *ClairPinID NS_SWIFT_BRIDGED_TYPEDEF NS_SWIFT_NAME(PinID);

// A folder's ID: the UUID string of a folder in a Space's pinned section,
// which never changes.
typedef NSString *ClairFolderID NS_SWIFT_BRIDGED_TYPEDEF NS_SWIFT_NAME(FolderID);

// How deep folders nest, counting the outermost.
static const NSInteger ClairMaxFolderDepth = 7;

// A pinned or favorited split's ID: the UUID string of its record, which never
// changes.
typedef NSString *ClairPinnedSplitID NS_SWIFT_BRIDGED_TYPEDEF NS_SWIFT_NAME(PinnedSplitID);

// A bookmark's ID and a bookmark folder's: Chromium's bookmark node IDs,
// stable while Clair runs.
typedef int64_t ClairBookmarkID NS_SWIFT_NAME(BookmarkID);
typedef int64_t ClairBookmarkFolderID NS_SWIFT_NAME(BookmarkFolderID);

// No bookmark folder, as when one couldn't be added.
static const ClairBookmarkFolderID ClairBookmarkFolderIDNone = -1;

// How a link rule matches a link's URL, ignoring its fragment.
typedef NS_ENUM(NSInteger, ClairLinkRuleMatch) {
  // "URLs containing": the URL contains the text, ignoring case.
  ClairLinkRuleMatchContains = 0,
  // "URLs starting with": the URL starts with the text, read as a URL with its
  // scheme.
  ClairLinkRuleMatchPrefix = 1,
  // "domains matching": the URL's host is the domain or one of its
  // subdomains, over http or https.
  ClairLinkRuleMatchDomain = 2,
} NS_SWIFT_NAME(LinkRuleMatch);

// The four sections the filter lists are in.
typedef NS_ENUM(NSInteger, ClairBlockListSection) {
  ClairBlockListSectionAds = 0,
  ClairBlockListSectionTrackers = 1,
  ClairBlockListSectionCookieBanners = 2,
  // One per language or region.
  ClairBlockListSectionRegional = 3,
} NS_SWIFT_NAME(BlockListSection);

@protocol ClairBlockList;
@protocol ClairLinkRule;
@protocol ClairPin;
@protocol ClairPinnedItem;
@protocol ClairPinnedSplit;
@protocol ClairProfile;
@protocol ClairSpace;
@protocol ClairSpacesObserver;
@protocol ClairTab;

// What Chromium does for ClairUI. Chromium implements it.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairHost)
@protocol ClairHost <NSObject>

// The Chromium version compiled into the engine, such as "156.0.8078.73".
// It is also what websites and extensions see.
@property(nonatomic, readonly, copy) NSString *chromiumVersion;

// The ungoogled-chromium release the engine was built from, such as
// "156.0.8078.73-1".
@property(nonatomic, readonly, copy) NSString *ungoogledChromiumVersion;

// What would make a relaunch without asking interrupt the user right now.
- (ClairRelaunchBlockers)silentRelaunchBlockers;

// Quits and reopens Clair through Chromium's own graceful relaunch, which
// restores the open windows and tabs. Chromium's quit confirmations still
// apply, so the user can cancel, for example while a download is running.
- (void)relaunch;

// Tells Chromium that Sparkle's installer is waiting for Clair to quit and will
// then replace the app. From now on, any relaunch reopens Clair only once that
// has happened, so the new version opens, and opens once.
- (void)updateWillInstallOnQuit;

// Opens `url`, chrome:// URLs included, in a new foreground tab of the most
// recently active browser window that isn't blank, or in a new browser window if
// none is open.
- (void)openURL:(NSURL *)url NS_SWIFT_NAME(open(_:));

// Opens a blank window (-[ClairBrowser isBlank]) with no tab and the command bar
// open, on the profile of the most recently active window, or on that of the
// Space last shown when that window is incognito or guest, or there is none. Does
// nothing for the repeats of a key held down.
- (void)openBlankWindow;

// --- Spaces ---
// Spaces are app-wide and kept in Chromium's Local State. There is always at
// least one. Changes reach every observer, coalesced to once per run-loop turn
// for each Space and each tab.

// Every Space, in the user's order.
@property(nonatomic, readonly, copy) NSArray<id<ClairSpace>> *spaces;

// The Today tabs of a Space, in its order, across every browser window of the
// profile: every window showing the Space lists all of them, whichever window
// holds each. A Peek directly follows its parent, and the trailing pane of a
// split directly follows the leading pane and its Peek. The tabs of pinned tabs
// and favorites aren't among them: they reach ClairUI through their pins
// (-pinnedItemsInSpace:, -favoritesOfProfile:). An incognito, guest or blank
// window's Space (-[ClairBrowser shownSpaceID]) lists that window's tabs alone,
// whose `browserID` is its own. Empty for an unknown Space.
- (NSArray<id<ClairTab>> *)tabsInSpace:(ClairSpaceID)spaceID NS_SWIFT_NAME(tabs(inSpace:));

// Starts telling `observer` what changes. Chromium keeps it weakly.
- (void)addObserver:(id<ClairSpacesObserver>)observer NS_SWIFT_NAME(addObserver(_:));

// Adds a Space after the last one, using `profileID`, and returns its ID.
// `icon` is one emoji, or nil. An empty name or an unknown profile is ignored,
// and returns nil.
- (nullable ClairSpaceID)createSpaceNamed:(NSString *)name
                                     icon:(nullable NSString *)icon
                                  profile:(ClairProfileID)profileID
    NS_SWIFT_NAME(createSpace(named:icon:profile:));
// Renames a Space. An empty name is ignored.
- (void)renameSpace:(ClairSpaceID)spaceID to:(NSString *)name NS_SWIFT_NAME(renameSpace(_:to:));
// Sets a Space's icon, one emoji, or removes it with nil.
- (void)setIcon:(nullable NSString *)icon forSpace:(ClairSpaceID)spaceID
    NS_SWIFT_NAME(setIcon(_:forSpace:));
// Moves a Space to `index` in the order.
- (void)moveSpace:(ClairSpaceID)spaceID toIndex:(NSInteger)index NS_SWIFT_NAME(moveSpace(_:to:));
// Deletes a Space: each window showing it shows the Space before it, or the
// one after when it was first, then its tabs close in every window, each with
// its leave-page confirmation, and its pinned tabs and folders are removed.
// Ignored for the only Space. ClairUI asks the user first.
- (void)deleteSpace:(ClairSpaceID)spaceID NS_SWIFT_NAME(deleteSpace(_:));
// Moves a tab, with its Peek, to the top of another Space's list, or a pinned
// tab's bound tab, with its pin, to the end of that Space's pinned section,
// outside any folder. A tab of a split moves with the other, as one split, and
// a pinned split's with its item. Within a profile it keeps its page and its
// window. To a Space of another profile it reopens at its URL in that profile,
// without its Peek and without asking before leaving the page. A window whose
// active tab it was shows the destination Space with the tab, or the tab
// reopened from it, active; another window showing a still of it picks its next
// tab as if it had closed there.
- (void)moveTab:(ClairTabID)tabID toSpace:(ClairSpaceID)spaceID NS_SWIFT_NAME(move(tab:toSpace:));

// --- Media playback ---
// Each acts on the media session of the tab's page, as Chromium's own media
// controls do, in whichever window holds the tab, and does nothing for a tab
// whose -[ClairTab mediaPlayback] is none. The tab's new state arrives through
// -[ClairSpacesObserver tabDidChange:]. Resumes the page's paused media.
- (void)playMediaInTab:(ClairTabID)tabID NS_SWIFT_NAME(playMedia(tab:));
// Pauses the page's media.
- (void)pauseMediaInTab:(ClairTabID)tabID NS_SWIFT_NAME(pauseMedia(tab:));
// Ask the page for its previous or next track. They do nothing unless
// -[ClairTab mediaActions] holds the action.
- (void)previousMediaTrackInTab:(ClairTabID)tabID NS_SWIFT_NAME(previousMediaTrack(tab:));
- (void)nextMediaTrackInTab:(ClairTabID)tabID NS_SWIFT_NAME(nextMediaTrack(tab:));

// --- Pinned tabs, folders and favorites ---
// A pin is a saved item, kept in Chromium's Local State whether or not a page
// is open: a pinned tab belongs to a Space, a favorite to a profile. While its
// page is open, one tab is bound to it. A Space's pinned section lists items,
// each a pinned tab, a pinned split or a folder; a folder holds the same, up to
// ClairMaxFolderDepth folders deep. A profile's favorites are favorites and
// favorited splits. A pinned or favorited split holds two pins, in pane order,
// and takes one place: a call naming either of its pins moves, unpins or
// removes the whole split, and opening either opens both pages as a split.
// Changes reach every observer through -[ClairSpacesObserver
// pinnedItemsDidChange:inSpace:] and -favoritesDidChange:ofProfile:. A place in
// a Space's pinned section is an index among its items, pins and folders alike,
// or, with a folder, an index among the folder's own items, where a folder in
// it counts as one; a place among favorites is an index among them. An index
// past the end means the end. Every call naming a pin, folder, tab, Space or
// profile that doesn't exist, or a tab of an incognito, guest or blank window,
// does nothing.

// A Space's pinned items, in its order. Empty for an unknown Space.
- (NSArray<id<ClairPinnedItem>> *)pinnedItemsInSpace:(ClairSpaceID)spaceID
    NS_SWIFT_NAME(pinnedItems(inSpace:));
// A profile's favorites, in its order: each a favorite or a favorited split.
// Empty for an unknown profile.
- (NSArray<id<ClairPinnedItem>> *)favoritesOfProfile:(ClairProfileID)profileID
    NS_SWIFT_NAME(favorites(ofProfile:));

// Pins a Today tab at `index` in its Space's pinned section, or in
// `folderID`, a folder of that Space: the pin takes the tab's URL as its
// pinned URL, its page's title and icon, and its custom name and icon, and the
// tab, with its Peek, stays open and bound to it. A folder of another Space is
// ignored. A tab of a split of two Today tabs pins the split, as one pinned
// split with its ratio.
- (void)pinTab:(ClairTabID)tabID
      inFolder:(nullable ClairFolderID)folderID
       atIndex:(NSInteger)index NS_SWIFT_NAME(pin(tab:inFolder:at:));
// Makes a Today tab a favorite of its profile at `index`, as
// -pinTab:inFolder:atIndex: does.
- (void)favoriteTab:(ClairTabID)tabID atIndex:(NSInteger)index NS_SWIFT_NAME(favorite(tab:at:));
// Moves a pinned tab or favorite to `index` in `spaceID`'s pinned section, or
// in `folderID`, a folder of that Space, with its bound tab: within a Space it
// reorders, or moves into or out of a folder, and a favorite becomes a pinned
// tab. A folder of another Space is ignored. To a Space of another profile,
// the bound tab reopens at its URL in that profile, bound to the pin.
- (void)movePin:(ClairPinID)pinID
        toSpace:(ClairSpaceID)spaceID
         folder:(nullable ClairFolderID)folderID
        atIndex:(NSInteger)index NS_SWIFT_NAME(movePin(_:toSpace:folder:at:));
// Moves a pinned tab or favorite to `index` among the favorites of its
// profile (a pinned tab's is its Space's), with its bound tab.
- (void)movePin:(ClairPinID)pinID toFavoritesAtIndex:(NSInteger)index
    NS_SWIFT_NAME(movePin(_:toFavoritesAt:));
// Removes a pinned tab or favorite and closes its bound tab, if any, with its
// leave-page confirmation. Restore Last Closed Tab brings it back in place,
// in its folder while the folder exists.
- (void)removePin:(ClairPinID)pinID NS_SWIFT_NAME(removePin(_:));
// Separate Tabs on a pinned or favorited split: its two pins take its place,
// in pane order, each keeping its pinned URL, name and bound tab, and a split
// of their open tabs ends.
- (void)separatePinnedSplit:(ClairPinnedSplitID)splitID NS_SWIFT_NAME(separatePinnedSplit(_:));
// Loads the pinned URL in the bound tab as a new navigation, so Back returns.
- (void)returnToPinnedURL:(ClairPinID)pinID NS_SWIFT_NAME(returnToPinnedURL(_:));
// Makes the bound tab's current URL, title and icon the pin's.
- (void)replacePinnedURLWithCurrent:(ClairPinID)pinID NS_SWIFT_NAME(replacePinnedURLWithCurrent(_:));
// Sets the pinned URL. Ignored unless it is an http, https, file or chrome
// URL; ClairUI fixes up what the user typed first.
- (void)setPinnedURL:(NSURL *)url forPin:(ClairPinID)pinID NS_SWIFT_NAME(setPinnedURL(_:forPin:));
// Gives a tab, pinned tab or favorite a custom name, which the sidebar and the
// window's title show in place of its page's title. Nil, or a name that is
// empty once trimmed, clears it. A bound tab's name is its pin's.
- (void)setName:(nullable NSString *)name forTab:(ClairTabID)tabID NS_SWIFT_NAME(setName(_:forTab:));
- (void)setName:(nullable NSString *)name forPin:(ClairPinID)pinID NS_SWIFT_NAME(setName(_:forPin:));
// Gives a tab, pinned tab or favorite a custom icon, one emoji, which ClairUI
// shows in place of its page's. Nil removes it. A bound tab's icon is its pin's.
- (void)setIcon:(nullable NSString *)icon forTab:(ClairTabID)tabID NS_SWIFT_NAME(setIcon(_:forTab:));
- (void)setIcon:(nullable NSString *)icon forPin:(ClairPinID)pinID NS_SWIFT_NAME(setIcon(_:forPin:));
// Names the split holding the tab, as Arc does: its row shows the name in
// place of its pages' chips (split-view spec, "Naming a split"). A pinned or
// favorited split's name is its own, which -setName:forPinnedSplit: sets
// while its pages are closed. Nil, or a name that is empty once trimmed,
// clears it. Ignored outside a split.
- (void)setSplitName:(nullable NSString *)name forTab:(ClairTabID)tabID NS_SWIFT_NAME(setSplitName(_:forTab:));
- (void)setName:(nullable NSString *)name
    forPinnedSplit:(ClairPinnedSplitID)splitID NS_SWIFT_NAME(setName(_:forPinnedSplit:));

// --- Folders ---

// Adds an empty folder named `name` at `index` among `spaceID`'s pinned
// items, or in `folderID`, a folder of that Space, and returns its ID. A new
// folder is open. An empty name, once trimmed, an unknown Space, a folder of
// another Space or one that is ClairMaxFolderDepth deep is ignored, and
// returns nil.
- (nullable ClairFolderID)createFolderNamed:(NSString *)name
                                    inSpace:(ClairSpaceID)spaceID
                                     folder:(nullable ClairFolderID)folderID
                                    atIndex:(NSInteger)index
    NS_SWIFT_NAME(createFolder(named:inSpace:folder:at:));
// Renames a folder. An empty name, once trimmed, is ignored.
- (void)renameFolder:(ClairFolderID)folderID to:(NSString *)name NS_SWIFT_NAME(renameFolder(_:to:));
// Opens or closes a folder in every window of this Mac, and keeps it so
// across launches. It isn't part of the folder's record. A folder that
// closes lists, of the tabs in it, those a window shows and those that play or
// record (-[ClairPin isListed]).
- (void)setFolder:(ClairFolderID)folderID open:(BOOL)open NS_SWIFT_NAME(setFolder(_:open:));
// Moves a folder, with everything in it and the bound tabs, to `index` among
// `spaceID`'s pinned items, or in `folderID`, a folder of that Space: within
// its Space it reorders, or moves into or out of a folder. Bound tabs move as
// -movePin:toSpace:folder:atIndex: moves them, across profiles too, and a
// window whose active tab was one of them shows the Space. Ignored where
// the folder would go inside itself, or where it or a folder in it would be
// deeper than ClairMaxFolderDepth.
- (void)moveFolder:(ClairFolderID)folderID
           toSpace:(ClairSpaceID)spaceID
            folder:(nullable ClairFolderID)outerFolderID
           atIndex:(NSInteger)index NS_SWIFT_NAME(moveFolder(_:toSpace:folder:at:));
// Adds a copy of the folder right after it with a copy of everything in it, in
// order: the folders, closed as the copy is, and the pins' URLs, titles, names
// and icons, none open.
- (void)duplicateFolder:(ClairFolderID)folderID NS_SWIFT_NAME(duplicateFolder(_:));
// Removes a folder and everything in it, then closes the bound tabs, each with
// its leave-page confirmation. Restore Last Closed Tab brings it all back, in
// place. ClairUI asks the user first when a pin is in it.
- (void)deleteFolder:(ClairFolderID)folderID NS_SWIFT_NAME(deleteFolder(_:));
// Close This Folder: closes the bound tab of each pin the closed folder lists
// (-[ClairPin isListed]), at any depth, in whichever window holds it, each with
// its leave-page confirmation, as -[ClairBrowser clearToday] does. The pins
// stay.
- (void)closeTabsInFolder:(ClairFolderID)folderID NS_SWIFT_NAME(closeTabs(inFolder:));
// Adds a Space after the last, named after the folder, without an icon, using
// the folder's Space's profile; makes the folder's items its pinned items, in
// order, with their bound tabs; removes the folder; and returns the new
// Space's ID, or nil when nothing changed.
- (nullable ClairSpaceID)turnFolderIntoSpace:(ClairFolderID)folderID NS_SWIFT_NAME(turnFolderIntoSpace(_:));

// --- Profiles ---
// A profile is a Chromium profile: its own cookies, history, logins, extensions
// and downloads. Every Space uses one, and several Spaces may use the same one.
// There is always at least one profile. Changes reach every observer through
// -[ClairSpacesObserver profilesDidChange:].

// Every profile, in Chromium's order: the default profile first, then by name.
@property(nonatomic, readonly, copy) NSArray<id<ClairProfile>> *profiles;

// Creates a profile named `name`, with no Spaces, and calls `completion` with
// its ID once it exists, or with nil when it couldn't be created. An empty
// name is ignored, and calls `completion` with nil at once.
- (void)createProfileNamed:(NSString *)name
                completion:(void (^)(ClairProfileID _Nullable profileID))completion
    NS_SWIFT_NAME(createProfile(named:completion:));
// Renames a profile. An empty name is ignored. Its Spaces keep their names.
- (void)renameProfile:(ClairProfileID)profileID to:(NSString *)name NS_SWIFT_NAME(renameProfile(_:to:));
// Deletes a profile, its data folder and its favorites. Ignored for a profile
// a Space uses, and so for the last one. ClairUI asks the user first.
- (void)deleteProfile:(ClairProfileID)profileID NS_SWIFT_NAME(deleteProfile(_:));

// Makes a Space use another profile. Its tabs, in their order, reopen at their
// URLs in that profile, without their Peeks and without asking before leaving
// their pages; in each window showing the Space, the tab reopened from its
// active one becomes active. Its pinned tabs stay, and those with an open page
// reopen bound to them. ClairUI asks the user first when the Space has open
// tabs. Ignored for an unknown Space or profile, and for the profile the Space
// uses.
- (void)setProfile:(ClairProfileID)profileID forSpace:(ClairSpaceID)spaceID
    NS_SWIFT_NAME(setProfile(_:forSpace:));

// A profile's download location, read from its prefs, loading the profile if
// it isn't loaded yet: `directory` is the folder its downloads are saved to,
// and `asksWhereToSave` whether each download asks instead. `completion` runs
// once, on the main thread, with a nil `directory` for an unknown profile.
- (void)downloadSettingsForProfile:(ClairProfileID)profileID
                        completion:(void (^)(NSURL *_Nullable directory, BOOL asksWhereToSave))completion
    NS_SWIFT_NAME(downloadSettings(forProfile:completion:));
// Saves a profile's downloads to `directory`, and stops asking where to save.
- (void)setDownloadDirectory:(NSURL *)directory forProfile:(ClairProfileID)profileID
    NS_SWIFT_NAME(setDownloadDirectory(_:forProfile:));
// Makes each download of a profile ask where to save, or stop asking.
- (void)setAsksWhereToSave:(BOOL)asks forProfile:(ClairProfileID)profileID
    NS_SWIFT_NAME(setAsksWhereToSave(_:forProfile:));

// Opens `url` in a new foreground tab of a Space using `profileID`: in the
// most recently active browser window, or a new one if none is open, showing
// the Space of that profile it showed most recently, or else the profile's
// first Space. Ignored for a profile no Space uses.
- (void)openURL:(NSURL *)url inProfile:(ClairProfileID)profileID NS_SWIFT_NAME(open(_:inProfile:));

// --- Link rules ---
// The rules that send links from other apps to a Space, app-wide and kept in
// Chromium's Local State. Chromium matches every http or https link that macOS
// hands it from outside against them, in order, and opens a matching link in
// the first matching rule's Space. A rule whose Space is deleted goes with it.
// Only the Link Rules dialog reads them, when it opens, so there is no
// observer.

// Every rule, in order.
@property(nonatomic, readonly, copy) NSArray<id<ClairLinkRule>> *linkRules;
// Replaces every rule with `rules`, in their order, copying each one's
// properties. A rule with an unknown match, a text that
// -isValidLinkRuleText:forMatch: rejects or an unknown Space is dropped, as is
// one repeating an earlier rule's match and text. Not named `setLinkRules:`,
// which Swift would take for the read-only property's setter and not import.
- (void)replaceLinkRules:(NSArray<id<ClairLinkRule>> *)rules NS_SWIFT_NAME(replaceLinkRules(_:));
// Whether `text` can be the text of a rule matching as `match` says. Once
// trimmed, it is not empty and holds no whitespace, and then:
// - Contains, Prefix: it reads, with "https://" in front when it has no
//   scheme, as a valid http or https URL with a host.
// - Domain: it is a host alone, with no scheme, port, path, query or user, and
//   not an IP address.
- (BOOL)isValidLinkRuleText:(NSString *)text
                   forMatch:(ClairLinkRuleMatch)match NS_SWIFT_NAME(isValidLinkRuleText(_:for:));
// `text` as a rule matching as `match` keeps it, which the Link Rules dialog
// shows on choosing an option or leaving the field:
// - Prefix: "https://" in front when it has no scheme, then canonicalised, so
//   a bare domain gains a trailing "/".
// - Domain: a text that reads as a URL becomes its host; a valid domain stays.
// Otherwise, or when the text doesn't read, it is returned trimmed and
// unchanged.
- (NSString *)linkRuleText:(NSString *)text
                  forMatch:(ClairLinkRuleMatch)match NS_SWIFT_NAME(linkRuleText(_:for:));

// --- Sites ---
// The site of `url`, which a setting kept by site goes under: its registrable
// domain by Chromium's public suffix list, private registries included, so
// "example.co.uk" for www.example.co.uk and "a.github.io" for a.github.io. Its
// host when it has none, as localhost, an IP address or a public suffix. Nil
// for a URL without a host.
- (nullable NSString *)siteForURL:(NSURL *)url NS_SWIFT_NAME(site(for:));
// Whether Chromium counts `url`'s host as this computer: localhost, its
// subdomains and the loopback addresses, whatever the scheme and port.
- (BOOL)isLocalURL:(NSURL *)url NS_SWIFT_NAME(isLocal(_:));

// --- Content blocking ---
// Chromium blocks what the filter lists that are on name: requests, pop-ups
// and parts of pages. Which lists are on and which sites are excluded is for
// the whole app, incognito windows included, and kept in Chromium's Local
// State. Changes reach every observer through -[ClairSpacesObserver
// contentBlockingDidChange], coalesced to once per run-loop turn.

// Every filter list Clair offers, on or not, in the order to show them:
// section by section.
@property(nonatomic, readonly, copy) NSArray<id<ClairBlockList>> *blockLists;

// The -listID of every list that's on, in the order of `blockLists`. None until
// ClairUI sets some.
@property(nonatomic, readonly, copy) NSArray<NSString *> *enabledBlockListIDs;

// Turns exactly these lists on. IDs that aren't in `blockLists` are ignored. A
// list turned off stops blocking at once. One turned on starts once Chromium
// has read it, after downloading it if it has to. Pages that are open keep what
// was done to them until they reload. `asDefaults` says that they are the
// defaults and not what the user chose, and leaves `blockListsWereChosen` as it
// is.
- (void)setEnabledBlockListIDs:(NSArray<NSString *> *)listIDs
                    asDefaults:(BOOL)asDefaults NS_SWIFT_NAME(setEnabledBlockListIDs(_:asDefaults:));

// Whether the user ever chose which lists are on.
@property(nonatomic, readonly) BOOL blockListsWereChosen;

// Starts blocking with the lists that are on. Until then nothing is blocked,
// whatever is on. ClairUI calls it once, from +startWithHost:, when it has the
// settings that turn blocking off, after setting the defaults if it does. A
// later call does nothing.
- (void)startContentBlocking;

// The sites whose pages nothing is blocked on, each as -siteForURL: gives it,
// in no order that means anything.
@property(nonatomic, readonly, copy) NSArray<NSString *> *contentBlockingExcludedSites;

// Excludes `site`, or stops excluding it. It counts for a page by the page's own
// site, whatever sites its frames are from, and applies when the page next
// loads.
- (void)setContentBlockingExcluded:(BOOL)excluded
                           forSite:(NSString *)site NS_SWIFT_NAME(setContentBlockingExcluded(_:forSite:));

// --- App settings ---

// Whether Cmd+Q and Clair > Quit Clair ask first, in a dialog on the window
// (-[ClairWindow showQuitConfirmation]): Chromium's warn-before-quitting
// setting, on unless the user turned it off. Setting it applies at once.
@property(nonatomic) BOOL warnsBeforeQuitting;

// Quits as Clair > Quit Clair does, without the warn-before-quitting dialog.
// Chromium still asks about downloads in progress.
- (void)quitWithoutWarning;

// --- Resetting Clair ---

// Deletes everything Clair keeps for the user and quits, for a reset the user
// has confirmed. Nothing asks again: downloads in progress are cancelled, and
// neither warnsBeforeQuitting's dialog nor a page's "Leave site?" shows. Clair
// doesn't reopen, and its next launch is a first run.
//
// The quit starts after this returns. ClairUI closes its own windows first,
// which Chromium doesn't know about. The data is deleted at the end of the
// quit, once nothing uses it: the data folder with every profile, the caches,
// the web apps installed from that folder, Clair's preferences and its
// keychain item. The last two stay when Clair runs with a data folder other
// than its default one, which shares them.
//
// The request is dropped, and a later quit deletes nothing, when the quit is
// called off or Clair ends before it's done. It does nothing while Clair is
// already quitting.
- (void)deleteAllDataAndQuit;

// --- Importing from another browser ---

// Writes an import plan: `plan` is the UTF-8 JSON of ClairUI's `ImportPlan`,
// version 1, which ClairUI has read from the source. Chromium creates its new
// profiles and Spaces, writes its pins, folders, splits, favorites and Today
// tabs, bookmarks, history and favicons, and installs its extensions from the
// Chrome Web Store, skipping what the destination already has. It calls
// `progress` as it goes, with the fraction done (0 to 1) and the phase it is in
// ("profiles", "sidebar", "bookmarks", "history", "favicons" or "extensions"),
// and `completion` once, when everything is done, extension installs included,
// with the summary's UTF-8 JSON: counts per item kind imported and already in
// Clair, and what was skipped, with a reason code, the item's name or URL, its
// `kind` (an item kind's name, or "icons") and its source `profile`; a skipped
// profile has no kind, and a skipped import neither.
// A plan it can't read, or one sent while another import runs, completes at
// once with a summary skipping it as "importFailed". When the import ends,
// Chromium removes the plan's `folder`, the import's private folder in the
// user's temporary directory that holds the copies it names, and at launch any
// such folder an earlier run left.
//
// Besides what another browser has, a plan from a Clair export gives:
// - a tab's `icon`, its custom emoji, and a split's `name`;
// - a Space's `position` in the app's order. The Spaces the import creates
//   follow the existing ones in the order of their positions, whichever
//   profiles they use, rather than in the plan's;
// - `favicons` as {"iconFiles": folder}: a folder with `icons.json` and
//   `icons/`, as -makeExportSnapshotOfProfiles: writes them;
// - an extension's `checksName`: true to install it only when the store's
//   extension of that ID has the plan's name, which the user was shown. The
//   file may come from someone else, and name one extension with another's ID.
- (void)applyImportPlan:(NSData *)plan
               progress:(void (^)(double fraction, NSString *phase))progress
             completion:(void (^)(NSData *summary))completion
    NS_SWIFT_NAME(applyImportPlan(_:progress:completion:));

// --- Exporting Clair's data ---

// Reads what an export holds of these profiles, by -profileID, for ClairUI to
// write to the user's file. The window shown keeps its Space and tab. A profile
// whose tabs haven't come back since the launch gets them back first, which
// loads the page of its selected tab. It calls `progress` as it goes, with the
// fraction done (0 to 1) and the phase it is in ("sidebar", "bookmarks",
// "history" or "favicons"), and `completion` once, with the snapshot's UTF-8
// JSON:
//
//   { "version": 1,
//     "profiles": [ { "id": "<profileID>", "name": "Work",
//                     "spaces": [ { "name", "icon", "position",
//                                   "pinned": [item], "today": [item] } ],
//                     "favorites": [item],
//                     "bookmarks": [bookmark],
//                     "extensions": [extension],
//                     "history": "<file>", "iconFiles": "<folder>" } ],
//     "linkRules": [ { "match", "text", "profile": "<profileID>",
//                      "space": <index in the profile's "spaces"> } ] }
//
// Items, bookmarks and extensions have an import plan's shapes, and "position"
// is the Space's place in the app's order. What can be large is in files in
// `folder`, which only the user can read: "history", left out unless
// `includesHistory`, in the form of Safari's `History.json`, and in "iconFiles"
// `icons.json`, {"icons": [{"file", "url", "pages": ["<page URL>"]}]}, beside
// `icons/`, which has each file. ClairUI makes `folder`, in the user's
// temporary directory, and removes it.
//
// The snapshot is nil when anything but an icon couldn't be read, when the
// export got no further for a minute, when no regular window is open, or while
// another export runs. `problem` then says what it was, when it's known:
// "profile", "bookmarks" or "history" for what couldn't be read of the profile
// `profileID`, or "disk" when a file in `folder` couldn't be written.
- (void)makeExportSnapshotOfProfiles:(NSArray<NSString *> *)profileIDs
                    includingHistory:(BOOL)includesHistory
                          intoFolder:(NSURL *)folder
                            progress:(void (^)(double fraction, NSString *phase))progress
                          completion:(void (^)(NSData *_Nullable snapshot, NSString *_Nullable problem,
                                               ClairProfileID _Nullable profileID))completion
    NS_SWIFT_NAME(makeExportSnapshot(ofProfiles:includingHistory:intoFolder:progress:completion:));

// --- The sidebar's records ---
// The sidebar as one record for each item, which ClairUI backs up and syncs with
// the user's other Macs. A change to any of them reaches every observer that has
// -[ClairSpacesObserver sidebarRecordsDidChange].

// Every record, as UTF-8 JSON:
//
//   { "records": [record], "unread": ["<Space ID>"] }
//
// "unread" are the Spaces whose Today tabs haven't come back since the launch,
// so that none is listed: it doesn't mean they have none. Every record has an
// "id", a UUID that is the same on every Mac, and a "kind":
//
//   "profile"  "name", and of this Mac alone "directory", its ClairProfileID,
//              and "default": true for the default profile
//   "space"    "name", "icon", "profile", "order"
//   "folder"   a place, "name"
//   "split"    a place, "ratio", "name": a pinned or favorited split
//   "pin"      a place, or "split" and "pane" in a split; "url", "title",
//              "name", "icon"
//   "tab"      a Today tab: "space", "order", "url", "title", "name", "icon",
//              "used", when it was last in use, in milliseconds since 1970, and
//              for the leading pane of a split "split": {"with": "<the other
//              tab's ID>", "ratio", "name"}
//
// A place is "order" with "space", and "folder" in one, or with "profile" among
// its favorites; "profile" is a profile record's ID. "order" is a sort key,
// compared as bytes, then by ID. An empty "name", "icon" or "folder" is left
// out. A pin and a tab also have "iconKey", which changes with the page's icon,
// and "stays": true where their address means nothing on another Mac. An item
// keeps its ID as it's pinned or unpinned, and changes its kind.
@property(nonatomic, readonly, copy) NSData *sidebarRecords;
// The page's icon of a pin or a Today tab, as PNG data, or nil.
- (nullable NSData *)pageIconOfSidebarItem:(NSString *)itemID NS_SWIFT_NAME(pageIcon(ofSidebarItem:));
// Applies UTF-8 JSON of records as another Mac or a backup has them:
//
//   { "put": [record], "remove": ["<ID>"], "force": bool }
//
// Each record in "put" is added, or takes the place of the one with its ID; it
// may bring its page's icon, as "iconData", a PNG in base64. New tabs join
// without loading, and a tab whose page is loaded keeps its page whatever its
// "url". What is removed closes without asking, and comes back with Restore Last
// Closed Tab. Without "force", a tab in use stays: one a window shows, that
// plays or records, or whose page would ask before it's left. What a removed
// Space or folder still holds moves to the first Space, or to where the folder
// was. The only Space stays. Returns UTF-8 JSON:
//
//   { "kept": ["<ID>"], "waiting": ["<ID>"] }
//
// what wasn't removed, and what couldn't be put yet, since its Space or profile
// isn't here or its profile's tabs haven't come back. Either can be sent again.
- (NSData *)applySidebarChanges:(NSData *)changes NS_SWIFT_NAME(applySidebarChanges(_:));
// Brings back the Today tabs of every profile a Space uses, which may load the
// page of each one's selected tab, and calls `completion` with whether all came.
// It needs a regular window, whose Space and tab stay as they are.
- (void)bringBackTabsWithCompletion:(void (^)(BOOL all))completion NS_SWIFT_NAME(bringBackTabs(completion:));
// Makes `recordID`, a UUID, the ID of a profile's record, as another Mac has it
// for the profile it's matched with. Returns NO for an unknown profile and for an
// ID another profile here has.
- (BOOL)setRecordID:(NSString *)recordID forProfile:(ClairProfileID)profileID
    NS_SWIFT_NAME(setRecordID(_:forProfile:));
// Whether Chromium writes down what the user removes from the sidebar, for
// ClairUI to remove on other Macs. Kept across launches; turning it on or off
// starts with none.
@property(nonatomic) BOOL keepsSidebarRemovals;
// The IDs of what the user closed, removed or deleted, until ClairUI has them
// forgotten. One that's in the records again was brought back.
@property(nonatomic, readonly, copy) NSArray<NSString *> *sidebarRemovals;
- (void)forgetSidebarRemovals:(NSArray<NSString *> *)itemIDs NS_SWIFT_NAME(forgetSidebarRemovals(_:));
// Until when Today tabs without "stays" may close by themselves: after it,
// ClairUI hasn't heard lately enough whether another Mac used them. Chromium
// compares it each time it looks for idle tabs. Nil, as at launch, for no limit.
@property(nonatomic, copy, nullable) NSDate *closesSyncedTabsUntil;

// --- Onboarding ---

// Tells Chromium the user clicked Get Started: onboarding is finished. Chromium
// records that in Local State, stops holding browser windows back and opens
// the first one by running the startup launch it held, so session restore and
// the startup settings apply as on any launch. ClairUI closes its onboarding
// window first. A second call does nothing.
- (void)finishOnboarding;

@end

// ---------------------------------------------------------------------------
// The window contract.
// ---------------------------------------------------------------------------

// The kind of profile a browser window shows.
typedef NS_ENUM(NSInteger, ClairProfileKind) {
  ClairProfileKindRegular = 0,
  // An off-the-record profile: the window uses a dark appearance and says
  // "Incognito" in its sidebar.
  ClairProfileKindIncognito = 1,
  // A guest profile.
  ClairProfileKindGuest = 2,
} NS_SWIFT_NAME(ProfileKind);

// What a tab is doing, one bit each. ClairUI shows screen capture as an
// indicator in the URL field, and the camera, the microphone and sharing as a
// dot on the tab's row.
typedef NS_OPTIONS(NSUInteger, ClairTabIndicators) {
  ClairTabIndicatorsNone = 0,
  // The page is capturing the camera.
  ClairTabIndicatorsCamera = 1 << 0,
  // The page is capturing the microphone.
  ClairTabIndicatorsMicrophone = 1 << 1,
  // The page is using the user's location. Unused by ClairUI: kept so its
  // removal doesn't cost an engine build.
  ClairTabIndicatorsLocation = 1 << 2,
  // The page is capturing the screen, a window or a tab.
  ClairTabIndicatorsScreenCapture = 1 << 3,
  // A permission request from the page was blocked.
  ClairTabIndicatorsBlockedPermission = 1 << 4,
  // Another page, or an extension, is capturing this tab.
  ClairTabIndicatorsShared = 1 << 5,
} NS_SWIFT_NAME(TabIndicators);

// How secure Chromium rates a tab's page.
typedef NS_ENUM(NSInteger, ClairSecurityLevel) {
  // Neither secure nor insecure: Clair's own pages, a page this Mac serves over
  // HTTP, a page that failed to load, one that hasn't arrived yet.
  ClairSecurityLevelNone = 0,
  // HTTPS with a valid certificate and nothing insecure on the page.
  ClairSecurityLevelSecure = 1,
  // Plain HTTP, or insecure content on the page.
  ClairSecurityLevelWarning = 2,
  // A certificate error, malware or phishing.
  ClairSecurityLevelDangerous = 3,
} NS_SWIFT_NAME(SecurityLevel);

// Whether a tab's page has media the browser can control: what Chromium's own
// media controls would list. A sound of a few seconds at most, such as a
// notification's, and a page that only captures the microphone or camera have
// none.
typedef NS_ENUM(NSInteger, ClairMediaPlayback) {
  ClairMediaPlaybackNone = 0,
  ClairMediaPlaybackPlaying = 1,
  // Paused by the user, the page or the system, and able to resume.
  ClairMediaPlaybackPaused = 2,
} NS_SWIFT_NAME(MediaPlayback);

// The track actions a tab's page offers, through the Media Session API's
// handlers.
typedef NS_OPTIONS(NSUInteger, ClairMediaActions) {
  ClairMediaActionsNone = 0,
  ClairMediaActionsPreviousTrack = 1 << 0,
  ClairMediaActionsNextTrack = 1 << 1,
} NS_SWIFT_NAME(MediaActions);

// The side of a split a tab goes to.
typedef NS_ENUM(NSInteger, ClairSplitSide) {
  ClairSplitSideLeading = 0,
  ClairSplitSideTrailing = 1,
} NS_SWIFT_NAME(SplitSide);

// Where something chosen in the window opens.
typedef NS_ENUM(NSInteger, ClairOpenDisposition) {
  // Navigates the active tab.
  ClairOpenDispositionCurrentTab = 0,
  // Opens a new active tab, at the top of the tab list.
  ClairOpenDispositionNewForegroundTab = 1,
  // Opens a new tab at the top of the tab list, leaving the active tab active.
  // A suggestion opens its page again rather than switch to an open tab, and
  // its session goes on, so the command bar can stay open.
  ClairOpenDispositionNewBackgroundTab = 2,
  // Opens a new browser window.
  ClairOpenDispositionNewWindow = 3,
  // Navigates the active tab, the page taking the place of the one it shows in
  // its history, so Back can't return to that one: for a split's new pane, on
  // its new tab page. A suggestion that switches to an open tab instead closes
  // the active tab.
  ClairOpenDispositionReplacingCurrentPage = 4,
  // For a suggestion alone: shows the page as the trailing, focused pane of a
  // split with the row the window shows, as -[ClairBrowser
  // splitTab:withTab:side:] makes it. A suggestion with a tab match brings that
  // tab into the split. Where no split can be made, as with a tab of another
  // Space, of another split or of another incognito or blank window, it opens
  // as with NewForegroundTab.
  ClairOpenDispositionSplit = 5,
} NS_SWIFT_NAME(OpenDisposition);

// Why the command bar is open, or what else a session of suggestions is for.
typedef NS_ENUM(NSInteger, ClairCommandBarMode) {
  // Cmd+T, File > New Tab or the sidebar's "New Tab" row: opens empty, and
  // the choice opens in a new tab.
  ClairCommandBarModeNewTab = 0,
  // Cmd+L or a click on the URL field: opens on the active tab's full URL,
  // and the choice navigates the active tab.
  ClairCommandBarModeCurrentTab = 1,
  // The URL edited in the developer bar, which isn't the command bar: opens on
  // the active tab's full URL, and the choice navigates the active tab. Its
  // suggestions are Chromium's alone: a page open in another tab loads as any
  // other, none offers a site search, and an empty query lists only the most
  // visited sites.
  ClairCommandBarModeAddressBar = 2,
} NS_SWIFT_NAME(CommandBarMode);

// The side DevTools is docked to in the card.
typedef NS_ENUM(NSInteger, ClairDevToolsDockSide) {
  // Not docked: DevTools is in its own window, or closed.
  ClairDevToolsDockSideNone = 0,
  ClairDevToolsDockSideRight = 1,
  ClairDevToolsDockSideBottom = 2,
  ClairDevToolsDockSideLeft = 3,
} NS_SWIFT_NAME(DevToolsDockSide);

// How the active tab's docked DevTools and its page share the card. This is
// Chromium's DevToolsContentsResizingStrategy: DevTools fills the card, and
// the page sits on top of it at `pageBounds`, as
// ApplyDevToolsContentsResizingStrategy() lays them out.
typedef struct NS_SWIFT_NAME(DevToolsLayout) {
  ClairDevToolsDockSide dockSide;
  // The page's bounds within the card, in points, with the origin at the
  // card's top-left corner. Empty, with `hidesPage` false, means that the
  // page fills the card.
  NSRect pageBounds;
  // DevTools asks for the page to be hidden.
  bool hidesPage;
} ClairDevToolsLayout;

// What -[ClairBrowser toggleDevToolsPanel:] opens DevTools on.
typedef NS_ENUM(NSInteger, ClairDevToolsPanel) {
  ClairDevToolsPanelConsole = 0,
  ClairDevToolsPanelNetwork = 1,
  // The Elements panel, picking an element of the page.
  ClairDevToolsPanelInspect = 2,
} NS_SWIFT_NAME(DevToolsPanel);

// The state of find in page in the active tab.
typedef struct NS_SWIFT_NAME(FindResult) {
  // The 1-based position of the selected match, or 0 when there's none.
  NSInteger activeMatch;
  // How many matches the page has so far.
  NSInteger matchCount;
  // Whether the search has finished; until then, `matchCount` may grow.
  bool finished;
} ClairFindResult;

// A surface in the window that Chromium's bubbles attach to.
typedef NS_ENUM(NSInteger, ClairAnchorKind) {
  // The URL field's site-controls button: page info, permission prompts and
  // the popups of extensions that aren't pinned.
  ClairAnchorKindSiteControls = 0,
  // One of the URL field's indicators, named by the matching
  // ClairTabIndicators value.
  ClairAnchorKindIndicator = 1,
  // A pinned extension action's button, named by its extension ID.
  ClairAnchorKindExtensionAction = 2,
  // The downloads button.
  ClairAnchorKindDownloads = 3,
  // The developer bar's button before the URL, for page info opened from it.
  ClairAnchorKindSiteInfo = 4,
} NS_SWIFT_NAME(AnchorKind);

// The edge of an anchor rectangle that a bubble attaches to.
typedef NS_ENUM(NSInteger, ClairAnchorEdge) {
  // The rectangle's trailing edge: a control in the sidebar, with the bubble
  // to its right.
  ClairAnchorEdgeTrailing = 0,
  // The rectangle's bottom edge: the card's top-leading corner, used while the
  // sidebar is hidden, revealed as an overlay, or the window is in full screen.
  ClairAnchorEdgeBottom = 1,
} NS_SWIFT_NAME(AnchorEdge);

// Where a bubble attaches.
typedef struct NS_SWIFT_NAME(BubbleAnchor) {
  // The rectangle, in the window's coordinates (origin at the bottom left).
  NSRect rect;
  ClairAnchorEdge edge;
} ClairAnchor;

// What the user chose in an infobar.
typedef NS_ENUM(NSInteger, ClairInfobarAction) {
  ClairInfobarActionOK = 0,
  ClairInfobarActionCancel = 1,
  ClairInfobarActionLink = 2,
  // The infobar's close button.
  ClairInfobarActionDismiss = 3,
} NS_SWIFT_NAME(InfobarAction);

// What a suggestion in the command bar is.
typedef NS_ENUM(NSInteger, ClairSuggestionKind) {
  // A search with the default search engine, or with a keyword's engine.
  ClairSuggestionKindSearch = 0,
  // A URL as typed.
  ClairSuggestionKindURL = 1,
  // A page from history or the most visited sites.
  ClairSuggestionKindHistory = 2,
  // A tab open in this profile.
  ClairSuggestionKindOpenTab = 3,
  // A page the user bookmarked, whether bookmarks or history suggested it.
  // It never has an icon of its own.
  ClairSuggestionKindBookmark = 4,
} NS_SWIFT_NAME(SuggestionKind);

// Where a download is.
typedef NS_ENUM(NSInteger, ClairDownloadState) {
  ClairDownloadStateInProgress = 0,
  ClairDownloadStatePaused = 1,
  ClairDownloadStateComplete = 2,
  // The user cancelled it.
  ClairDownloadStateCancelled = 3,
  // It ended without its file in any other way: it failed, was blocked, or
  // something else cancelled it. `failure` and `failureText` say why, and it may
  // be resumable.
  ClairDownloadStateInterrupted = 4,
} NS_SWIFT_NAME(DownloadState);

// Why a download was interrupted, where ClairUI has the words for it. Chromium's
// own, in `failureText`, say the rest.
typedef NS_ENUM(NSInteger, ClairDownloadFailure) {
  // Any other reason. Without a `failureText`, nothing more is worth saying.
  ClairDownloadFailureOther = 0,
  // The Mac lost its connection, or has none.
  ClairDownloadFailureNoConnection = 1,
  // The server doesn't have the file.
  ClairDownloadFailureFileNotAvailable = 2,
  // An extension cancelled it.
  ClairDownloadFailureCancelledByExtension = 3,
} NS_SWIFT_NAME(DownloadFailure);

// How -[ClairBrowser captureFullPageOfTab:…] ended.
typedef NS_ENUM(NSInteger, ClairPageCaptureResult) {
  // The picture is in the file.
  ClairPageCaptureResultDone = 0,
  // The page couldn't be captured, crashed or went to another address, or the
  // file couldn't be written.
  ClairPageCaptureResultFailed = 1,
  // The user closed the tab, which needs no explanation.
  ClairPageCaptureResultTabClosed = 2,
} NS_SWIFT_NAME(PageCaptureResult);

// The whole app's download progress, as the Dock shows it: the running
// downloads of every profile, paused ones included.
typedef struct {
  // How many downloads are running; with none, there's no progress to show.
  NSInteger count;
  // Whether any of them has an unknown size. The Dock then shows no ring.
  bool isIndeterminate;
  // Bytes received over bytes expected, for the downloads of known size.
  double fraction;
} ClairDownloadProgress NS_SWIFT_NAME(DownloadProgress);

// An infobar on a tab, such as "Clair is being controlled by automated test
// software" or an extension debugging the browser. Chromium implements it as
// a snapshot.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairInfobar)
@protocol ClairInfobar <NSObject>
// Unique among the tab's infobars while it shows.
@property(nonatomic, readonly) NSInteger infobarID;
// The infobar's text.
@property(nonatomic, readonly, copy) NSString *message;
// The link after the message, if it has one.
@property(nonatomic, readonly, copy, nullable) NSString *linkText;
// The default button's label, if it has one.
@property(nonatomic, readonly, copy, nullable) NSString *okButtonLabel;
// The other button's label, if it has one.
@property(nonatomic, readonly, copy, nullable) NSString *cancelButtonLabel;
// The icon before the message, if it has one.
@property(nonatomic, readonly, nullable) NSImage *icon;
@end

// A tab, as a snapshot of its state when Chromium posted it. Chromium
// implements it.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairTab)
@protocol ClairTab <NSObject>
@property(nonatomic, readonly) ClairTabID tabID;
// The page's title, or what Chromium shows for a page without one.
@property(nonatomic, readonly, copy) NSString *title;
// The URL the tab shows, which is the pending URL while a navigation the user
// started hasn't committed, or nil when it has none or isn't a valid NSURL.
@property(nonatomic, readonly, copy, nullable) NSURL *url;
// The full URL formatted for people, as Chromium's omnibox shows it while
// editing: unescaped, with internationalized domain names in Unicode.
@property(nonatomic, readonly, copy) NSString *urlText;
// The URL's host formatted for people, with internationalized domain names in
// Unicode, or nil when the URL has no host.
@property(nonatomic, readonly, copy, nullable) NSString *displayHost;
// Whether the tab shows the new tab page.
@property(nonatomic, readonly) BOOL isNewTabPage;
// Whether Chromium rates the page as not secure (its WARNING and DANGEROUS
// security levels): plain HTTP, certificate errors, active mixed content.
@property(nonatomic, readonly) BOOL isNotSecure;
// Chromium's rating of the page, for what `isNotSecure` can't tell apart.
@property(nonatomic, readonly) ClairSecurityLevel securityLevel;
// The page's favicon, or nil while it has none, as on the new tab page.
@property(nonatomic, readonly, nullable) NSImage *favicon;
// Whether the tab is loading a new document in its main frame, the state in
// which Chromium's toolbar shows stop and its tab strip a spinner
// (WebContents::IsLoading() && ShouldShowLoadingUI()). A frame loading on its
// own or a same-document navigation doesn't count.
@property(nonatomic, readonly) BOOL isLoading;
// How far that load has got, from 0 to 1 (WebContents::GetLoadProgress()).
// Only meaningful while `isLoading`. Unused by ClairUI, whose indicator runs on
// time: kept so its removal doesn't cost an engine build.
@property(nonatomic, readonly) double loadProgress;
// Whether back and forward can go anywhere.
@property(nonatomic, readonly) BOOL canGoBack;
@property(nonatomic, readonly) BOOL canGoForward;
// Whether the tab is playing sound, or has recently.
@property(nonatomic, readonly) BOOL isAudible;
// Whether the user muted the tab.
@property(nonatomic, readonly) BOOL isMuted;
// Whether the page plays or has paused media the browser can control, audio
// or video alike.
@property(nonatomic, readonly) ClairMediaPlayback mediaPlayback;
// Whether the page plays any media now: also what `mediaPlayback` leaves out as
// the browser can't control it, a video without sound or muted from its start
// and a sound of a few seconds.
@property(nonatomic, readonly) BOOL isPlayingMedia;
// The track actions the page offers. None while `mediaPlayback` is none.
@property(nonatomic, readonly) ClairMediaActions mediaActions;
// Whether the page's renderer crashed or was killed; the card shows the
// crashed-page view instead of the page.
@property(nonatomic, readonly) BOOL isCrashed;
// Whether -[ClairBrowser captureFullPageOfTab:…] can take a picture of the
// page: not the new tab page, a PDF, a tab whose first page hasn't loaded, nor a
// page whose renderer is gone.
@property(nonatomic, readonly) BOOL canCaptureFullPage;
// The indicators the URL field shows for the tab.
@property(nonatomic, readonly) ClairTabIndicators indicators;
// The tab's infobars, top first.
@property(nonatomic, readonly, copy) NSArray<id<ClairInfobar>> *infobars;
// The tab this one is a Peek of, or ClairTabIDNone for a normal tab. A Peek
// follows its parent directly in the tab order.
@property(nonatomic, readonly) ClairTabID peekParentID;
// The tab's Peek, or ClairTabIDNone.
@property(nonatomic, readonly) ClairTabID peekID;
// The Space the tab belongs to. A Peek's is its parent's, and a pinned tab's
// its pin's. A tab in an incognito, guest or blank window has its window's own
// Space. Empty for a favorite's tab, which belongs to its profile.
@property(nonatomic, readonly, copy) ClairSpaceID spaceID;
// The browser window that holds the tab.
@property(nonatomic, readonly) ClairBrowserID browserID;
// The pin the tab is bound to, or nil for a Today tab, a Peek and a tab in an
// incognito, guest or blank window.
@property(nonatomic, readonly, copy, nullable) ClairPinID pinID;
// The tab's custom name, which rows and the window's title show in place of
// `title`, or nil. A bound tab's is its pin's.
@property(nonatomic, readonly, copy, nullable) NSString *name;
// The tab's custom icon, one emoji, which ClairUI shows in place of `favicon`,
// or nil. A bound tab's is its pin's.
@property(nonatomic, readonly, copy, nullable) NSString *customIcon;
// The other tab of the tab's split, or ClairTabIDNone outside a split. A split
// holds two tabs of one window, shown side by side; the active tab is the
// focused pane. Its tabs are two Today tabs or a pinned or favorited split's,
// never a lone pinned tab's or favorite's.
@property(nonatomic, readonly) ClairTabID splitPartnerID;
// Whether the tab is a split's leading pane. NO outside a split.
@property(nonatomic, readonly) BOOL isLeadingPane;
// The leading pane's share of the page area's width, from 0 to 1, the same for
// both tabs of a split: 0.5 for a new split. 0.5 outside a split.
@property(nonatomic, readonly) double splitRatio;
// The name of the tab's split, the same for both its tabs, or nil: unnamed or
// outside a split. A pinned or favorited split's is its own (split-view spec,
// "Naming a split").
@property(nonatomic, readonly, copy, nullable) NSString *splitName;
@end

// A pinned tab or favorite, as a snapshot. Chromium implements it.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairPin)
@protocol ClairPin <NSObject>
@property(nonatomic, readonly, copy) ClairPinID pinID;
// Whether it is a favorite rather than a pinned tab.
@property(nonatomic, readonly) BOOL isFavorite;
// A pinned tab's Space, or nil for a favorite. A pin in a folder is in the
// folder's Space.
@property(nonatomic, readonly, copy, nullable) ClairSpaceID spaceID;
// The folder holding the pinned tab, or nil outside one and for a favorite.
@property(nonatomic, readonly, copy, nullable) ClairFolderID folderID;
// A favorite's profile, or for a pinned tab its Space's.
@property(nonatomic, readonly, copy) ClairProfileID profileID;
// The pinned URL: what opens when the pin is selected without a page, and
// what Back to Pinned URL loads.
@property(nonatomic, readonly, copy) NSURL *url;
// The page's title when the bound tab was last at the pinned URL, or the URL
// formatted for people when there has never been one. Never empty.
@property(nonatomic, readonly, copy) NSString *title;
// The custom name, or nil.
@property(nonatomic, readonly, copy, nullable) NSString *name;
// The custom icon, one emoji, or nil.
@property(nonatomic, readonly, copy, nullable) NSString *customIcon;
// The page's icon when the bound tab was last at the pinned URL, or nil.
@property(nonatomic, readonly, nullable) NSImage *icon;
// The bound tab, or ClairTabIDNone while the pin's page isn't open.
@property(nonatomic, readonly) ClairTabID tabID;
// The bound tab's snapshot and then its Peek's, if it has one; empty while
// unbound. Later changes reach ClairUI through -[ClairSpacesObserver
// tabDidChange:].
@property(nonatomic, readonly, copy) NSArray<id<ClairTab>> *tabs;
// Whether the bound tab is at the pinned URL: its committed URL, or the URL
// first requested before redirects, is the pinned URL, ignoring the fragment.
// YES while unbound.
@property(nonatomic, readonly) BOOL isAtPinnedURL;
// Whether a closed folder around the pin lists it: its page is open, and a
// window shows it or has shown it since that folder closed, or it or its Peek
// plays sound, muted or not, or uses the camera or the microphone. Both pins of
// a split have it when either does. It means nothing while every folder around
// the pin is open.
@property(nonatomic, readonly) BOOL isListed;
// The pinned or favorited split holding the pin, or nil. Its folder and place
// are the split's.
@property(nonatomic, readonly, copy, nullable) ClairPinnedSplitID pinnedSplitID;
@end

// A pinned or favorited split, as a snapshot. Chromium implements it.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairPinnedSplit)
@protocol ClairPinnedSplit <NSObject>
@property(nonatomic, readonly, copy) ClairPinnedSplitID pinnedSplitID;
// Whether it is a favorited split rather than a pinned one.
@property(nonatomic, readonly) BOOL isFavorite;
// As a pin's: the Space, or nil for a favorited split; the folder holding it,
// or nil; and the profile.
@property(nonatomic, readonly, copy, nullable) ClairSpaceID spaceID;
@property(nonatomic, readonly, copy, nullable) ClairFolderID folderID;
@property(nonatomic, readonly, copy) ClairProfileID profileID;
// Its two pins, leading pane first.
@property(nonatomic, readonly, copy) NSArray<id<ClairPin>> *pins;
// The leading pane's share of the width, from 0 to 1, as -[ClairTab
// splitRatio].
@property(nonatomic, readonly) double ratio;
// Its name, or nil (split-view spec, "Naming a split").
@property(nonatomic, readonly, copy, nullable) NSString *name;
@end

// A folder in a Space's pinned section or in another folder, as a snapshot.
// Chromium implements it.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairFolder)
@protocol ClairFolder <NSObject>
@property(nonatomic, readonly, copy) ClairFolderID folderID;
@property(nonatomic, readonly, copy) ClairSpaceID spaceID;
// The folder holding it, or nil at the section's top level.
@property(nonatomic, readonly, copy, nullable) ClairFolderID parentFolderID;
// Never empty.
@property(nonatomic, readonly, copy) NSString *name;
// Whether it's open on this Mac. A new folder is.
@property(nonatomic, readonly) BOOL isOpen;
// Its pinned tabs, pinned splits and folders, in its order.
@property(nonatomic, readonly, copy) NSArray<id<ClairPinnedItem>> *items;
@end

// One item of a Space's pinned section, a folder or the favorites: a pinned
// tab or favorite, a pinned or favorited split, or, in a pinned section or a
// folder, a folder; exactly one of them is set. Chromium implements it.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairPinnedItem)
@protocol ClairPinnedItem <NSObject>
@property(nonatomic, readonly, nullable) id<ClairPin> pin;
@property(nonatomic, readonly, nullable) id<ClairPinnedSplit> split;
@property(nonatomic, readonly, nullable) id<ClairFolder> folder;
@end

// A Space, as a snapshot. Chromium implements it.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairSpace)
@protocol ClairSpace <NSObject>
@property(nonatomic, readonly, copy) ClairSpaceID spaceID;
// Never empty.
@property(nonatomic, readonly, copy) NSString *name;
// One emoji, or nil.
@property(nonatomic, readonly, copy, nullable) NSString *icon;
// The profile the Space's tabs use.
@property(nonatomic, readonly, copy) ClairProfileID profileID;
@end

// A profile, as a snapshot. Chromium implements it.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairProfile)
@protocol ClairProfile <NSObject>
@property(nonatomic, readonly, copy) ClairProfileID profileID;
// The name Chromium shows for it. Never empty.
@property(nonatomic, readonly, copy) NSString *name;
@end

// A link rule: links from other apps that match `text` as `match` says open in
// `spaceID`. Chromium implements it as a snapshot, and ClairUI as the rules it
// hands to -[ClairHost replaceLinkRules:].
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairLinkRule)
@protocol ClairLinkRule <NSObject>
@property(nonatomic, readonly) ClairLinkRuleMatch match;
// As -linkRuleText:forMatch: keeps it, trimmed: a domain or URL.
@property(nonatomic, readonly, copy) NSString *text;
@property(nonatomic, readonly, copy) ClairSpaceID spaceID;
@end

// A filter list Clair offers, as a snapshot. Chromium implements it.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairBlockList)
@protocol ClairBlockList <NSObject>
// What tells it from the others. It never changes.
@property(nonatomic, readonly, copy) NSString *listID;
// Its publisher's name for it, which isn't translated.
@property(nonatomic, readonly, copy) NSString *name;
@property(nonatomic, readonly) ClairBlockListSection section;
// Its publisher's page about it.
@property(nonatomic, readonly, copy) NSURL *homePage;
// Whether it's on until the user chooses.
@property(nonatomic, readonly) BOOL isDefault;
@end

// A bookmark, as a snapshot. Chromium implements it.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairBookmark)
@protocol ClairBookmark <NSObject>
@property(nonatomic, readonly) ClairBookmarkID bookmarkID;
// The bookmark's name, which the Bookmarks menu shows.
@property(nonatomic, readonly, copy) NSString *title;
// The bookmarked page, or nil when it isn't a valid NSURL.
@property(nonatomic, readonly, copy, nullable) NSURL *url;
// The folder that holds it: Other Bookmarks or one of its folders.
@property(nonatomic, readonly) ClairBookmarkFolderID folderID;
// Whether Bookmark This Page… has just added it, rather than found it already
// there. It picks the bookmark dialog's title.
@property(nonatomic, readonly) BOOL isNew;
@end

// A folder a bookmark can be saved in, as a snapshot. Chromium implements it.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairBookmarkFolder)
@protocol ClairBookmarkFolder <NSObject>
@property(nonatomic, readonly) ClairBookmarkFolderID folderID;
// Chromium's name for it. ClairUI calls the folder at depth 0 "Bookmarks".
@property(nonatomic, readonly, copy) NSString *title;
// 0 for Other Bookmarks itself, 1 for its folders, and so on.
@property(nonatomic, readonly) NSInteger depth;
@end

// What ClairUI implements to hear about Spaces and their tabs, app-wide.
// Chromium posts at most once per run-loop turn for each Space and each tab,
// and posts a Space's tab list before any window hears that one of its new tabs
// became active.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairSpacesObserver)
@protocol ClairSpacesObserver <NSObject>
// Spaces were added, removed, renamed, given an icon or reordered. `spaces`
// is the new list, in order.
- (void)spacesDidChange:(NSArray<id<ClairSpace>> *)spaces NS_SWIFT_NAME(spacesDidChange(_:));
// A Space's tabs were added, closed or moved, in any window. `tabs` is its
// new list, in order, as -[ClairHost tabsInSpace:] returns it.
- (void)tabsDidChange:(NSArray<id<ClairTab>> *)tabs inSpace:(ClairSpaceID)spaceID
    NS_SWIFT_NAME(tabsDidChange(_:inSpace:));
// One tab's state changed.
- (void)tabDidChange:(id<ClairTab>)tab NS_SWIFT_NAME(tabDidChange(_:));
// A frame of the tab's page asked for Widevine, which Clair doesn't have,
// within 5 seconds of the user clicking or pressing a key in the page. Sent for
// each request, as it's made, with the tab's state then: a page may ask several
// times for one video, and may play something else instead.
- (void)tabDidRequestProtectedMedia:(id<ClairTab>)tab NS_SWIFT_NAME(tabDidRequestProtectedMedia(_:));
// Profiles were created, renamed or deleted. `profiles` is the new list, as
// -[ClairHost profiles] returns it. A change of a Space's profile arrives
// through -spacesDidChange:.
- (void)profilesDidChange:(NSArray<id<ClairProfile>> *)profiles NS_SWIFT_NAME(profilesDidChange(_:));
// The filter lists that are on, or the sites excluded from blocking, changed.
- (void)contentBlockingDidChange;
// A Space's pinned tabs or folders were added, removed, moved, renamed,
// edited, bound or unbound, a folder was opened or closed, or a pin's title,
// icon, place against its pinned URL or -isListed changed. `items` is the new
// list, as -[ClairHost pinnedItemsInSpace:] returns it.
- (void)pinnedItemsDidChange:(NSArray<id<ClairPinnedItem>> *)items inSpace:(ClairSpaceID)spaceID
    NS_SWIFT_NAME(pinnedItemsDidChange(_:inSpace:));
// The same for a profile's favorites, as -[ClairHost favoritesOfProfile:]
// returns them.
- (void)favoritesDidChange:(NSArray<id<ClairPinnedItem>> *)favorites ofProfile:(ClairProfileID)profileID
    NS_SWIFT_NAME(favoritesDidChange(_:ofProfile:));
@optional
// A record of the sidebar may have changed (-[ClairHost sidebarRecords]), once
// for each run-loop turn. Many come while pages load, so read them after a pause.
- (void)sidebarRecordsDidChange;
@end

// A suggestion in the command bar. Chromium implements it as a snapshot of an
// AutocompleteMatch.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairSuggestion)
@protocol ClairSuggestion <NSObject>
// Unique within its autocomplete session.
@property(nonatomic, readonly) NSInteger suggestionID;
// What it is, which picks its icon when it has none of its own.
@property(nonatomic, readonly) ClairSuggestionKind kind;
// The row's title: the page's title, or the search terms.
@property(nonatomic, readonly, copy) NSString *contents;
// The row's second line, such as the URL, or empty.
@property(nonatomic, readonly, copy) NSString *descriptionText;
// Where choosing it goes, or nil if Chromium can't express it as an NSURL.
@property(nonatomic, readonly, copy, nullable) NSURL *destination;
// What the field shows while the arrow keys are on the row: a search's terms,
// or a page's address as the omnibox writes it, readable, safe to show and
// still meaning the same page typed back: "https://example.com/a", or
// "example.com/a" for an http: page.
@property(nonatomic, readonly, copy) NSString *fieldText;
// The page's favicon or the engine's icon, or nil to use the kind's icon.
@property(nonatomic, readonly, nullable) NSImage *icon;
// Whether a tab of this profile already shows the destination; choosing the
// suggestion then switches to that tab.
@property(nonatomic, readonly) BOOL hasTabMatch;
// The keyword of the search engine the suggestion offers to search with Tab,
// such as "wiki", or nil.
@property(nonatomic, readonly, copy, nullable) NSString *keyword;
// That engine's name, such as "Wikipedia", or nil.
@property(nonatomic, readonly, copy, nullable) NSString *keywordName;
// That engine's icon, which the field shows while its search is offered, or
// nil when the profile has none for it (yet: one that loads later comes in a
// new update of the same suggestions).
@property(nonatomic, readonly, nullable) NSImage *keywordIcon;
// The address of a search with that engine, for made-up terms, which says what
// site it searches; or nil.
@property(nonatomic, readonly, copy, nullable) NSURL *keywordSearchURL;
// Whether -deleteSuggestion: can delete it, such as a page from history or
// an earlier search. Always NO in the empty-query list.
@property(nonatomic, readonly) BOOL canDelete;
@end

// What a ClairExtensionPrompt asks.
typedef NS_ENUM(NSInteger, ClairExtensionPromptKind) {
  // Installing an extension. ClairUI words the sheet.
  ClairExtensionPromptKindInstall = 0,
  // Removing an extension. ClairUI words the sheet.
  ClairExtensionPromptKindRemove = 1,
  // Any other prompt, such as re-enabling an extension or an optional
  // permission request. The sheet uses Chromium's text.
  ClairExtensionPromptKindOther = 2,
} NS_SWIFT_NAME(ExtensionPromptKind);

// A confirmation for an extension. Chromium implements it as a snapshot.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairExtensionPrompt)
@protocol ClairExtensionPrompt <NSObject>
// Names the prompt in answers and dismissals.
@property(nonatomic, readonly) NSInteger promptID;
@property(nonatomic, readonly) ClairExtensionPromptKind kind;
@property(nonatomic, readonly, copy) NSString *extensionName;
@property(nonatomic, readonly, nullable) NSImage *icon;
// For ClairExtensionPromptKindRemove, the display name of the other extension
// that asked for the removal (chrome.management.uninstall); nil when the user
// started it or the extension is removing itself.
@property(nonatomic, readonly, copy, nullable) NSString *requestedByName;
// What the extension can do, one entry per permission. An entry's details
// follow it on their own lines, indented. Empty when there's nothing to list.
@property(nonatomic, readonly, copy) NSArray<NSString *> *permissions;
// Chromium's text, for ClairExtensionPromptKindOther; empty otherwise.
@property(nonatomic, readonly, copy) NSString *title;
@property(nonatomic, readonly, copy) NSString *permissionsHeading;
@property(nonatomic, readonly, copy) NSString *acceptLabel;
@property(nonatomic, readonly, copy) NSString *cancelLabel;
@end

// An extension's toolbar action. Chromium implements it as a snapshot.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairExtensionAction)
@protocol ClairExtensionAction <NSObject>
// The extension's ID, which names the action in commands.
@property(nonatomic, readonly, copy) NSString *extensionID;
// The extension's name, as chrome://extensions shows it.
@property(nonatomic, readonly, copy) NSString *name;
// The action's title for the active tab, or the name when that's empty: the
// button's tooltip and VoiceOver label.
@property(nonatomic, readonly, copy) NSString *title;
// The action's icon for the active tab.
@property(nonatomic, readonly, nullable) NSImage *icon;
// The badge text for the active tab, or empty.
@property(nonatomic, readonly, copy) NSString *badgeText;
// The badge's colour, opaque, or nil for the default.
@property(nonatomic, readonly, nullable) NSColor *badgeBackgroundColor;
// The badge text's colour (chrome.action.setBadgeTextColor), or nil for one
// that contrasts with the background.
@property(nonatomic, readonly, nullable) NSColor *badgeTextColor;
// Whether the user pinned it to the sidebar.
@property(nonatomic, readonly) BOOL isPinned;
// Whether it can run on the active tab.
@property(nonatomic, readonly) BOOL isEnabled;
// Whether running it opens a popup.
@property(nonatomic, readonly) BOOL hasPopup;
@end

// A download from this session, of any profile, incognito and guest ones
// included. Chromium implements it as a snapshot.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairDownload)
@protocol ClairDownload <NSObject>
// Chromium's download GUID.
@property(nonatomic, readonly, copy) NSString *downloadID;
// The name of the file it saves to, or, while it has none, as one that ended
// before it had a place to save to, the name its address gives. Never empty.
// -[ClairBrowser fileOfDownload:] says what a finished one's is called now.
@property(nonatomic, readonly, copy) NSString *fileName;
@property(nonatomic, readonly) ClairDownloadState state;
// How much has arrived, in bytes.
@property(nonatomic, readonly) int64_t receivedBytes;
// The total size, or 0 when it isn't known.
@property(nonatomic, readonly) int64_t totalBytes;
// How many seconds it has left, as Chromium works it out from its speed over
// the last ones; negative while it can't tell, as when it's paused or its size
// isn't known.
@property(nonatomic, readonly) NSTimeInterval timeLeft;
// When it finished, or nil until it has.
@property(nonatomic, readonly, copy, nullable) NSDate *finishedAt;
// Why an interrupted download was, and Chromium's own few words for it, in its
// language, such as "Disk full"; nil for a reason ClairUI words itself. Other and
// nil in any other state.
@property(nonatomic, readonly) ClairDownloadFailure failure;
@property(nonatomic, readonly, copy, nullable) NSString *failureText;
// Whether an interrupted download can be resumed.
@property(nonatomic, readonly) BOOL canResume;
// Whether the user has opened it or seen it in the downloads list, in any
// window, since it ended.
@property(nonatomic, readonly) BOOL isSeen;
@end

@protocol ClairAutocomplete;

// What the command bar implements to hear from its autocomplete session.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairAutocompleteDelegate)
@protocol ClairAutocompleteDelegate <NSObject>
// The suggestions changed, best first. Results arrive over time; `finished`
// says that no more will come for the current query. A list with the same
// suggestion IDs in the same order as the last one only adds icons, such as
// favicons fetched after the rows were first sent.
- (void)autocomplete:(id<ClairAutocomplete>)session
    didUpdateSuggestions:(NSArray<id<ClairSuggestion>> *)suggestions
                finished:(BOOL)finished
    NS_SWIFT_NAME(autocomplete(_:didUpdate:finished:));
@end

// One command bar session on Chromium's AutocompleteController for the
// window's profile. Chromium implements it.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairAutocomplete)
@protocol ClairAutocomplete <NSObject>
// The search engine in keyword mode, after -acceptKeywordOfSuggestion:, or
// nil. Its name and icon show in the field. An icon that loads later comes
// with a new update of the suggestions.
@property(nonatomic, readonly, copy, nullable) NSString *keyword;
@property(nonatomic, readonly, copy, nullable) NSString *keywordName;
@property(nonatomic, readonly, nullable) NSImage *keywordIcon;

// Starts a query for `text`, replacing the one running. An empty `text` lists
// the window's tabs, most recently used first, then the most visited sites; in
// ClairCommandBarModeAddressBar, the sites alone.
- (void)queryText:(NSString *)text NS_SWIFT_NAME(query(_:));

// Ends the running query and holds the list still, once the arrow keys move
// through it, until the next query of any kind. Meanwhile only icons that
// arrive are sent, and the list without a row that's gone: one deleted, or an
// empty query's tab that closed. The rows left keep their IDs.
- (void)holdSuggestions;

// Enters keyword mode for the suggestion's engine, as Tab does in the omnibox,
// and runs `text` against it.
- (void)acceptKeywordOfSuggestion:(NSInteger)suggestionID text:(NSString *)text
    NS_SWIFT_NAME(acceptKeyword(ofSuggestion:text:));

// Leaves keyword mode and runs `text` as a plain query.
- (void)clearKeywordWithText:(NSString *)text NS_SWIFT_NAME(clearKeyword(text:));

// Opens a suggestion from the latest results. A suggestion with a tab match
// switches to that tab instead, in its window. Ends the session, but for
// ClairOpenDispositionNewBackgroundTab.
- (void)openSuggestion:(NSInteger)suggestionID disposition:(ClairOpenDisposition)disposition
    NS_SWIFT_NAME(open(suggestion:disposition:));

// Deletes a suggestion from the latest results wherever Chromium keeps it,
// as the omnibox does, then sends the updated list. In an incognito window
// that is the regular profile's history, where the suggestions come from.
// Ignored for a suggestion that can't be deleted.
- (void)deleteSuggestion:(NSInteger)suggestionID NS_SWIFT_NAME(delete(suggestion:));

// Ends the session. It sends nothing more, and ignores every later call.
- (void)stop;
@end

// Which way a history menu goes from the active tab's current page.
typedef NS_ENUM(NSInteger, ClairHistoryDirection) {
  ClairHistoryDirectionBack = 0,
  ClairHistoryDirectionForward = 1,
} NS_SWIFT_NAME(HistoryDirection);

// What an item in a history menu is.
typedef NS_ENUM(NSInteger, ClairHistoryItemKind) {
  // A page in the tab's history.
  ClairHistoryItemKindPage = 0,
  // "Show Full History", which opens Chromium's history page. It comes last,
  // after a separator, and only outside incognito. Unused by ClairUI: kept so
  // its removal doesn't cost an engine build.
  ClairHistoryItemKindShowFullHistory = 1,
} NS_SWIFT_NAME(HistoryItemKind);

// An item in a history menu. Chromium implements it as a snapshot.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairHistoryItem)
@protocol ClairHistoryItem <NSObject>
// Unique within its menu session; names the item in -openItem:disposition:.
@property(nonatomic, readonly) NSInteger itemID;
@property(nonatomic, readonly) ClairHistoryItemKind kind;
// The page's title, or its URL when it has none; the item's label.
@property(nonatomic, readonly, copy) NSString *title;
// The page's URL, or nil for "Show Full History".
@property(nonatomic, readonly, copy, nullable) NSURL *url;
// The page's favicon, or nil while it has none yet; it may arrive later
// through -historyMenu:itemsDidChange:. Always nil for "Show Full History".
@property(nonatomic, readonly, nullable) NSImage *icon;
@end

@protocol ClairHistoryMenu;

// What ClairUI implements to hear from a history menu session.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairHistoryMenuDelegate)
@protocol ClairHistoryMenuDelegate <NSObject>
// The items changed: a favicon arrived, or the tab navigated. `items` is the
// whole list, which is empty when the tab can no longer go that way.
- (void)historyMenu:(id<ClairHistoryMenu>)menu itemsDidChange:(NSArray<id<ClairHistoryItem>> *)items
    NS_SWIFT_NAME(historyMenu(_:itemsDidChange:));
@end

// One back or forward history menu on Chromium's BackForwardMenuModel for the
// active tab. Chromium implements it.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairHistoryMenu)
@protocol ClairHistoryMenu <NSObject>
// The pages in the session's direction, nearest first, up to Chromium's own
// menu's limit, then "Show Full History".
@property(nonatomic, readonly, copy) NSArray<id<ClairHistoryItem>> *items;
// Goes to an item's page in the active tab, or opens it as `disposition`
// says, as choosing it in Chromium's menu would. "Show Full History" ignores
// `disposition`. It ends the session.
- (void)openItem:(NSInteger)itemID disposition:(ClairOpenDisposition)disposition
    NS_SWIFT_NAME(open(item:disposition:));
// Ends the session without choosing. It sends nothing more, and ignores every
// later call.
- (void)close;
@end

// Where the window's close, minimize and zoom buttons go. The window ClairBrowser
// hands over adopts it, and AppKit's own title bar layout puts the buttons
// there, so no later title bar layout moves them. ClairUI sets it as the
// sidebar moves.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairWindowControls)
@protocol ClairWindowControls <NSObject>

// The close button's top-leading corner, from the window's top-leading corner,
// in points. The other buttons follow at AppKit's spacing.
@property(nonatomic) CGPoint windowControlsOrigin;

// Whether the buttons are hidden, as while the sidebar is hidden. In full
// screen they're in the title bar macOS reveals at the top of the screen.
@property(nonatomic) BOOL windowControlsHidden;

@end

// One native browser window's browser: its tabs, pages and commands. Chromium
// implements it, one per native window, and keeps owning the browser.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairBrowser)
@protocol ClairBrowser <NSObject>

// The window Chromium created for this browser, which ClairUI styles and fills.
// It dispatches Chromium's commands and key equivalents, and adopts
// ClairWindowControls.
@property(nonatomic, readonly) NSWindow<ClairWindowControls> *window;

// The kind of profile the window's tabs use.
@property(nonatomic, readonly) ClairProfileKind profileKind;

// The profile the window's tabs use, or nil for an incognito or guest window. It
// never changes.
@property(nonatomic, readonly, copy, nullable) ClairProfileID profileID;

// Whether it's a blank window: a regular profile's, with tabs of its own that
// are in none of the user's Spaces. It never changes.
@property(nonatomic, readonly) BOOL isBlank;

// The window's ID, which its tabs carry as their `browserID`.
@property(nonatomic, readonly) ClairBrowserID browserID;

// The Space the window shows. Its active tab always belongs to it: when another
// tab becomes active for any reason, the window shows that tab's Space, except
// while it shows a still (-stillTabID) or no tab, over a hidden placeholder tab
// in no Space. Its rows are all of -[ClairHost tabsInSpace:], whichever window holds
// each. An incognito, guest or blank window shows a Space of its own, which isn't
// in -[ClairHost spaces] and can't be switched, and lists only the tabs with its
// own `browserID`.
@property(nonatomic, readonly, copy) ClairSpaceID shownSpaceID;

// The active tab, or ClairTabIDNone while the window shows a still or no tab.
// Chromium then has a hidden placeholder tab active, which has no row, and which
// ClairUI never hears of.
@property(nonatomic, readonly) ClairTabID activeTabID;

// --- The still ---
// When another window takes the tab this window shows, this window keeps a
// still of its page over a hidden placeholder tab, until it becomes key again
// (and takes the tab back), the user selects another row or Space, or the tab
// closes. -[ClairWindow stillDidChange] tells ClairUI when either changes. The
// tab the still shows, whose row stays highlighted, or ClairTabIDNone when the
// window shows no still.
@property(nonatomic, readonly) ClairTabID stillTabID;
// The page as it was when the tab left, without its Peek, or nil when the copy
// failed or there's no still. ClairUI draws it dimmed over the card, or dims
// the card alone when it is nil.
@property(nonatomic, readonly, nullable) NSImage *stillImage;

// The view holding a tab's page, or nil for an unknown tab. The card shows the
// active tab's view.
- (nullable NSView *)pageViewForTab:(ClairTabID)tabID NS_SWIFT_NAME(pageView(for:));
// Whether the pointer is over a scrollbar of a tab's page that can scroll: the
// page's own, or that of a frame or an element that scrolls inside it. As the
// page's renderer last reported it, like the cursor; NO for an unknown tab.
// ClairUI asks at a press at the top of the page, to leave it to the page.
- (BOOL)isPointerOverScrollbarOfTab:(ClairTabID)tabID NS_SWIFT_NAME(isPointerOverScrollbar(of:));

// The active tab's docked DevTools view, or nil when DevTools isn't docked,
// and how it shares the card with the page.
@property(nonatomic, readonly, nullable) NSView *devToolsView;
@property(nonatomic, readonly) ClairDevToolsLayout devToolsLayout;

// The extensions with an action, pinned ones first in the user's order.
@property(nonatomic, readonly, copy) NSArray<id<ClairExtensionAction>> *extensionActions;

// The app's downloads from this session, the same in every window, newest
// first.
@property(nonatomic, readonly, copy) NSArray<id<ClairDownload>> *downloads;
// The whole app's download progress, as the Dock shows it.
@property(nonatomic, readonly) ClairDownloadProgress downloadProgress;

// --- Spaces ---
// Shows a Space: activates the tab last active in it in this window unless
// another window shows it, or else the Space's most recently active tab that no
// window shows, taking it from the window that holds it, or else opens a new
// tab page in it with the command bar. Ignored for an unknown Space and in
// incognito, guest and blank windows.
- (void)showSpace:(ClairSpaceID)spaceID NS_SWIFT_NAME(showSpace(_:));
// Moves every tab of a blank window to the top of a Space's Today tabs, in their
// order, with their names, splits and Peeks, and closes the window. The most
// recently active window that shows Spaces, or a new one with none open, comes
// forward showing the Space on the tab this window showed. Within the profile
// no page reloads; to a Space of another profile each tab reopens there, as
// -[ClairHost moveTab:toSpace:] says. Ignored in a window that isn't blank, for
// an unknown Space and with no tab.
- (void)moveAllTabsToSpace:(ClairSpaceID)spaceID NS_SWIFT_NAME(moveAllTabs(toSpace:));

// --- Tabs ---
// Every command naming a tab works on any tab of the window's rows, whichever
// window holds it. Makes the tab active. A tab another window holds moves here
// with its Peek, without reloading; if that window was showing it, it keeps a
// still.
- (void)activateTab:(ClairTabID)tabID NS_SWIFT_NAME(activate(tab:));
// Closes the tab, in whichever window holds it, with its leave-page
// confirmation. Closing the active tab first shows, in order, the tab the user
// selected it from, the row above or the row below in the window's Space,
// taking it from another window if need be. A bound tab's pin stays, unbound.
// Closing a pane of a split shows the other pane alone, in the split's place; a
// pane of a pinned or favorited split takes its pin out of the split, which
// Restore Last Closed Tab brings back.
- (void)closeTab:(ClairTabID)tabID NS_SWIFT_NAME(close(tab:));
// Closes every row below it in its Space, in whichever window holds each, each
// with its leave-page confirmation.
- (void)closeTabsBelowTab:(ClairTabID)tabID NS_SWIFT_NAME(closeTabs(below:));
// Clear: closes the Today tabs of the Space the window shows, in whichever
// window holds each, each with its leave-page confirmation, but the row this
// window shows or highlights, a split's two panes as one. That row closes too,
// as -closeTab: closes it, when it is the only one to clear. Pinned tabs and
// favorites stay as they are. An incognito, guest or blank window clears its
// own tabs.
- (void)clearToday;
// Moves the tab, with its Peek, to `index` in its Space's list, as
// -[ClairHost tabsInSpace:] counts it, Peeks included. The tab ends at
// `index` and its Peek right after it.
- (void)moveTab:(ClairTabID)tabID toIndex:(NSInteger)index NS_SWIFT_NAME(move(tab:to:));
// Opens a copy of the tab, with its history, as Chromium's Duplicate does, and
// with its custom name and icon.
- (void)duplicateTab:(ClairTabID)tabID NS_SWIFT_NAME(duplicate(tab:));
// Mutes or unmutes the tab.
- (void)setMuted:(BOOL)muted forTab:(ClairTabID)tabID NS_SWIFT_NAME(setMuted(_:tab:));

// --- The tab switcher ---
// Shows a tab of any of the window's Spaces, or a favorite's, as selecting its
// row or tile does: a split shows as -showSplitOfTab: does, and a tab with a
// Peek shows its Peek. A tab of the shown Space is activated as -activateTab:
// does, taking it from another window. A tab of another Space of the window's
// profile shows that Space with the tab active, -[ClairWindow
// shownSpaceDidChange:…] coming before -activeTabDidChange:. A tab of another
// profile's Space goes through the window group's swap, as -showSpace: does for
// that Space, and the window swapped in activates the tab. Ignored for an
// unknown tab and the still's placeholder.
- (void)showTab:(ClairTabID)tabID NS_SWIFT_NAME(show(tab:));
// A preview of the tab's page, for the tab switcher and for the colour its
// toolbar takes from the page's top, `size` in points: the
// shown tab's page as it is now; any other tab's as it was when this or
// another window last hid it, cut from its top to `size`'s shape; nil when
// there is none (never shown, crashed, or a copy that failed). A Peek's parent
// gets its own page, without the Peek. `completion` runs once, on the main
// thread, maybe before this returns.
- (void)requestPreviewOfTab:(ClairTabID)tabID
                       size:(NSSize)size
                 completion:(void (^)(NSImage *_Nullable preview))completion
    NS_SWIFT_NAME(requestPreview(of:size:completion:));

// --- Capture Full Page ---
// Writes a PNG of the tab's whole page to `file`, whose folder exists and which
// only the user can read, at the resolution it has on the screen or, for a very
// tall page, a lower one. The page takes no input from now until the end, and
// is scrolled through to load what loads on scroll. `cover` runs first, with a
// picture of the page as it shows, or nil when that copy failed, for ClairUI to
// put over the page before it moves. `completion` runs once, at the end, with
// the page back where it was scrolled. Both run on the main thread, maybe
// before this returns. It fails for an unknown tab, one that can't be captured
// and one being captured already.
- (void)captureFullPageOfTab:(ClairTabID)tabID
                      toFile:(NSURL *)file
                       cover:(void (^)(NSImage *_Nullable picture))cover
                  completion:(void (^)(ClairPageCaptureResult result))completion
    NS_SWIFT_NAME(captureFullPage(of:to:cover:completion:));

// --- Pins ---
// Selects a pinned tab or favorite of the window's profile: activates its bound
// tab as -activateTab: does, or opens its pinned URL in a new tab bound to it.
// A pin of a pinned or favorited split opens both its pages as the split, with
// the pane focused last focused, though its pages have closed since, or the
// leading one of a split never focused. A pinned tab of another Space shows that
// Space. Ignored in incognito, guest and blank windows.
- (void)openPin:(ClairPinID)pinID NS_SWIFT_NAME(openPin(_:));
// Unpins a pinned tab or favorite: the pin goes, and its bound tab, or a new
// one opened at its pinned URL in this window, joins the Today tabs of its
// Space (the shown Space for a favorite) at `index`, keeping the custom name.
// A pin of a pinned or favorited split unpins the split: both pages join the
// Today tabs at `index`, as a split with its ratio.
- (void)unpin:(ClairPinID)pinID toIndex:(NSInteger)index NS_SWIFT_NAME(unpin(_:to:));

// --- Peek; `tabID` names the parent or its Peek ---
// Closes the tab's Peek, with its leave-page confirmation, and makes the parent
// active.
- (void)closePeekOfTab:(ClairTabID)tabID NS_SWIFT_NAME(closePeek(of:));
// Turns the tab's Peek into a normal, active tab directly below its parent.
- (void)expandPeekOfTab:(ClairTabID)tabID NS_SWIFT_NAME(expandPeek(of:));
// Turns the tab's Peek into a normal tab, as -expandPeekOfTab: does, as the
// trailing, focused pane of a split with its parent. A pinned tab's or
// favorite's copy leads in its place, and the parent stays with its pin,
// without the Peek. Ignored while the parent is in a split.
- (void)openPeekInSplitOfTab:(ClairTabID)tabID NS_SWIFT_NAME(openPeekInSplit(of:));

// --- Split view ---
// Every call naming a tab works on any tab of the window's rows, whichever
// window holds it, and the split it makes or changes is shown here. Focusing a
// pane is -activateTab:. A pinned tab's or favorite's page is never a pane of a
// Today split: each call below that would put one in a split puts a copy of it
// there instead, made as -duplicateTab: makes a pinned tab's copy, in the
// background, and leaves the pinned tab or favorite as it was. Makes a split of
// `tabID` and `otherID`, `otherID` on `side`, focused, with equal panes. Either
// may be a Today tab, a pinned tab's or a favorite's, which a copy stands for.
// The split's row takes the place of `tabID`'s, or of the Today tab's when
// `tabID` is a pin's tab; when both are pins' tabs, it's the first of Today.
// Ignored when they're the same tab, either is a Peek, or either is in a split.
- (void)splitTab:(ClairTabID)tabID
         withTab:(ClairTabID)otherID
            side:(ClairSplitSide)side NS_SWIFT_NAME(split(tab:with:side:));
// Makes a pinned split of the pinned tab and the Today tab `tabID`, on `side`,
// focused, with equal panes, in the pinned tab's place, and shows it. The
// pinned tab keeps its ID, pinned URL, title, icon, name and page, which opens
// if it isn't; the tab is pinned at its own URL. Returns NO, with nothing
// changed, for a page that can't be pinned, a favorite, a pin or a tab already
// in a split, a tab that has a pin or is a Peek, and in an incognito, guest or
// blank window.
- (BOOL)splitPin:(ClairPinID)pinID
         withTab:(ClairTabID)tabID
            side:(ClairSplitSide)side NS_SWIFT_NAME(split(pin:with:side:));
// Makes a split of the tab and a new tab page, the new tab trailing and
// focused, for Add Split View and the menus' New Tab. The command bar doesn't
// open: ClairUI opens it. Ignored for a tab in a split or a Peek.
- (void)splitTabWithNewTab:(ClairTabID)tabID NS_SWIFT_NAME(splitWithNewTab(_:));
// Shows the tab's split, focusing the pane focused last (split-view spec,
// "Selecting the split row"). A tab outside a split is activated as
// -activateTab: does.
- (void)showSplitOfTab:(ClairTabID)tabID NS_SWIFT_NAME(showSplit(of:));
// Puts `newTabID` in the pane of `tabID`, focused. The tab it replaces leaves
// the split with its page, as a row directly below the split's. Ignored when
// `tabID` isn't in a split, or `newTabID` is in one or is a Peek.
- (void)replacePaneOfTab:(ClairTabID)tabID
                 withTab:(ClairTabID)newTabID NS_SWIFT_NAME(replacePane(of:with:));
// Swaps the panes of the tab's split, keeping the focused pane focused (Move
// Left and Move Right).
- (void)swapSplitOfTab:(ClairTabID)tabID NS_SWIFT_NAME(swapSplit(of:));
// Separate Tabs: ends the tab's split, both tabs keeping their pages, as two
// rows in its place, in pane order, and shows the focused pane's tab alone. A
// pinned or favorited split's pins take its place, as
// -[ClairHost separatePinnedSplit:] does.
- (void)separateSplitOfTab:(ClairTabID)tabID NS_SWIFT_NAME(separateSplit(of:));
// Closes both tabs of the split, each with its leave-page confirmation, as the
// split row's × and a pinned split's − (Close and Keep Pinned) do: a pinned or
// favorited split keeps both pins. Closing one pane is -closeTab:.
- (void)closeSplitOfTab:(ClairTabID)tabID NS_SWIFT_NAME(closeSplit(of:));
// Sets the leading pane's share of the width, clamped to 0.05 to 0.95.
- (void)setSplitRatio:(double)ratio ofTab:(ClairTabID)tabID NS_SWIFT_NAME(setSplitRatio(_:of:));
// Opens a copy of the pin's page as a background Today tab, with the pin's
// custom name and icon, first in the shown Space: a duplicate of its page while
// it's open, in whichever window holds it, or a new tab at its pinned URL while
// it isn't, which stays not open. Returns the copy's tab, which ClairUI passes
// to the calls above, or ClairTabIDNone for an unknown pin, and in an
// incognito, guest or blank window.
- (ClairTabID)openCopyOfPin:(ClairPinID)pinID NS_SWIFT_NAME(openCopy(ofPin:));
// Duplicate in a Today split's menu: opens a copy of each of its pages, as
// -duplicateTab: does, as a new Today split with the same name, pane order and
// ratio, the pane matching the focused one focused, as the row directly below
// the split's, and shows it. Ignored for a tab outside a split.
- (void)duplicateSplitOfTab:(ClairTabID)tabID NS_SWIFT_NAME(duplicateSplit(of:));
// Duplicate in a pinned or favorited split's menu: the same, with a page that
// isn't open opened at its pinned URL, as the first row of Today in the shown
// Space. The pinned or favorited split stays as it was, its pages open or
// not. Ignored for an unknown split, and in an incognito, guest or blank
// window.
- (void)duplicatePinnedSplit:(ClairPinnedSplitID)splitID NS_SWIFT_NAME(duplicatePinnedSplit(_:));

// --- Navigation of the active tab: back, forward, reload (which also
// reloads a crashed page) and stop ---
- (void)goBack;
- (void)goForward;
- (void)reload;
- (void)stop;

// Opens `url`, chrome:// URLs included.
- (void)openURL:(NSURL *)url disposition:(ClairOpenDisposition)disposition
    NS_SWIFT_NAME(open(_:disposition:));

// Starts a command bar session. Chromium keeps `delegate` weakly.
- (id<ClairAutocomplete>)startAutocompleteWithMode:(ClairCommandBarMode)mode
                                          delegate:(id<ClairAutocompleteDelegate>)delegate
    NS_SWIFT_NAME(startAutocomplete(mode:delegate:));

// Starts a history menu session for the active tab, or returns nil when the
// tab can't go that way. Chromium keeps `delegate` weakly. ClairUI starts one
// when the user opens the back or forward button's menu and closes it when
// the menu closes.
- (nullable id<ClairHistoryMenu>)startHistoryMenuWithDirection:(ClairHistoryDirection)direction
                                                      delegate:(id<ClairHistoryMenuDelegate>)delegate
    NS_SWIFT_NAME(startHistoryMenu(direction:delegate:));

// Gives the active tab's page keyboard focus, as when the command bar or find
// closes.
- (void)focusPage;

// --- Find in page, in the active tab ---
// Finds `text`, or the next match in `forward` direction when it's the same
// text as before. Results arrive through -[ClairWindow findResultDidChange:].
- (void)findText:(NSString *)text forward:(BOOL)forward NS_SWIFT_NAME(find(_:forward:));
// Ends find: clears the highlights and keeps the selected match selected.
- (void)stopFinding;

// --- Site controls ---
// Opens Chromium's page info for the active tab, attached to the site controls,
// to the site info button or to one indicator (`indicator` is ignored for other
// kinds). ClairUI passes only the screen capture indicator: the camera,
// microphone and location ones are kept so their removal doesn't cost an engine
// build.
- (void)showPageInfoAtAnchor:(ClairAnchorKind)kind indicator:(ClairTabIndicators)indicator
    NS_SWIFT_NAME(showPageInfo(at:indicator:));

// --- DevTools ---
// Opens the active tab's DevTools on `panel`. While it's open and docked,
// Console and Network close it, and Inspect starts picking an element in it. In
// its own window, each brings it forward, on the panel it shows.
- (void)toggleDevToolsPanel:(ClairDevToolsPanel)panel NS_SWIFT_NAME(toggleDevTools(_:));

// --- Extensions ---
// Runs the action as Chromium's toolbar would. Its popup, if any, comes back
// through -[ClairWindow showExtensionPopup:...], attached to `anchor`, which is
// ClairAnchorKindExtensionAction for a pinned action's tile, or
// ClairAnchorKindSiteControls.
- (void)runExtensionAction:(NSString *)extensionID anchor:(ClairAnchorKind)anchor
    NS_SWIFT_NAME(runExtensionAction(_:anchor:));
// Pins the action to the sidebar, or unpins it.
- (void)setExtensionAction:(NSString *)extensionID pinned:(BOOL)pinned
    NS_SWIFT_NAME(setExtensionAction(_:pinned:));
// The popup's popover closed, for example because the user clicked outside it.
- (void)extensionPopupDidClose;
// The extension's right-click menu, or nil if the extension is gone.
- (nullable NSMenu *)contextMenuForExtension:(NSString *)extensionID
    NS_SWIFT_NAME(contextMenu(forExtension:));
// The user answered a confirmation from -[ClairWindow showExtensionPrompt:],
// or its window closed, which counts as a cancel. Called once per prompt.
- (void)answerExtensionPrompt:(NSInteger)promptID accepted:(BOOL)accepted
    NS_SWIFT_NAME(answerExtensionPrompt(_:accepted:));

// --- Downloads ---
// Where a finished download's file is now: the engine keeps a bookmark of it,
// so one moved or renamed on its volume is found, after a relaunch too. Nil for
// a file that's gone (deleted, or in the Trash). A running or paused one's is
// the partial file it's being written to, or nil until that's there. It looks at
// the disk each time, so ask when the answer is needed, not for each change.
- (nullable NSURL *)fileOfDownload:(NSString *)downloadID NS_SWIFT_NAME(file(ofDownload:));
// Where the file of the download that finished last is now, of those whose file
// is still there: the newest of every loaded profile's, earlier sessions' too,
// and of the open incognito and guest windows'. Nil when there is none. It
// looks at the disk from the newest download back until it finds one.
- (nullable NSURL *)latestDownloadedFile;
// Open a finished one's file, wherever it is now, in its default app or, for one
// Clair shows, in a tab (which counts as seen), reveal it, or a running one's
// partial file, in Finder, cancel it, or resume an interrupted one.
- (void)openDownload:(NSString *)downloadID NS_SWIFT_NAME(openDownload(_:));
- (void)showDownloadInFinder:(NSString *)downloadID NS_SWIFT_NAME(showDownloadInFinder(_:));
- (void)cancelDownload:(NSString *)downloadID NS_SWIFT_NAME(cancelDownload(_:));
- (void)resumeDownload:(NSString *)downloadID NS_SWIFT_NAME(resumeDownload(_:));
// Takes a download that has ended off the list and out of the history, and
// leaves a finished one's file where it is.
- (void)discardDownload:(NSString *)downloadID NS_SWIFT_NAME(discardDownload(_:));
// The user looked at the downloads list: downloads that have ended count as
// seen, in every window.
- (void)markDownloadsSeen;

// --- Infobars ---
// The user chose one of the infobar's buttons, its link or its close button.
- (void)infobar:(NSInteger)infobarID ofTab:(ClairTabID)tabID didChoose:(ClairInfobarAction)action
    NS_SWIFT_NAME(infobar(_:tab:didChoose:));

// --- Bookmarks ---
// The bookmarks of the window's profile, or of its original profile in an
// incognito or guest window. Clair uses one list, Chromium's Other Bookmarks,
// and keeps the Bookmarks Bar empty. Bookmarks are added by the
// IDC_BOOKMARK_THIS_TAB command, which then calls -[ClairWindow
// showBookmarkDialog:]. Every call naming a bookmark or folder that no longer
// exists, as when it was removed while the dialog was open, does nothing.

// The folders a bookmark can be saved in, in the bookmark dialog's order:
// Other Bookmarks, then its folders, depth-first in their order. The Bookmarks
// Bar, managed bookmarks and Mobile Bookmarks aren't among them. Empty until
// the bookmarks have loaded.
@property(nonatomic, readonly, copy) NSArray<id<ClairBookmarkFolder>> *bookmarkFolders;
// Renames a bookmark and moves it to the end of `folderID`, one of
// -bookmarkFolders; a bookmark already there stays in place. An empty `title`
// becomes the page's title: the window's active tab's when it shows the
// bookmark's URL, or else the URL formatted for people. An unknown folder
// leaves it where it is.
- (void)updateBookmark:(ClairBookmarkID)bookmarkID
                 title:(NSString *)title
                folder:(ClairBookmarkFolderID)folderID
    NS_SWIFT_NAME(updateBookmark(_:title:folder:));
// Deletes a bookmark.
- (void)removeBookmark:(ClairBookmarkID)bookmarkID NS_SWIFT_NAME(removeBookmark(_:));
// Adds a folder named `title` at the end of Other Bookmarks and returns its
// ID. An empty `title`, once trimmed, is ignored and returns
// ClairBookmarkFolderIDNone, as before the bookmarks have loaded.
- (ClairBookmarkFolderID)addBookmarkFolder:(NSString *)title NS_SWIFT_NAME(addBookmarkFolder(_:));

// --- The window ---
// The window's close button. While another window that shows Spaces is open, the
// tabs of one that does move to the most recently active and no tab closes;
// otherwise it runs Chromium's close flow, with its beforeunload prompts, which
// may keep the window open.
- (void)requestClose;

@end

// The tag of View > Hide Sidebar (Cmd+S), which ClairUI adds to the main menu
// and titles. Chromium finds the item by it to fire Cmd+S before the page can
// take it. Chromium's command IDs stay below 0xFFFF.
static const NSInteger kClairHideSidebarTag = 0x436C6169;  // 'Clai'

// The tag of each Space's item in the Spaces menu, which ClairUI builds. The
// first nine have a key equivalent, Ctrl or Cmd with the Space's number as
// Settings' "Shortcut for Spaces" says, and Chromium finds them by the tag to
// fire it before the page can take it.
static const NSInteger kClairSpaceItemTag = 0x436C7370;  // 'Clsp'

// The tag of Edit > Copy URL (Shift+Cmd+C), which ClairUI adds to the main
// menu. Chromium finds the item by it to fire Shift+Cmd+C before the page can
// take it.
static const NSInteger kClairCopyURLTag = 0x436C6375;  // 'Clcu'

// The tag of File > Blank Window (Ctrl+Cmd+N), which ClairUI adds to the main
// menu. Chromium finds the item by it to fire Ctrl+Cmd+N before the page can take
// it.
static const NSInteger kClairBlankWindowItemTag = 0x436C626C;  // 'Clbl'

// One native browser window, drawn by ClairUI. ClairUI implements it.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairWindow)
@protocol ClairWindow <NSObject>

// The view that holds the active page in the card. Tab-modal dialogs centre on
// it.
@property(nonatomic, readonly) NSView *pageContainerView;

// Whether Shift+clicking a link opens it in a Peek rather than a new window.
// Read each time a link opens.
@property(nonatomic, readonly) BOOL opensPeekOnShiftClick;

// Whether a link clicked in a pinned tab's or favorite's page opens in a Peek
// when it leads to another site, rather than navigating it, or asks for a new
// tab, as with target="_blank" or window.open(). Read each time such a link
// opens.
@property(nonatomic, readonly) BOOL opensPeekForOtherSites;

// --- Peek ---
// The active Peek's page hasn't handed an Esc back, half a second after it was
// pressed. For `duration` seconds, another Esc closes the Peek; ClairUI shows
// Confirm for as long.
- (void)peekDidKeepEscape:(NSTimeInterval)duration NS_SWIFT_NAME(peekDidKeepEscape(for:));
// The shown Peek is about to close, before the tab list says so and while its
// page still shows: `picture` is its page as it is now, in points, or nil when
// the copy failed. ClairUI shrinks it away with the Peek's card. A Peek whose
// page closes itself goes without this.
- (void)peekWillClose:(ClairTabID)peekID
              picture:(nullable NSImage *)picture NS_SWIFT_NAME(peekWillClose(_:picture:));

// --- Tabs and Spaces ---
// The tabs themselves reach ClairUI through the host's ClairSpacesObserver.
// The window shows another Space. `previousSpaceID` is the Space it showed
// before, or nil for none. It comes before the -activeTabDidChange: that shows
// the new Space's tab. `outgoingBrowserID` is the window this one's group swaps
// it in for, or ClairBrowserIDNone: the window then didn't show
// `previousSpaceID` itself, and takes the outgoing one's sidebar and open
// Manage Spaces. It comes before the window is ordered in.
- (void)shownSpaceDidChange:(ClairSpaceID)spaceID
                       from:(nullable ClairSpaceID)previousSpaceID
               swappedInFor:(ClairBrowserID)outgoingBrowserID
    NS_SWIFT_NAME(shownSpaceDidChange(_:from:swappedInFor:));
// A new tab opened in the window, in the background or about to become active:
// not one restored, imported or moved from another window. It comes after the
// list that adds the tab, and before the -activeTabDidChange: that shows it.
- (void)tabDidOpen:(ClairTabID)tabID NS_SWIFT_NAME(tabDidOpen(_:));
// Another tab became active; its page view is -[ClairBrowser pageViewForTab:].
- (void)activeTabDidChange:(ClairTabID)tabID NS_SWIFT_NAME(activeTabDidChange(_:));
// The active tab's docked DevTools view or layout changed.
- (void)devToolsDidChange;

// --- Quitting ---
// The user pressed Cmd+Q or chose Clair > Quit Clair while warnsBeforeQuitting
// is on, no download is in progress and this is the key browser window, or
// the most recently active one, which Chromium then activates. ClairUI asks in
// a dialog on the window and, if the user confirms, calls -[ClairHost
// quitWithoutWarning]. Another call while that dialog shows or waits does
// nothing.
- (void)showQuitConfirmation;

// --- Bookmarks ---
// Shows the bookmark dialog for `bookmark`, which Bookmarks > Bookmark This
// Page… or Edit Bookmark… (Shift+Cmd+B) has just added or found for the active
// tab's page. ClairUI saves and removes it through -[ClairBrowser
// updateBookmark:title:folder:] and -removeBookmark:.
- (void)showBookmarkDialog:(id<ClairBookmark>)bookmark NS_SWIFT_NAME(showBookmarkDialog(_:));
// Says, once for the whole app, that what was in a Bookmarks Bar has moved to
// the Bookmarks menu. ClairUI owns the text.
- (void)showBookmarksBarNotice;

// --- Commands ---
// Opens the command bar.
- (void)showCommandBarWithMode:(ClairCommandBarMode)mode NS_SWIFT_NAME(showCommandBar(mode:));
// Whether the command bar is open and the user has typed, moved its selection
// or deleted a suggestion in it. A tab restored after the launch shows in a
// window with no tab only while this is NO; showing it closes the command bar,
// as any change of the active tab does.
@property(nonatomic, readonly) BOOL commandBarIsTouched;
// Whether the command bar is open. Chromium asks before it opens it for a window
// with no tab: -showCommandBarWithMode: closes one that is open.
@property(nonatomic, readonly) BOOL commandBarIsOpen;

// --- Find ---
// Shows the find field holding `text`. With `focus`, the field takes the
// keyboard with all its text selected; without, the keyboard stays where it is.
// An open field takes `text` when it differs, all selected, but not over what
// an input method is composing, and doesn't search it: Chromium searches what
// it gives.
- (void)showFindWithText:(NSString *)text focus:(BOOL)focus NS_SWIFT_NAME(showFind(text:focus:));
// Whether the find field has the keyboard. Chromium asks as the active tab
// changes while find shows, and gives that tab's field the keyboard back when
// the tab is shown again.
@property(nonatomic, readonly) BOOL findHasKeyboard;
// Closes the find field.
- (void)hideFind;
// The match count or the selected match changed.
- (void)findResultDidChange:(ClairFindResult)result NS_SWIFT_NAME(findResultDidChange(_:));

// --- What the card shows ---
// The window started or stopped showing a still, or its image changed
// (-[ClairBrowser stillTabID] and -stillImage).
- (void)stillDidChange;
// The link status: the URL of the link under the pointer, or a status text the
// page set, or nil to hide the capsule. `isLink` says it is a link's URL, which
// ClairUI words with the modifier keys held. `tabID` is the page's tab, a pane
// of a split or the active tab.
- (void)statusTextDidChange:(nullable NSString *)text
                     isLink:(BOOL)isLink
                        tab:(ClairTabID)tabID NS_SWIFT_NAME(statusTextDidChange(_:isLink:tab:));
// Shows a short confirmation at the bottom of the card, such as "Copied Link".
- (void)showToast:(NSString *)message NS_SWIFT_NAME(showToast(_:));
// The page asked for full screen, or left it: the card shows the page alone,
// with no sidebar, insets or corners. Chromium puts the window into macOS full
// screen itself.
- (void)pageFullscreenDidChange:(BOOL)fullscreen NS_SWIFT_NAME(pageFullscreenDidChange(_:));
// The exclusive-access notice, such as "To exit full screen, press |esc|",
// with its key between bars, or nil to hide it if it still shows. ClairUI
// hides it by itself after the popup's time.
- (void)showExclusiveAccessNotice:(nullable NSString *)text NS_SWIFT_NAME(showExclusiveAccessNotice(_:));
// Whether the last exclusive-access notice still shows: its time may have
// passed, or another notice, such as Copy URL's, taken its place.
@property(nonatomic, readonly) BOOL showsExclusiveAccessNotice;
// The active page's zoom changed to `percent`, such as 110: the popup in the
// card's top-trailing corner shows the level.
- (void)showZoomLevel:(NSInteger)percent NS_SWIFT_NAME(showZoomLevel(_:));

// --- Chromium's bubbles ---
// Where a bubble for `kind` attaches now: the control in the sidebar, or the
// card's top-leading corner when the sidebar isn't shown in place.
// `indicator` names the indicator for ClairAnchorKindIndicator, and
// `extensionID` the action for ClairAnchorKindExtensionAction; other kinds
// ignore them. An indicator or action the sidebar doesn't show falls back to
// the site controls or the extensions button, and so does the site info button
// where no developer bar shows.
- (ClairAnchor)anchorForKind:(ClairAnchorKind)kind
                   indicator:(ClairTabIndicators)indicator
                 extensionID:(nullable NSString *)extensionID
    NS_SWIFT_NAME(anchor(for:indicator:extensionID:));

// --- Extensions ---
// The actions, pinned order, icons or badges changed.
- (void)extensionActionsDidChange:(NSArray<id<ClairExtensionAction>> *)actions
    NS_SWIFT_NAME(extensionActionsDidChange(_:));
// Shows an extension's popup page in a window beside `anchor`, at `size`.
- (void)showExtensionPopup:(NSView *)view
                      size:(NSSize)size
                 extension:(NSString *)extensionID
                    anchor:(ClairAnchorKind)anchor
    NS_SWIFT_NAME(showExtensionPopup(_:size:extension:anchor:));
// The popup page resized itself.
- (void)extensionPopupDidResize:(NSSize)size NS_SWIFT_NAME(extensionPopupDidResize(_:));
// Chromium closed the popup, for example because the extension called
// window.close().
- (void)closeExtensionPopup;
// Asks the user to confirm an install or removal, in a sheet on the window.
// ClairUI answers through -[ClairBrowser answerExtensionPrompt:accepted:].
- (void)showExtensionPrompt:(id<ClairExtensionPrompt>)prompt NS_SWIFT_NAME(showExtensionPrompt(_:));
// Chromium no longer needs the answer. ClairUI closes the sheet and doesn't
// answer. An ID that's already answered or dismissed does nothing.
- (void)dismissExtensionPrompt:(NSInteger)promptID NS_SWIFT_NAME(dismissExtensionPrompt(_:));

// --- Downloads ---
// One of the app's downloads, of any profile, started, progressed, paused,
// finished, or was opened, seen or removed, or the profile or incognito
// session it's from went. Every window gets the same list and progress.
- (void)downloadsDidChange:(NSArray<id<ClairDownload>> *)downloads
                  progress:(ClairDownloadProgress)progress NS_SWIFT_NAME(downloadsDidChange(_:progress:));
// A download started from one of this window's tabs, split panes or Peeks:
// where it's saved was just decided, after the save dialog when the profile
// asks. Sent once per download, only to this window, and before the
// snapshot that lists it. `fromPage` says whether something in the page started
// it, as a click on a link does, and not an address, typed in the command bar or
// opened from another app. ClairUI shows the download landing on its button.
- (void)downloadDidStart:(NSString *)downloadID
                fromPage:(BOOL)fromPage NS_SWIFT_NAME(downloadDidStart(_:fromPage:));

// --- Rows selected together ---
// Close Tab (Cmd+W) asks first, after a Peek's own: with more than one row of
// the sidebar selected, ClairUI closes each selected tab, as Close Tab in its
// own menu does, and returns YES; Chromium then closes nothing more. NO, with
// nothing selected but the active tab, and Chromium closes that tab as ever.
- (BOOL)closeSelection;

// --- The window ---
// Chromium is closing the window. ClairUI lets go of its views and the
// browser; Chromium closes the NSWindow itself.
- (void)browserDidClose;

@end

// Text Clair wrote that Chromium shows or stores. ClairUI's string catalog
// holds it, so it is in the language ClairUI shows. Chromium keeps the same
// English for a bare engine and for a ClairUI that doesn't know a value. Values
// are never renumbered.
typedef NS_ENUM(NSInteger, ClairEngineText) {
  // Bookmarks > Bookmark This Page…, while the active page isn't bookmarked.
  ClairEngineTextBookmarkThisPage = 0,
  // The same item while it is: Edit Bookmark….
  ClairEngineTextEditBookmark = 1,
  // The name of the first Space of a new installation: Home.
  ClairEngineTextFirstSpaceName = 2,
  // The notice while a page hides the pointer. Its |esc| marks the key, which
  // ClairUI draws as a key cap.
  ClairEngineTextPointerHidden = 3,
  // The alert for one extension turned off as malware. `name` is its name.
  ClairEngineTextExtensionIsMalware = 4,
  // The alert for several, which are listed under it.
  ClairEngineTextExtensionsAreMalware = 5,
} NS_SWIFT_NAME(EngineText);

// What ClairUI.framework's principal class (NSPrincipalClass) implements.
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(ClairUIEntryPoint)
@protocol ClairUIEntryPoint <NSObject>

// Called once, after Chromium has built the main menu. ClairUI keeps `host`
// for as long as the app runs.
+ (void)startWithHost:(id<ClairHost>)host NS_SWIFT_NAME(start(host:));

// Called for every normal browser window Chromium creates, incognito, guest and
// blank windows included, after +startWithHost:. ClairUI styles `browser.window`,
// fills it and returns the window, which Chromium keeps until it closes. It
// never returns nil: Chromium stops on a nil window rather than showing its
// own.
+ (id<ClairWindow>)windowForBrowser:(id<ClairBrowser>)browser NS_SWIFT_NAME(window(for:));

// `text` in the language ClairUI shows, from its string catalog, or an empty
// string for a value this ClairUI doesn't know, for which Chromium uses its
// own English. `name` is the name the text holds, for the values that take
// one. Chromium may call it before +startWithHost:.
+ (NSString *)textFor:(ClairEngineText)text name:(nullable NSString *)name NS_SWIFT_NAME(text(for:name:));

// A page's `favicon` for an item of a menu Chromium builds, Bookmarks or
// History, drawn as in ClairUI's own menus (sidebar spec, "A menu item's
// favicon"). Chromium may call it before +startWithHost:, and checks that
// ClairUI responds to it first: for a ClairUI without it, Chromium shows the
// favicon as it is.
+ (NSImage *)menuImageForFavicon:(NSImage *)favicon NS_SWIFT_NAME(menuImage(for:));

// Shows onboarding's window, or brings it forward when it already shows.
// Chromium calls it after +startWithHost:, once the startup profile is ready,
// on a launch it held back because onboarding is unfinished, and again whenever
// a Dock click finds no browser window to show. No browser window opens until
// ClairUI calls -[ClairHost finishOnboarding]. Chromium checks that ClairUI
// responds to it first: for a ClairUI without it, Chromium marks onboarding
// finished and opens the startup window as before.
+ (void)showOnboarding;

@end

NS_ASSUME_NONNULL_END

#endif  // CLAIR_NATIVE_CLAIR_HOST_H_
