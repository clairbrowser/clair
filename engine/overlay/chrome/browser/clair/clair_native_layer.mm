// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/clair_native_layer.h"

#import <AppKit/AppKit.h>

#include <algorithm>
#include <climits>
#include <optional>
#include <string>
#include <vector>

#include "base/apple/bundle_locations.h"
#include "base/apple/foundation_util.h"
#include "base/check.h"
#include "base/command_line.h"
#include "base/files/file_path.h"
#include "base/functional/bind.h"
#include "base/json/json_reader.h"
#include "base/json/json_writer.h"
#include "base/logging.h"
#include "base/process/process.h"
#include "base/strings/string_view_util.h"
#include "base/strings/sys_string_conversions.h"
#include "base/time/time.h"
#include "base/values.h"
#include "chrome/app/chrome_command_ids.h"
#import "chrome/browser/app_controller_mac.h"
#include "chrome/browser/global_keyboard_shortcuts_mac.h"
#import "chrome/browser/clair/ClairHost.h"
#include "chrome/browser/browser_process.h"
#include "chrome/browser/clair/clair_content_blocking.h"
#include "chrome/browser/clair/clair_data_reset.h"
#include "chrome/browser/clair/clair_exporter.h"
#include "chrome/browser/clair/clair_importer.h"
#import "chrome/browser/clair/clair_pin_store.h"
#include "chrome/browser/clair/clair_link_rule_store.h"
#include "chrome/browser/clair/clair_onboarding.h"
#include "chrome/browser/clair/clair_profiles.h"
#include "chrome/browser/clair/clair_sidebar_records.h"
#include "chrome/browser/clair/clair_space_store.h"
#import "chrome/browser/clair/clair_space_tabs.h"
#include "chrome/browser/clair/clair_tab_auto_close.h"
#include "chrome/browser/clair/ungoogled_version.h"
#include "chrome/browser/clair/window/clair_window_group.h"
#include "chrome/browser/clair/window/clair_window_hooks.h"
#include "chrome/browser/download/download_core_service.h"
#include "chrome/browser/download/download_prefs.h"
#include "chrome/browser/lifetime/application_lifetime.h"
#include "chrome/browser/lifetime/browser_shutdown.h"
#include "chrome/browser/lifetime/restartability_monitor.h"
#include "chrome/browser/mac/clair_update_relaunch.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/common/pref_names.h"
#include "components/clair_content_blocking/browser/content_blocking_service.h"
#include "components/clair_content_blocking/browser/sites.h"
#include "components/clair_content_blocking/core/block_lists.h"
#include "components/prefs/pref_service.h"
#include "components/search_engines/search_engines_switches.h"
#include "chrome/browser/ui/navigator/browser_navigator.h"
#include "chrome/browser/ui/navigator/browser_navigator_params.h"
#include "components/tabs/public/tab_interface.h"
#include "components/version_info/version_info.h"
#include "content/public/browser/media_session.h"
#include "content/public/browser/web_contents.h"
#include "net/base/apple/url_conversions.h"
#include "net/base/url_util.h"
#include "services/media_session/public/mojom/media_session.mojom.h"
#include "ui/base/page_transition_types.h"
#include "ui/base/window_open_disposition.h"
#include "url/gurl.h"

namespace {

// Set in the user defaults by a relaunch from the background, for the process
// that replaces it.
NSString* const kRelaunchedInBackgroundKey = @"ClairRelaunchedInBackground";

NSData* DataOfJSON(const base::DictValue& dict) {
  const std::string json = base::WriteJson(dict).value_or("{}");
  return [NSData dataWithBytes:json.data() length:json.size()];
}

// Opens `url` in a new foreground tab of `profile`'s most recently active
// tabbed window that isn't blank, or of the profile of the window that shows
// Spaces when a blank one is in front. With no browser to hold the tab, Navigate
// creates a window.
void OpenURLInProfile(const GURL& url, Profile* profile) {
  if (!profile) {
    LOG(ERROR) << "ClairUI: no profile to open " << url.possibly_invalid_spec()
               << " in";
    return;
  }
  NavigateParams params(ClairWindowGroup::ProfileForPage(profile), url,
                        ui::PAGE_TRANSITION_AUTO_BOOKMARK);
  params.disposition = WindowOpenDisposition::kNewForegroundTab;
  params.window_action = NavigateParams::WindowAction::kShowWindow;
  Navigate(&params);
}

}  // namespace

// Chromium's side of the contract: what ClairUI may ask of the browser.
@interface ClairChromiumHost : NSObject <ClairHost>
@end

namespace {

std::string PinIDOf(ClairPinID pinID) {
  return base::SysNSStringToUTF8(pinID ?: @"");
}

std::string FolderIDOf(ClairFolderID folderID) {
  return base::SysNSStringToUTF8(folderID ?: @"");
}

// A Space's pinned section, or a folder in it. The store refuses a folder of
// another Space.
clair::PinContainer PinContainerOf(ClairSpaceID spaceID,
                                   ClairFolderID folderID) {
  const std::string space = base::SysNSStringToUTF8(spaceID ?: @"");
  const std::string folder = FolderIDOf(folderID);
  return folder.empty() ? clair::PinContainer::OfSpace(space)
                        : clair::PinContainer::OfFolder(space, folder);
}

size_t PinIndexOf(NSInteger index) {
  return index < 0 ? 0 : static_cast<size_t>(index);
}

tabs::TabInterface* TabOf(ClairTabID tabID) {
  return tabID == ClairTabIDNone
             ? nullptr
             : tabs::TabHandle(static_cast<int32_t>(tabID)).Get();
}

// The contract's match, or nullopt for an unknown one.
std::optional<clair::LinkRuleMatch> LinkRuleMatchOf(ClairLinkRuleMatch match) {
  switch (match) {
    case ClairLinkRuleMatchContains:
      return clair::LinkRuleMatch::kContains;
    case ClairLinkRuleMatchPrefix:
      return clair::LinkRuleMatch::kPrefix;
    case ClairLinkRuleMatchDomain:
      return clair::LinkRuleMatch::kDomain;
  }
  return std::nullopt;
}

ClairLinkRuleMatch ContractMatchOf(clair::LinkRuleMatch match) {
  switch (match) {
    case clair::LinkRuleMatch::kContains:
      return ClairLinkRuleMatchContains;
    case clair::LinkRuleMatch::kPrefix:
      return ClairLinkRuleMatchPrefix;
    case clair::LinkRuleMatch::kDomain:
      return ClairLinkRuleMatchDomain;
  }
  return ClairLinkRuleMatchContains;
}

ClairBlockListSection ContractSectionOf(clair::BlockListSection section) {
  switch (section) {
    case clair::BlockListSection::kAds:
      return ClairBlockListSectionAds;
    case clair::BlockListSection::kTrackers:
      return ClairBlockListSectionTrackers;
    case clair::BlockListSection::kCookieBanners:
      return ClairBlockListSectionCookieBanners;
    case clair::BlockListSection::kRegional:
      return ClairBlockListSectionRegional;
  }
  return ClairBlockListSectionAds;
}

NSArray<NSString*>* StringArrayOf(const std::vector<std::string>& strings) {
  NSMutableArray<NSString*>* array =
      [NSMutableArray arrayWithCapacity:strings.size()];
  for (const std::string& string : strings) {
    [array addObject:base::SysUTF8ToNSString(string)];
  }
  return array;
}

}  // namespace

// A link rule, as a snapshot.
@interface ClairChromiumLinkRule : NSObject <ClairLinkRule>
- (instancetype)initWithRule:(const clair::LinkRule&)rule;
@end

@implementation ClairChromiumLinkRule
@synthesize match = _match;
@synthesize text = _text;
@synthesize spaceID = _spaceID;

- (instancetype)initWithRule:(const clair::LinkRule&)rule {
  if ((self = [super init])) {
    _match = ContractMatchOf(rule.match);
    _text = base::SysUTF8ToNSString(rule.text);
    _spaceID = base::SysUTF8ToNSString(rule.space);
  }
  return self;
}
@end

// A filter list Clair offers.
@interface ClairChromiumBlockList : NSObject <ClairBlockList>
- (instancetype)initWithList:(const clair::BlockList&)list;
@end

@implementation ClairChromiumBlockList
@synthesize listID = _listID;
@synthesize name = _name;
@synthesize section = _section;
@synthesize homePage = _homePage;
@synthesize isDefault = _isDefault;

- (instancetype)initWithList:(const clair::BlockList&)list {
  if ((self = [super init])) {
    _listID = base::SysUTF8ToNSString(list.id);
    _name = base::SysUTF8ToNSString(list.name);
    _section = ContractSectionOf(list.section);
    _homePage = net::NSURLWithGURL(GURL(list.home_page));
    _isDefault = list.is_default;
  }
  return self;
}
@end

@implementation ClairChromiumHost

- (NSString*)chromiumVersion {
  return base::SysUTF8ToNSString(version_info::GetVersionNumber());
}

- (NSString*)ungoogledChromiumVersion {
  return @CLAIR_UNGOOGLED_CHROMIUM_VERSION;
}

- (ClairRelaunchBlockers)silentRelaunchBlockers {
  CHECK([NSThread isMainThread]);
  // Chromium's default restart check, which it runs before restarting to
  // apply an update. Its reasons are ClairRelaunchBlockers' bits; no window
  // open isn't a reason to wait.
  using Factor = smart_restart::RestartabilityState;
  static_assert(static_cast<NSUInteger>(ClairRelaunchBlockersIncognitoWindow) ==
                static_cast<NSUInteger>(Factor::kIncognito));
  static_assert(static_cast<NSUInteger>(ClairRelaunchBlockersUnloadPrompt) ==
                static_cast<NSUInteger>(Factor::kBeforeUnloadHandler));
  static_assert(
      static_cast<NSUInteger>(ClairRelaunchBlockersDownloadInProgress) ==
      static_cast<NSUInteger>(Factor::kDownload));
  static_assert(static_cast<NSUInteger>(ClairRelaunchBlockersAudioPlaying) ==
                static_cast<NSUInteger>(Factor::kMedia));
  static_assert(static_cast<NSUInteger>(ClairRelaunchBlockersAppWindow) ==
                static_cast<NSUInteger>(Factor::kAppWindow));
  uint32_t factors = smart_restart::RestartabilityMonitor::ComputeCurrentState()
                         .GetRestartabilityStateFactor();
  factors &= ~static_cast<uint32_t>(Factor::kTotalBrowserCountZero);
  return static_cast<ClairRelaunchBlockers>(factors);
}

- (void)relaunch {
  CHECK([NSThread isMainThread]);
  // Chromium's own relaunch: it restores the session, and its quit flow still
  // asks about downloads in progress.
  NSUserDefaults* defaults = NSUserDefaults.standardUserDefaults;
  if (!NSApp.active) {
    [defaults setBool:YES forKey:kRelaunchedInBackgroundKey];
  }
  chrome::AttemptRelaunch();
  // The quit flow asks about downloads in a nested run loop, so by now the user
  // may have said no. Chromium would keep the relaunch requested, and the next
  // plain quit would reopen Clair.
  if (!browser_shutdown::IsTryingToQuit()) {
    browser_shutdown::SetTryingToQuit(false);
    [defaults removeObjectForKey:kRelaunchedInBackgroundKey];
  }
}

- (void)updateWillInstallOnQuit {
  CHECK([NSThread isMainThread]);
  clair::NoteUpdateWillInstallOnQuit();
}

- (void)openURL:(NSURL*)url {
  CHECK([NSThread isMainThread]);
  GURL gurl(base::SysNSStringToUTF8(url.absoluteString));
  if (!gurl.is_valid()) {
    LOG(ERROR) << "ClairUI: not opening an invalid URL";
    return;
  }
  // The same profile Chromium's own menu commands use, loaded if it isn't yet.
  app_controller_mac::RunInLastProfileSafely(
      base::BindOnce(&OpenURLInProfile, gurl),
      app_controller_mac::kShowProfilePickerOnFailure);
}

- (void)openBlankWindow {
  CHECK([NSThread isMainThread]);
  // Holding the shortcut down opens one window, whichever window or menu took
  // the key.
  NSEvent* event = NSApp.currentEvent;
  if (event.type == NSEventTypeKeyDown && event.isARepeat) {
    return;
  }
  ClairWindowGroup::OpenBlankWindow();
}

// --- Spaces ---

- (NSArray<id<ClairSpace>>*)spaces {
  CHECK([NSThread isMainThread]);
  return clair::SpaceSnapshots();
}

- (NSArray<id<ClairTab>>*)tabsInSpace:(ClairSpaceID)spaceID {
  CHECK([NSThread isMainThread]);
  return spaceID ? clair::TabsInSpace(base::SysNSStringToUTF8(spaceID)) : @[];
}

- (void)addObserver:(id<ClairSpacesObserver>)observer {
  CHECK([NSThread isMainThread]);
  if (observer) {
    clair::AddSpacesObserver(observer);
  }
}

- (ClairSpaceID)createSpaceNamed:(NSString*)name
                            icon:(NSString*)icon
                         profile:(ClairProfileID)profileID {
  CHECK([NSThread isMainThread]);
  const std::string id = clair::ClairSpaceStore::Get()->Create(
      base::SysNSStringToUTF8(name ?: @""), base::SysNSStringToUTF8(icon ?: @""),
      base::SysNSStringToUTF8(profileID ?: @""));
  return id.empty() ? nil : base::SysUTF8ToNSString(id);
}

- (void)renameSpace:(ClairSpaceID)spaceID to:(NSString*)name {
  CHECK([NSThread isMainThread]);
  clair::ClairSpaceStore::Get()->Rename(base::SysNSStringToUTF8(spaceID ?: @""),
                                        base::SysNSStringToUTF8(name ?: @""));
}

- (void)setIcon:(NSString*)icon forSpace:(ClairSpaceID)spaceID {
  CHECK([NSThread isMainThread]);
  clair::ClairSpaceStore::Get()->SetIcon(base::SysNSStringToUTF8(spaceID ?: @""),
                                         base::SysNSStringToUTF8(icon ?: @""));
}

- (void)moveSpace:(ClairSpaceID)spaceID toIndex:(NSInteger)index {
  CHECK([NSThread isMainThread]);
  clair::ClairSpaceStore::Get()->Move(
      base::SysNSStringToUTF8(spaceID ?: @""),
      static_cast<int>(std::clamp<NSInteger>(index, 0, INT_MAX)));
}

- (void)deleteSpace:(ClairSpaceID)spaceID {
  CHECK([NSThread isMainThread]);
  clair::DeleteSpace(base::SysNSStringToUTF8(spaceID ?: @""));
}

- (void)moveTab:(ClairTabID)tabID toSpace:(ClairSpaceID)spaceID {
  CHECK([NSThread isMainThread]);
  if (tabID == ClairTabIDNone || !spaceID) {
    return;
  }
  tabs::TabInterface* tab = tabs::TabHandle(static_cast<int32_t>(tabID)).Get();
  clair::MoveTabToSpace(tab, base::SysNSStringToUTF8(spaceID));
}

// --- Media playback ---

// The tab's media session while it is one the user can control, as
// -[ClairTab mediaPlayback] reports it.
- (content::MediaSession*)controllableMediaSessionOfTab:(ClairTabID)tabID {
  CHECK([NSThread isMainThread]);
  tabs::TabInterface* tab = TabOf(tabID);
  content::MediaSession* session =
      tab ? content::MediaSession::GetIfExists(tab->GetContents()) : nullptr;
  if (!session) {
    return nullptr;
  }
  const media_session::mojom::MediaSessionInfoPtr info =
      session->GetMediaSessionInfoSync();
  using State = media_session::mojom::MediaSessionInfo::SessionState;
  return info && info->is_controllable && info->state != State::kInactive
             ? session
             : nullptr;
}

- (BOOL)mediaSession:(content::MediaSession*)session
              offers:(media_session::mojom::MediaSessionAction)action {
  if (!session) {
    return NO;
  }
  const std::vector<media_session::mojom::MediaSessionAction> actions =
      session->GetMediaSessionActionsSync();
  return std::ranges::find(actions, action) != actions.end();
}

- (void)playMediaInTab:(ClairTabID)tabID {
  if (content::MediaSession* session =
          [self controllableMediaSessionOfTab:tabID]) {
    session->Resume(content::MediaSession::SuspendType::kUI);
  }
}

- (void)pauseMediaInTab:(ClairTabID)tabID {
  if (content::MediaSession* session =
          [self controllableMediaSessionOfTab:tabID]) {
    session->Suspend(content::MediaSession::SuspendType::kUI);
  }
}

- (void)previousMediaTrackInTab:(ClairTabID)tabID {
  content::MediaSession* session = [self controllableMediaSessionOfTab:tabID];
  if ([self mediaSession:session
                  offers:media_session::mojom::MediaSessionAction::
                             kPreviousTrack]) {
    session->PreviousTrack();
  }
}

- (void)nextMediaTrackInTab:(ClairTabID)tabID {
  content::MediaSession* session = [self controllableMediaSessionOfTab:tabID];
  if ([self mediaSession:session
                  offers:media_session::mojom::MediaSessionAction::kNextTrack]) {
    session->NextTrack();
  }
}

// --- Pins ---

- (NSArray<id<ClairPinnedItem>>*)pinnedItemsInSpace:(ClairSpaceID)spaceID {
  CHECK([NSThread isMainThread]);
  return clair::PinnedItemSnapshots(base::SysNSStringToUTF8(spaceID ?: @""));
}

- (NSArray<id<ClairPinnedItem>>*)favoritesOfProfile:(ClairProfileID)profileID {
  CHECK([NSThread isMainThread]);
  // Favorites and favorited splits.
  return clair::FavoriteItemSnapshots(base::SysNSStringToUTF8(profileID ?: @""));
}

- (void)separatePinnedSplit:(ClairPinnedSplitID)splitID {
  CHECK([NSThread isMainThread]);
  if (splitID) {
    clair::SeparatePinnedSplit(base::SysNSStringToUTF8(splitID));
  }
}

- (void)pinTab:(ClairTabID)tabID
      inFolder:(ClairFolderID)folderID
       atIndex:(NSInteger)index {
  CHECK([NSThread isMainThread]);
  clair::PinTab(TabOf(tabID), FolderIDOf(folderID), PinIndexOf(index),
                /*favorite=*/false);
}

- (void)favoriteTab:(ClairTabID)tabID atIndex:(NSInteger)index {
  CHECK([NSThread isMainThread]);
  clair::PinTab(TabOf(tabID), std::string(), PinIndexOf(index),
                /*favorite=*/true);
}

- (void)movePin:(ClairPinID)pinID
        toSpace:(ClairSpaceID)spaceID
         folder:(ClairFolderID)folderID
        atIndex:(NSInteger)index {
  CHECK([NSThread isMainThread]);
  clair::MovePin(PinIDOf(pinID), PinContainerOf(spaceID, folderID),
                 PinIndexOf(index));
}

- (void)movePin:(ClairPinID)pinID toFavoritesAtIndex:(NSInteger)index {
  CHECK([NSThread isMainThread]);
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  const clair::Pin* pin = store->Find(PinIDOf(pinID));
  if (!pin) {
    return;
  }
  clair::MovePin(pin->id,
                 clair::PinContainer::OfProfile(store->ProfileOf(*pin)),
                 PinIndexOf(index));
}

- (void)removePin:(ClairPinID)pinID {
  CHECK([NSThread isMainThread]);
  clair::RemovePin(PinIDOf(pinID));
}

- (void)returnToPinnedURL:(ClairPinID)pinID {
  CHECK([NSThread isMainThread]);
  clair::ReturnToPinnedURL(PinIDOf(pinID));
}

- (void)replacePinnedURLWithCurrent:(ClairPinID)pinID {
  CHECK([NSThread isMainThread]);
  clair::ReplacePinnedURLWithCurrent(PinIDOf(pinID));
}

- (void)setPinnedURL:(NSURL*)url forPin:(ClairPinID)pinID {
  CHECK([NSThread isMainThread]);
  clair::SetPinnedURL(PinIDOf(pinID),
                      GURL(base::SysNSStringToUTF8(url.absoluteString ?: @"")));
}

- (void)setName:(NSString*)name forTab:(ClairTabID)tabID {
  CHECK([NSThread isMainThread]);
  tabs::TabInterface* tab = TabOf(tabID);
  ClairSpaceTabs* lists =
      tab ? ClairSpaceTabs::ForWebContents(tab->GetContents()) : nullptr;
  if (lists) {
    lists->SetName(tab, base::SysNSStringToUTF8(name ?: @""));
    clair::UpdateWindowTitles();
  }
}

- (void)setName:(NSString*)name forPin:(ClairPinID)pinID {
  CHECK([NSThread isMainThread]);
  clair::SetPinName(PinIDOf(pinID), base::SysNSStringToUTF8(name ?: @""));
}

- (void)setIcon:(NSString*)icon forTab:(ClairTabID)tabID {
  CHECK([NSThread isMainThread]);
  tabs::TabInterface* tab = TabOf(tabID);
  // A blank window's tabs take none from the user. One moved there, by an
  // extension, keeps its own, and so does its copy.
  if (ClairSpaceTabs* lists =
          tab ? ClairSpaceTabs::ForWebContents(tab->GetContents()) : nullptr;
      lists && !ClairSpaceTabs::IsBlankSpace(lists->SpaceOf(tab))) {
    lists->SetIcon(tab, base::SysNSStringToUTF8(icon ?: @""));
  }
}

- (void)setIcon:(NSString*)icon forPin:(ClairPinID)pinID {
  CHECK([NSThread isMainThread]);
  clair::SetPinIcon(PinIDOf(pinID), base::SysNSStringToUTF8(icon ?: @""));
}

// (split-view spec, "Naming a split")
- (void)setSplitName:(NSString*)name forTab:(ClairTabID)tabID {
  CHECK([NSThread isMainThread]);
  tabs::TabInterface* tab = TabOf(tabID);
  if (ClairSpaceTabs* lists =
          tab ? ClairSpaceTabs::ForWebContents(tab->GetContents()) : nullptr) {
    lists->SetSplitName(tab, base::SysNSStringToUTF8(name ?: @""));
  }
}

- (void)setName:(NSString*)name forPinnedSplit:(ClairPinnedSplitID)splitID {
  CHECK([NSThread isMainThread]);
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  const std::string id = base::SysNSStringToUTF8(splitID ?: @"");
  if (store->FindSplit(id)) {
    store->SetName(id, base::SysNSStringToUTF8(name ?: @""));
  }
}

// --- Folders ---

- (ClairFolderID)createFolderNamed:(NSString*)name
                           inSpace:(ClairSpaceID)spaceID
                            folder:(ClairFolderID)folderID
                           atIndex:(NSInteger)index {
  CHECK([NSThread isMainThread]);
  const std::string id = clair::ClairPinStore::Get()->CreateFolder(
      PinContainerOf(spaceID, folderID), PinIndexOf(index),
      base::SysNSStringToUTF8(name ?: @""));
  return id.empty() ? nil : base::SysUTF8ToNSString(id);
}

- (void)renameFolder:(ClairFolderID)folderID to:(NSString*)name {
  CHECK([NSThread isMainThread]);
  clair::ClairPinStore::Get()->RenameFolder(
      FolderIDOf(folderID), base::SysNSStringToUTF8(name ?: @""));
}

- (void)setFolder:(ClairFolderID)folderID open:(BOOL)open {
  CHECK([NSThread isMainThread]);
  clair::SetFolderOpen(FolderIDOf(folderID), open);
}

- (void)moveFolder:(ClairFolderID)folderID
           toSpace:(ClairSpaceID)spaceID
            folder:(ClairFolderID)outerFolderID
           atIndex:(NSInteger)index {
  CHECK([NSThread isMainThread]);
  clair::MoveFolder(FolderIDOf(folderID),
                    PinContainerOf(spaceID, outerFolderID), PinIndexOf(index));
}

- (void)duplicateFolder:(ClairFolderID)folderID {
  CHECK([NSThread isMainThread]);
  clair::DuplicateFolder(FolderIDOf(folderID));
}

- (void)deleteFolder:(ClairFolderID)folderID {
  CHECK([NSThread isMainThread]);
  clair::DeleteFolder(FolderIDOf(folderID));
}

- (void)closeTabsInFolder:(ClairFolderID)folderID {
  CHECK([NSThread isMainThread]);
  clair::CloseTabsInFolder(FolderIDOf(folderID));
}

- (ClairSpaceID)turnFolderIntoSpace:(ClairFolderID)folderID {
  CHECK([NSThread isMainThread]);
  const std::string space = clair::TurnFolderIntoSpace(FolderIDOf(folderID));
  return space.empty() ? nil : base::SysUTF8ToNSString(space);
}

// --- Profiles ---

- (NSArray<id<ClairProfile>>*)profiles {
  CHECK([NSThread isMainThread]);
  return clair::ProfileSnapshots();
}

- (void)createProfileNamed:(NSString*)name
                completion:(void (^)(ClairProfileID))completion {
  CHECK([NSThread isMainThread]);
  void (^done)(ClairProfileID) = [completion copy];
  clair::ClairProfiles::Get()->Create(
      base::SysNSStringToUTF8(name ?: @""),
      base::BindOnce(
          [](void (^done)(ClairProfileID), const std::string& id) {
            if (done) {
              done(id.empty() ? nil : base::SysUTF8ToNSString(id));
            }
          },
          done));
}

- (void)renameProfile:(ClairProfileID)profileID to:(NSString*)name {
  CHECK([NSThread isMainThread]);
  clair::ClairProfiles::Get()->Rename(base::SysNSStringToUTF8(profileID ?: @""),
                                      base::SysNSStringToUTF8(name ?: @""));
}

- (void)deleteProfile:(ClairProfileID)profileID {
  CHECK([NSThread isMainThread]);
  clair::ClairProfiles::Get()->Delete(base::SysNSStringToUTF8(profileID ?: @""));
}

- (void)setProfile:(ClairProfileID)profileID forSpace:(ClairSpaceID)spaceID {
  CHECK([NSThread isMainThread]);
  clair::SetSpaceProfile(base::SysNSStringToUTF8(spaceID ?: @""),
                         base::SysNSStringToUTF8(profileID ?: @""));
}

- (void)downloadSettingsForProfile:(ClairProfileID)profileID
                        completion:(void (^)(NSURL*, BOOL))completion {
  CHECK([NSThread isMainThread]);
  void (^done)(NSURL*, BOOL) = [completion copy];
  clair::ClairProfiles::Get()->Load(
      base::SysNSStringToUTF8(profileID ?: @""),
      base::BindOnce(
          [](void (^done)(NSURL*, BOOL), Profile* profile) {
            DownloadPrefs* prefs =
                profile ? DownloadPrefs::FromBrowserContext(profile) : nullptr;
            if (!done) {
              return;
            }
            if (!prefs) {
              done(nil, NO);
              return;
            }
            done(base::apple::FilePathToNSURL(prefs->DownloadPath()),
                 prefs->PromptForDownload());
          },
          done));
}

- (void)setDownloadDirectory:(NSURL*)directory forProfile:(ClairProfileID)profileID {
  CHECK([NSThread isMainThread]);
  if (!directory.fileURL) {
    return;
  }
  const base::FilePath path = base::apple::NSURLToFilePath(directory);
  clair::ClairProfiles::Get()->Load(
      base::SysNSStringToUTF8(profileID ?: @""),
      base::BindOnce(
          [](base::FilePath path, Profile* profile) {
            if (!profile) {
              return;
            }
            // download.default_directory and savefile.default_directory, and
            // downloads stop asking where to save.
            DownloadPrefs::FromBrowserContext(profile)->SetDownloadPath(path);
            profile->GetPrefs()->SetBoolean(prefs::kPromptForDownload, false);
          },
          path));
}

- (void)setAsksWhereToSave:(BOOL)asks forProfile:(ClairProfileID)profileID {
  CHECK([NSThread isMainThread]);
  clair::ClairProfiles::Get()->Load(
      base::SysNSStringToUTF8(profileID ?: @""),
      base::BindOnce(
          [](bool asks, Profile* profile) {
            if (profile) {
              profile->GetPrefs()->SetBoolean(prefs::kPromptForDownload, asks);
            }
          },
          static_cast<bool>(asks)));
}

- (void)openURL:(NSURL*)url inProfile:(ClairProfileID)profileID {
  CHECK([NSThread isMainThread]);
  GURL gurl(base::SysNSStringToUTF8(url.absoluteString ?: @""));
  if (!gurl.is_valid()) {
    LOG(ERROR) << "ClairUI: not opening an invalid URL";
    return;
  }
  // The profile's Space shown most recently, or its first.
  const std::string space = ClairWindowGroup::SpaceOfProfile(
      base::SysNSStringToUTF8(profileID ?: @""));
  if (space.empty()) {
    return;
  }
  ClairWindowGroup::OpenInSpace(space, gurl);
}

// --- Link rules ---

- (NSArray<id<ClairLinkRule>>*)linkRules {
  CHECK([NSThread isMainThread]);
  NSMutableArray<id<ClairLinkRule>>* rules = [NSMutableArray array];
  for (const clair::LinkRule& rule : clair::ClairLinkRuleStore::Get()->rules()) {
    [rules addObject:[[ClairChromiumLinkRule alloc] initWithRule:rule]];
  }
  return rules;
}

- (void)replaceLinkRules:(NSArray<id<ClairLinkRule>>*)rules {
  CHECK([NSThread isMainThread]);
  std::vector<clair::LinkRule> copies;
  for (id<ClairLinkRule> rule in rules) {
    std::optional<clair::LinkRuleMatch> match = LinkRuleMatchOf(rule.match);
    if (!match) {
      continue;
    }
    copies.push_back({std::string(), *match,
                      base::SysNSStringToUTF8(rule.text ?: @""),
                      base::SysNSStringToUTF8(rule.spaceID ?: @"")});
  }
  // The store drops invalid rules and repeats.
  clair::ClairLinkRuleStore::Get()->Replace(std::move(copies));
}

- (BOOL)isValidLinkRuleText:(NSString*)text
                   forMatch:(ClairLinkRuleMatch)match {
  CHECK([NSThread isMainThread]);
  std::optional<clair::LinkRuleMatch> engine_match = LinkRuleMatchOf(match);
  return engine_match &&
         clair::ReadLinkRuleText(base::SysNSStringToUTF8(text ?: @""),
                                 *engine_match)
             .has_value();
}

- (NSString*)linkRuleText:(NSString*)text forMatch:(ClairLinkRuleMatch)match {
  CHECK([NSThread isMainThread]);
  const std::string utf8 = base::SysNSStringToUTF8(text ?: @"");
  std::optional<clair::LinkRuleMatch> engine_match = LinkRuleMatchOf(match);
  return base::SysUTF8ToNSString(
      clair::LinkRuleText(utf8, engine_match.value_or(
                                    clair::LinkRuleMatch::kContains)));
}

// --- Sites ---

- (NSString*)siteForURL:(NSURL*)url {
  CHECK([NSThread isMainThread]);
  const std::string site = clair::SiteOf(net::GURLWithNSURL(url));
  return site.empty() ? nil : base::SysUTF8ToNSString(site);
}

- (BOOL)isLocalURL:(NSURL*)url {
  CHECK([NSThread isMainThread]);
  return net::IsLocalhost(net::GURLWithNSURL(url));
}

// --- Content blocking ---

- (NSArray<id<ClairBlockList>>*)blockLists {
  CHECK([NSThread isMainThread]);
  NSMutableArray<id<ClairBlockList>>* lists = [NSMutableArray array];
  for (const clair::BlockList& list : clair::BlockLists()) {
    [lists addObject:[[ClairChromiumBlockList alloc] initWithList:list]];
  }
  return lists;
}

- (NSArray<NSString*>*)enabledBlockListIDs {
  CHECK([NSThread isMainThread]);
  return StringArrayOf(clair::ContentBlockingService::Get()->EnabledLists());
}

- (void)setEnabledBlockListIDs:(NSArray<NSString*>*)listIDs
                    asDefaults:(BOOL)asDefaults {
  CHECK([NSThread isMainThread]);
  std::vector<std::string> ids;
  for (NSString* listID in listIDs) {
    ids.push_back(base::SysNSStringToUTF8(listID));
  }
  clair::ContentBlockingService::Get()->SetEnabledLists(ids, asDefaults);
}

- (BOOL)blockListsWereChosen {
  CHECK([NSThread isMainThread]);
  return clair::ContentBlockingService::Get()->WereListsChosen();
}

- (void)startContentBlocking {
  CHECK([NSThread isMainThread]);
  clair::ContentBlockingService::Get()->Start();
}

- (NSArray<NSString*>*)contentBlockingExcludedSites {
  CHECK([NSThread isMainThread]);
  return StringArrayOf(clair::ContentBlockingService::Get()->ExcludedSites());
}

- (void)setContentBlockingExcluded:(BOOL)excluded forSite:(NSString*)site {
  CHECK([NSThread isMainThread]);
  clair::ContentBlockingService::Get()->SetExcluded(
      base::SysNSStringToUTF8(site), excluded);
}

// --- App settings ---

- (BOOL)warnsBeforeQuitting {
  CHECK([NSThread isMainThread]);
  return g_browser_process->local_state()->GetBoolean(
      prefs::kConfirmToQuitEnabled);
}

- (void)setWarnsBeforeQuitting:(BOOL)warns {
  CHECK([NSThread isMainThread]);
  g_browser_process->local_state()->SetBoolean(prefs::kConfirmToQuitEnabled,
                                               warns);
}

- (void)quitWithoutWarning {
  CHECK([NSThread isMainThread]);
  // No menu item as the sender, so clair::MaybeConfirmQuit lets it through.
  [NSApp terminate:nil];
}

// --- Resetting Clair ---

- (void)deleteAllDataAndQuit {
  CHECK([NSThread isMainThread]);
  clair::DeleteAllDataAndQuit();
}

// --- The sidebar's records ---

- (NSData*)sidebarRecords {
  CHECK([NSThread isMainThread]);
  return DataOfJSON(clair::ClairSidebarRecords::Get()->Read());
}

- (NSData*)pageIconOfSidebarItem:(NSString*)itemID {
  CHECK([NSThread isMainThread]);
  return clair::ClairSidebarRecords::Get()->IconOf(
      base::SysNSStringToUTF8(itemID));
}

- (NSData*)applySidebarChanges:(NSData*)changes {
  CHECK([NSThread isMainThread]);
  std::optional<base::DictValue> parsed = base::JSONReader::ReadDict(
      base::as_string_view(base::apple::NSDataToSpan(changes)),
      base::JSON_PARSE_RFC);
  return DataOfJSON(parsed
                        ? clair::ClairSidebarRecords::Get()->Apply(*parsed)
                        : base::DictValue());
}

- (void)bringBackTabsWithCompletion:(void (^)(BOOL))completion {
  CHECK([NSThread isMainThread]);
  void (^block)(BOOL) = [completion copy];
  clair::ClairSidebarRecords::Get()->BringTabsBack(base::BindOnce(
      [](void (^block)(BOOL), bool all) {
        if (block) {
          block(all);
        }
      },
      block));
}

- (BOOL)setRecordID:(NSString*)recordID forProfile:(ClairProfileID)profileID {
  CHECK([NSThread isMainThread]);
  return clair::ClairProfiles::Get()->SetStoredID(
      base::SysNSStringToUTF8(profileID), base::SysNSStringToUTF8(recordID));
}

- (BOOL)keepsSidebarRemovals {
  CHECK([NSThread isMainThread]);
  return clair::ClairSidebarRecords::Get()->keeps_removals();
}

- (void)setKeepsSidebarRemovals:(BOOL)keeps {
  CHECK([NSThread isMainThread]);
  clair::ClairSidebarRecords::Get()->SetKeepsRemovals(keeps);
}

- (NSArray<NSString*>*)sidebarRemovals {
  CHECK([NSThread isMainThread]);
  NSMutableArray<NSString*>* ids = [NSMutableArray array];
  for (const std::string& item : clair::ClairSidebarRecords::Get()->Removals()) {
    [ids addObject:base::SysUTF8ToNSString(item)];
  }
  return ids;
}

- (void)forgetSidebarRemovals:(NSArray<NSString*>*)itemIDs {
  CHECK([NSThread isMainThread]);
  std::set<std::string> ids;
  for (NSString* item in itemIDs) {
    ids.insert(base::SysNSStringToUTF8(item));
  }
  clair::ClairSidebarRecords::Get()->ForgetRemovals(ids);
}

- (NSDate*)closesSyncedTabsUntil {
  CHECK([NSThread isMainThread]);
  const std::optional<base::Time> until = clair::SyncedTabsCloseUntil();
  return until ? until->ToNSDate() : nil;
}

- (void)setClosesSyncedTabsUntil:(NSDate*)until {
  CHECK([NSThread isMainThread]);
  clair::CloseSyncedTabsUntil(
      until ? std::optional(base::Time::FromNSDate(until)) : std::nullopt);
}

// --- Importing from another browser ---

- (void)makeExportSnapshotOfProfiles:(NSArray<NSString*>*)profileIDs
                    includingHistory:(BOOL)includesHistory
                          intoFolder:(NSURL*)folder
                            progress:(void (^)(double, NSString*))progress
                          completion:(void (^)(NSData*, NSString*, ClairProfileID))
                                         completion {
  CHECK([NSThread isMainThread]);
  void (^progressBlock)(double, NSString*) = [progress copy];
  void (^completionBlock)(NSData*, NSString*, ClairProfileID) =
      [completion copy];
  std::vector<std::string> profiles;
  for (NSString* profileID in profileIDs) {
    profiles.push_back(base::SysNSStringToUTF8(profileID));
  }
  clair::MakeExportSnapshot(
      std::move(profiles), includesHistory,
      base::FilePath(base::SysNSStringToUTF8(folder.path)),
      base::BindRepeating(
          [](void (^progress)(double, NSString*), double fraction,
             const std::string& phase) {
            if (progress) {
              progress(fraction, base::SysUTF8ToNSString(phase));
            }
          },
          progressBlock),
      base::BindOnce(
          [](void (^completion)(NSData*, NSString*, ClairProfileID),
             std::optional<std::string> snapshot,
             clair::ExportFailure failure) {
            if (!completion) {
              return;
            }
            if (snapshot) {
              completion([NSData dataWithBytes:snapshot->data()
                                        length:snapshot->size()],
                         nil, nil);
              return;
            }
            completion(nil,
                       failure.problem.empty()
                           ? nil
                           : base::SysUTF8ToNSString(failure.problem),
                       failure.profile.empty()
                           ? nil
                           : base::SysUTF8ToNSString(failure.profile));
          },
          completionBlock));
}

- (void)applyImportPlan:(NSData*)plan
               progress:(void (^)(double, NSString*))progress
             completion:(void (^)(NSData*))completion {
  CHECK([NSThread isMainThread]);
  void (^progressBlock)(double, NSString*) = [progress copy];
  void (^completionBlock)(NSData*) = [completion copy];
  std::string json(static_cast<const char*>(plan.bytes), plan.length);
  clair::ApplyImportPlan(
      json,
      base::BindRepeating(
          [](void (^progress)(double, NSString*), double fraction,
             const std::string& phase) {
            if (progress) {
              progress(fraction, base::SysUTF8ToNSString(phase));
            }
          },
          progressBlock),
      base::BindOnce(
          [](void (^completion)(NSData*), const std::string& summary) {
            if (completion) {
              completion([NSData dataWithBytes:summary.data()
                                        length:summary.size()]);
            }
          },
          completionBlock));
}

// --- Onboarding ---

- (void)finishOnboarding {
  CHECK([NSThread isMainThread]);
  clair::FinishOnboarding();
}

@end

namespace clair {

namespace {

// The host ClairUI was started with, kept for the life of the process.
ClairChromiumHost* __strong g_host = nil;

// ClairUI's entry point, once started.
Class<ClairUIEntryPoint> g_entry_point = nil;

// A ClairUI.framework that is present but doesn't load leaves Clair without its
// interface. Say so and quit before any browser window opens, rather than fall
// back to Chromium's window.
[[noreturn]] void FailToStart(const std::string& reason) {
  LOG(ERROR) << "ClairUI: " << reason << "; quitting";
  NSAlert* alert = [[NSAlert alloc] init];
  alert.alertStyle = NSAlertStyleCritical;
  alert.messageText = @"Clair couldn’t start its interface.";
  alert.informativeText =
      @"Clair can’t open windows without it. Download Clair again from "
      @"github.com/clairbrowser/clair to fix it.";
  [alert addButtonWithTitle:@"Quit"];
  [NSApp activateIgnoringOtherApps:YES];
  [alert runModal];
  base::Process::TerminateCurrentProcessImmediately(1);
}

// When to stop keeping a background relaunch in the background. Null otherwise.
base::TimeTicks g_stay_in_background_until;

}  // namespace

bool IsNativeLayerRunning() {
  return g_entry_point != nil;
}

NSString* EngineText(ClairEngineText text, NSString* name) {
  // An older ClairUI doesn't answer the selector, and a later ClairEngineText
  // is one this ClairUI answers with nothing.
  if (g_entry_point &&
      [g_entry_point respondsToSelector:@selector(textFor:name:)]) {
    NSString* answer = [g_entry_point textFor:text name:name];
    if (answer.length > 0) {
      return answer;
    }
  }
  // The same wording as ClairUI's catalog has in English
  // (native/ClairUI/ClairUIMain.swift).
  switch (text) {
    case ClairEngineTextBookmarkThisPage:
      return @"Bookmark This Page\u2026";
    case ClairEngineTextEditBookmark:
      return @"Edit Bookmark\u2026";
    case ClairEngineTextFirstSpaceName:
      return base::SysUTF8ToNSString(ClairSpaceStore::kFirstSpaceName);
    case ClairEngineTextPointerHidden:
      return @"Your cursor is hidden. Press |esc| to show cursor.";
    case ClairEngineTextExtensionIsMalware:
      return [NSString
          stringWithFormat:@"\u201C%@\u201D contains malware, so Clair "
                           @"turned it off for your safety.",
                           name ?: @""];
    case ClairEngineTextExtensionsAreMalware:
      return @"These extensions contain malware, so Clair turned them off "
             @"for your safety.";
  }
  return @"";
}

NSImage* MenuImageForFavicon(NSImage* favicon) {
  if (favicon && g_entry_point &&
      [g_entry_point respondsToSelector:@selector(menuImageForFavicon:)]) {
    return [g_entry_point menuImageForFavicon:favicon];
  }
  return favicon;
}

namespace {

// Once the quit is known to come from the user: shows ClairUI's quit dialog
// when warn-before-quitting is on and no download is in progress. Chromium's
// own download warning asks otherwise.
bool AskBeforeQuitting() {
  if (!IsNativeLayerRunning() || browser_shutdown::IsTryingToQuit()) {
    return false;
  }
  if (!g_browser_process->local_state()->GetBoolean(
          prefs::kConfirmToQuitEnabled)) {
    return false;
  }
  if (DownloadCoreService::BlockingShutdownCountAllProfiles() > 0) {
    return false;
  }
  return ShowQuitConfirmation();
}

}  // namespace

bool MaybeConfirmQuit(id sender) {
  // A click on Clair > Quit Clair sends the item itself.
  NSMenuItem* item = base::apple::ObjCCast<NSMenuItem>(sender);
  return item && item.tag == IDC_EXIT && AskBeforeQuitting();
}

bool MaybeConfirmKeyboardQuit() {
  // Cmd+Q runs IDC_EXIT through the window's command dispatcher, and
  // chrome::Exit() reaches -confirmQuitIfNeeded with the key still current.
  NSEvent* event = NSApp.currentEvent;
  return event && CommandForKeyEvent(event).chrome_command == IDC_EXIT &&
         AskBeforeQuitting();
}

id<ClairWindow> CreateClairWindow(id<ClairBrowser> browser) {
  CHECK([NSThread isMainThread]);
  CHECK(g_entry_point);
  return [g_entry_point windowForBrowser:browser];
}

bool CanShowOnboarding() {
  return g_entry_point &&
         [g_entry_point respondsToSelector:@selector(showOnboarding)];
}

void ShowOnboarding() {
  CHECK([NSThread isMainThread]);
  CHECK(CanShowOnboarding());
  [g_entry_point showOnboarding];
}

bool ShouldStayInBackground() {
  if (g_stay_in_background_until.is_null()) {
    return false;
  }
  if (NSApp.active || base::TimeTicks::Now() >= g_stay_in_background_until) {
    g_stay_in_background_until = base::TimeTicks();
    return false;
  }
  return true;
}

void StartNativeLayer() {
  CHECK([NSThread isMainThread]);
  if (g_host) {
    LOG(ERROR) << "ClairUI: already started";
    return;
  }

  // Google is the default in every country, so Chromium's search engine choice
  // screen never shows. Profiles load after this, and the choice service reads
  // the switch each time it decides.
  base::CommandLine::ForCurrentProcess()->AppendSwitch(
      switches::kDisableSearchEngineChoiceScreen);

  NSUserDefaults* defaults = NSUserDefaults.standardUserDefaults;
  if ([defaults boolForKey:kRelaunchedInBackgroundKey]) {
    [defaults removeObjectForKey:kRelaunchedInBackgroundKey];
    g_stay_in_background_until = base::TimeTicks::Now() + base::Minutes(1);
  }

  // Before ClairUI asks for it. An engine without ClairUI has it for tests.
  InitContentBlocking();

  const base::FilePath path = base::apple::OuterBundlePath()
                                  .Append("Contents")
                                  .Append("Frameworks")
                                  .Append("ClairUI.framework");
  NSBundle* bundle =
      [NSBundle bundleWithPath:base::apple::FilePathToNSString(path)];
  if (!bundle) {
    LOG(WARNING) << "ClairUI: no framework at " << path
                 << "; running without the native layer";
    return;
  }
  NSError* error = nil;
  if (![bundle loadAndReturnError:&error]) {
    FailToStart("could not load " + path.value() + ": " +
                base::SysNSStringToUTF8(error.description));
  }
  Class principal = bundle.principalClass;
  if (!principal ||
      ![principal conformsToProtocol:@protocol(ClairUIEntryPoint)] ||
      ![principal respondsToSelector:@selector(windowForBrowser:)]) {
    FailToStart("the principal class of " + path.value() +
                " doesn't conform to ClairUIEntryPoint");
  }

  // Private folders a crashed import left.
  RemoveLeftoverImportFolders();
  // Before ClairUI reads its preferences.
  FinishInterruptedReset();

  g_host = [[ClairChromiumHost alloc] init];
  g_entry_point = (Class<ClairUIEntryPoint>)principal;
  // The restore setting, read once, before session restore.
  ClairWindowGroup::Start();
  // Before session restore, so it hears it.
  StartTabAutoClose();
  [g_entry_point startWithHost:g_host];
  clair::InstallNativeWindowMenus();
  // Before StartupBrowserCreator launches, which it may hold.
  StartOnboarding();
  LOG(INFO) << "ClairUI: started from " << path;
}

}  // namespace clair
