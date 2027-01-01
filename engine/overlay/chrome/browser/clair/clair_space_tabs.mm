// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#import "chrome/browser/clair/clair_space_tabs.h"

#include <algorithm>
#include <limits>
#include <map>
#include <set>
#include <tuple>
#include <utility>

#include "base/barrier_closure.h"
#include "base/check.h"
#include "base/functional/bind.h"
#include "base/logging.h"
#include "base/memory/ref_counted.h"
#include "base/no_destructor.h"
#include "base/strings/escape.h"
#include "base/strings/string_util.h"
#include "base/strings/string_number_conversions.h"
#include "base/strings/sys_string_conversions.h"
#include "base/task/sequenced_task_runner.h"
#include "chrome/browser/browser_process.h"
#import "chrome/browser/clair/clair_pin_store.h"
#include "chrome/browser/clair/clair_order_key.h"
#include "chrome/browser/clair/clair_profiles.h"
#include "chrome/browser/clair/clair_sidebar_records.h"
#include "chrome/browser/clair/window/clair_splits.h"
#include "chrome/browser/clair/window/clair_browser_window.h"
#include "chrome/browser/clair/window/clair_page_capture.h"
#include "chrome/browser/clair/window/clair_window_group.h"
#include "chrome/browser/clair/window/clair_peek_session.h"
#include "chrome/browser/clair/window/clair_peeks.h"
#include "chrome/browser/clair/window/clair_space_session.h"
#include "chrome/browser/lifetime/browser_shutdown.h"
#include "chrome/browser/media/webrtc/media_capture_devices_dispatcher.h"
#include "chrome/browser/media/webrtc/media_stream_capture_indicator.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/profiles/profile_manager.h"
#include "chrome/browser/profiles/profiles_state.h"
#include "chrome/browser/sessions/session_restore.h"
#include "chrome/browser/sessions/session_service.h"
#include "chrome/browser/sessions/session_service_factory.h"
#include "chrome/browser/sessions/tab_restore_service_factory.h"
#include "chrome/browser/ssl/chrome_security_state_util.h"
#include "chrome/browser/ui/browser.h"
#include "chrome/browser/ui/browser_commands.h"
#include "chrome/browser/ui/browser_window/public/browser_window_interface.h"
#include "chrome/browser/ui/recently_audible_helper.h"
#include "chrome/browser/ui/tabs/tab_enums.h"
#include "chrome/browser/ui/tabs/tab_strip_model.h"
#include "chrome/common/webui_url_constants.h"
#include "components/content_settings/browser/page_specific_content_settings.h"
#include "components/content_settings/core/common/content_settings_types.h"
#include "components/favicon/content/content_favicon_driver.h"
#include "components/infobars/content/content_infobar_manager.h"
#include "components/infobars/core/confirm_infobar_delegate.h"
#include "components/infobars/core/infobar.h"
#include "components/security_state/core/security_state.h"
#include "components/sessions/content/session_tab_helper.h"
#include "components/sessions/core/tab_restore_service.h"
#include "components/url_formatter/url_formatter.h"
#include "base/scoped_observation.h"
#include "base/strings/utf_string_conversions.h"
#include "base/uuid.h"
#include "components/favicon/core/favicon_driver_observer.h"
#include "content/public/browser/navigation_controller.h"
#include "content/public/browser/navigation_entry.h"
#include "content/public/browser/navigation_handle.h"
#include "content/public/browser/media_session.h"
#include "content/public/browser/web_contents.h"
#include "content/public/browser/web_contents_observer.h"
#include "content/public/common/referrer.h"
#include "content/public/common/url_constants.h"
#include "third_party/blink/public/common/input/web_input_event.h"
#include "mojo/public/cpp/bindings/receiver.h"
#include "net/base/apple/url_conversions.h"
#include "services/media_session/public/mojom/media_session.mojom.h"
#include "ui/base/page_transition_types.h"
#include "ui/gfx/image/image.h"
#include "url/gurl.h"

namespace {

// --- The Space tag ---------------------------------------------------

const void* const kSpaceTagKey = &kSpaceTagKey;
const void* const kSpaceTabsKey = &kSpaceTabsKey;
const void* const kPlaceholderKey = &kPlaceholderKey;

const void* const kOpenedFromLinkKey = &kOpenedFromLinkKey;

// Marks a window's placeholder tab.
struct PlaceholderMark : public base::SupportsUserData::Data {};

// When the user last clicked, touched or pressed a key in the page a tab shows.
// It goes with the page: the next one may ask for protected media as it loads.
const void* const kInteractionKey = &kInteractionKey;
struct InteractionMark : public base::SupportsUserData::Data {
  const base::TimeTicks time = base::TimeTicks::Now();
};

// Marks a link opened in a new tab, with the tab it was opened from and
// whether it opened in the background, until it joins its Space's list.
struct OpenedFromLinkMark : public base::SupportsUserData::Data {
  OpenedFromLinkMark(tabs::TabHandle opener, bool in_background)
      : opener(opener), in_background(in_background) {}
  tabs::TabHandle opener;
  bool in_background;
};

// A tab's Space, kept on its WebContents so it follows the tab between
// windows and comes back with it from a session.
struct SpaceTag : public base::SupportsUserData::Data {
  std::string space;
  // From a restored session: the tab's index in its Space's list when it was
  // saved. It orders restored tabs until the list is next written.
  std::optional<int> rank;
  // What the session holds for the tab, so it's written only on a change.
  std::string written_space;
  int written_rank = -1;
  // The window group a restored tab's window belonged to, and the group the
  // session holds for it.
  std::string window;
  std::string written_window;
  // The pin the tab is bound to, is to be bound to as it joins a strip, or was
  // bound to before Remove Pin, so that Restore Last Closed Tab binds it again.
  // Bound or not is ClairSpaceTabs::bound_'s.
  std::string pin;
  // The tab's custom name and icon while it isn't bound; a bound tab's are its
  // pin's.
  clair::TabLook look;
  // What the session holds for the two; nullopt when unknown.
  std::optional<std::string> written_pin;
  std::optional<clair::TabLook> written_look;
  // The name of the split the tab is a pane of, which its partner carries too,
  // and what the session holds for it. A tab that left its split by closing its
  // partner keeps it, unshown.
  std::string split_name;
  std::optional<std::string> written_split_name;
  // Its ID and sort key in the sidebar's records, empty until they're first
  // read, and what the session holds for them.
  std::string record_id;
  std::string record_order;
  std::string written_record_id;
  std::string written_record_order;
  // When the tab was first listed, by a count; a split's row keeps the place of
  // the pane listed first.
  uint64_t listed = 0;
  // When the tab was last in use, and what the session holds for it.
  base::Time last_used;
  base::Time written_last_used;
  // The tab a link opened in a new tab was opened from: the tabs opened from
  // a tab, and from those, follow it in its list, as in Arc.
  tabs::TabHandle opener;
};

uint64_t NextListed() {
  static uint64_t count = 0;
  return ++count;
}

// The group of the window holding `contents`, or empty.
std::string GroupOf(content::WebContents* contents) {
  ClairBrowserWindow* window = ClairBrowserWindow::FromWebContents(contents);
  ClairWindowGroup* group = window ? ClairWindowGroup::Of(window) : nullptr;
  return group ? group->id() : std::string();
}

SpaceTag* GetTag(content::WebContents* contents) {
  return contents ? static_cast<SpaceTag*>(contents->GetUserData(kSpaceTagKey))
                  : nullptr;
}

SpaceTag* EnsureTag(content::WebContents* contents) {
  if (SpaceTag* tag = GetTag(contents)) {
    return tag;
  }
  auto tag = std::make_unique<SpaceTag>();
  SpaceTag* raw = tag.get();
  contents->SetUserData(kSpaceTagKey, std::move(tag));
  return raw;
}

std::set<ClairSpaceTabs*>& Instances() {
  static base::NoDestructor<std::set<ClairSpaceTabs*>> instances;
  return *instances;
}

// --- Snapshots (moved from clair_browser_bridge.mm) --------------------------

NSString* NSStringOrNil(const std::u16string& text) {
  return text.empty() ? nil : base::SysUTF16ToNSString(text);
}

// The camera, microphone, screen capture and shared indicators of `contents`.
ClairTabIndicators CaptureIndicatorsOf(content::WebContents* contents) {
  ClairTabIndicators indicators = ClairTabIndicatorsNone;
  scoped_refptr<MediaStreamCaptureIndicator> capture =
      MediaCaptureDevicesDispatcher::GetInstance()
          ->GetMediaStreamCaptureIndicator();
  if (capture) {
    if (capture->IsCapturingVideo(contents)) {
      indicators |= ClairTabIndicatorsCamera;
    }
    if (capture->IsCapturingAudio(contents)) {
      indicators |= ClairTabIndicatorsMicrophone;
    }
    if (capture->IsBeingMirrored(contents)) {
      indicators |= ClairTabIndicatorsShared;
    }
    if (capture->IsCapturingTab(contents) ||
        capture->IsCapturingWindow(contents) ||
        capture->IsCapturingDisplay(contents)) {
      indicators |= ClairTabIndicatorsScreenCapture;
    }
  }
  return indicators;
}

// Whether `contents` plays sound, or did about two seconds ago, muted or not.
bool IsAudible(content::WebContents* contents) {
  auto* audible = RecentlyAudibleHelper::FromWebContents(contents);
  return contents->IsCurrentlyAudible() ||
         (audible && audible->WasRecentlyAudible());
}

ClairSecurityLevel SecurityLevelOf(security_state::SecurityLevel level) {
  switch (level) {
    case security_state::SECURE:
      return ClairSecurityLevelSecure;
    case security_state::WARNING:
      return ClairSecurityLevelWarning;
    case security_state::DANGEROUS:
      return ClairSecurityLevelDangerous;
    default:
      return ClairSecurityLevelNone;
  }
}

// Whether the page's media session is one Chromium's own media controls would
// list, and whether it plays. A sound too short to control and a page without
// media have a session that isn't controllable or is inactive.
ClairMediaPlayback MediaPlaybackOf(content::WebContents* contents) {
  content::MediaSession* session = content::MediaSession::GetIfExists(contents);
  if (!session) {
    return ClairMediaPlaybackNone;
  }
  using Info = media_session::mojom::MediaSessionInfo;
  const media_session::mojom::MediaSessionInfoPtr info =
      session->GetMediaSessionInfoSync();
  if (!info || !info->is_controllable ||
      info->state == Info::SessionState::kInactive) {
    return ClairMediaPlaybackNone;
  }
  return info->playback_state ==
                 media_session::mojom::MediaPlaybackState::kPlaying
             ? ClairMediaPlaybackPlaying
             : ClairMediaPlaybackPaused;
}

// Whether the page plays anything. Chromium gives a video without sound, or
// muted since it began, no media session, and counts it among the playing
// videos. The last check is for a sound too short for a controllable session, or
// from no player.
bool IsPlayingMedia(content::WebContents* contents) {
  return contents->GetCurrentlyPlayingVideoCount() > 0 ||
         MediaPlaybackOf(contents) == ClairMediaPlaybackPlaying ||
         contents->IsCurrentlyAudible();
}

// The track actions the page registered handlers for.
ClairMediaActions MediaActionsOf(content::WebContents* contents) {
  ClairMediaActions actions = ClairMediaActionsNone;
  content::MediaSession* session = content::MediaSession::GetIfExists(contents);
  if (!session || MediaPlaybackOf(contents) == ClairMediaPlaybackNone) {
    return actions;
  }
  using Action = media_session::mojom::MediaSessionAction;
  for (Action action : session->GetMediaSessionActionsSync()) {
    if (action == Action::kPreviousTrack) {
      actions |= ClairMediaActionsPreviousTrack;
    } else if (action == Action::kNextTrack) {
      actions |= ClairMediaActionsNextTrack;
    }
  }
  return actions;
}

// Whether `contents` plays sound, uses the camera or the microphone, or is
// shared, so a closed folder keeps its row in view.
bool PlaysOrRecords(content::WebContents* contents) {
  return IsAudible(contents) ||
         (CaptureIndicatorsOf(contents) &
          (ClairTabIndicatorsCamera | ClairTabIndicatorsMicrophone |
           ClairTabIndicatorsShared)) != 0;
}

// Whether a window shows `tab`: as its active row, or as a still. A window its
// group ordered out counts, as its tab comes back with it.
bool IsShownInAWindow(const tabs::TabInterface* tab) {
  if (!tab) {
    return false;
  }
  for (ClairBrowserWindow* window : ClairBrowserWindow::All()) {
    tabs::TabInterface* still = window->still_tab().Get();
    if ((still && (still == tab || ClairSplits::PartnerOf(still) == tab)) ||
        (window == ClairBrowserWindow::HolderOf(tab) &&
         window->IsActiveRow(tab))) {
      return true;
    }
  }
  return false;
}

ClairTabIndicators IndicatorsOf(content::WebContents* contents) {
  ClairTabIndicators indicators = CaptureIndicatorsOf(contents);
  auto* settings = content_settings::PageSpecificContentSettings::GetForFrame(
      contents->GetPrimaryMainFrame());
  if (settings) {
    if (settings->IsContentAllowed(ContentSettingsType::GEOLOCATION)) {
      indicators |= ClairTabIndicatorsLocation;
    }
    for (ContentSettingsType type :
         {ContentSettingsType::GEOLOCATION, ContentSettingsType::NOTIFICATIONS,
          ContentSettingsType::MEDIASTREAM_CAMERA,
          ContentSettingsType::MEDIASTREAM_MIC}) {
      if (settings->IsContentBlocked(type)) {
        indicators |= ClairTabIndicatorsBlockedPermission;
      }
    }
  }
  return indicators;
}

}  // namespace

@interface ClairChromiumInfobar : NSObject <ClairInfobar>
- (instancetype)initWithInfobar:(infobars::InfoBar*)infobar
                       delegate:(ConfirmInfoBarDelegate*)delegate;
@end

@implementation ClairChromiumInfobar
@synthesize infobarID = _infobarID;
@synthesize message = _message;
@synthesize linkText = _linkText;
@synthesize okButtonLabel = _okButtonLabel;
@synthesize cancelButtonLabel = _cancelButtonLabel;
@synthesize icon = _icon;

- (instancetype)initWithInfobar:(infobars::InfoBar*)infobar
                       delegate:(ConfirmInfoBarDelegate*)delegate {
  if ((self = [super init])) {
    _infobarID = clair::InfobarIDOf(infobar);
    _message = base::SysUTF16ToNSString(delegate->GetMessageText());
    _linkText = NSStringOrNil(delegate->GetLinkText());
    const int buttons = delegate->GetButtons();
    if (buttons & ConfirmInfoBarDelegate::BUTTON_OK) {
      _okButtonLabel = base::SysUTF16ToNSString(
          delegate->GetButtonLabel(ConfirmInfoBarDelegate::BUTTON_OK));
    }
    if (buttons & ConfirmInfoBarDelegate::BUTTON_CANCEL) {
      _cancelButtonLabel = base::SysUTF16ToNSString(
          delegate->GetButtonLabel(ConfirmInfoBarDelegate::BUTTON_CANCEL));
    }
  }
  return self;
}
@end

@interface ClairChromiumTab : NSObject <ClairTab>
- (instancetype)initWithContents:(content::WebContents*)contents
                    peekParentID:(ClairTabID)peekParentID
                          peekID:(ClairTabID)peekID
                         spaceID:(NSString*)spaceID
                       browserID:(ClairBrowserID)browserID
                           pinID:(NSString*)pinID
                            look:(const clair::TabLook&)look
                  splitPartnerID:(ClairTabID)splitPartnerID
                   isLeadingPane:(BOOL)isLeadingPane
                      splitRatio:(double)splitRatio
                       splitName:(NSString*)splitName;
@end

@implementation ClairChromiumTab
@synthesize tabID = _tabID;
@synthesize title = _title;
@synthesize url = _url;
@synthesize urlText = _urlText;
@synthesize displayHost = _displayHost;
@synthesize isNewTabPage = _isNewTabPage;
@synthesize isNotSecure = _isNotSecure;
@synthesize securityLevel = _securityLevel;
@synthesize favicon = _favicon;
@synthesize isLoading = _isLoading;
@synthesize loadProgress = _loadProgress;
@synthesize canGoBack = _canGoBack;
@synthesize canGoForward = _canGoForward;
@synthesize isAudible = _isAudible;
@synthesize isMuted = _isMuted;
@synthesize mediaPlayback = _mediaPlayback;
@synthesize isPlayingMedia = _isPlayingMedia;
@synthesize mediaActions = _mediaActions;
@synthesize isCrashed = _isCrashed;
@synthesize canCaptureFullPage = _canCaptureFullPage;
@synthesize indicators = _indicators;
@synthesize infobars = _infobars;
@synthesize peekParentID = _peekParentID;
@synthesize peekID = _peekID;
@synthesize spaceID = _spaceID;
@synthesize browserID = _browserID;
@synthesize pinID = _pinID;
@synthesize name = _name;
@synthesize customIcon = _customIcon;
@synthesize splitPartnerID = _splitPartnerID;
@synthesize isLeadingPane = _isLeadingPane;
@synthesize splitRatio = _splitRatio;
@synthesize splitName = _splitName;

- (instancetype)initWithContents:(content::WebContents*)contents
                    peekParentID:(ClairTabID)peekParentID
                          peekID:(ClairTabID)peekID
                         spaceID:(NSString*)spaceID
                       browserID:(ClairBrowserID)browserID
                           pinID:(NSString*)pinID
                            look:(const clair::TabLook&)look
                  splitPartnerID:(ClairTabID)splitPartnerID
                   isLeadingPane:(BOOL)isLeadingPane
                      splitRatio:(double)splitRatio
                       splitName:(NSString*)splitName {
  if ((self = [super init])) {
    _splitPartnerID = splitPartnerID;
    _isLeadingPane = isLeadingPane;
    _splitRatio = splitRatio;
    _splitName = [splitName copy];
    _peekParentID = peekParentID;
    _peekID = peekID;
    _spaceID = [spaceID copy];
    _browserID = browserID;
    _pinID = [pinID copy];
    _name = look.name.empty() ? nil : base::SysUTF8ToNSString(look.name);
    _customIcon =
        look.icon.empty() ? nil : base::SysUTF8ToNSString(look.icon);
    const GURL& url = contents->GetVisibleURL();
    _tabID = clair::TabIDOf(contents);
    _url = url.is_valid() ? net::NSURLWithGURL(url) : nil;
    _urlText = base::SysUTF16ToNSString(url_formatter::FormatUrl(
        url, url_formatter::kFormatUrlOmitNothing, base::UnescapeRule::NORMAL,
        nullptr, nullptr, nullptr));
    _displayHost = url.has_host() ? base::SysUTF16ToNSString(
                                        url_formatter::IDNToUnicode(url.host()))
                                  : nil;
    _isNewTabPage = clair::IsNewTabPageURL(url);
    const security_state::SecurityLevel security_level =
        chrome_security_state::GetSecurityLevel(contents);
    _isNotSecure = security_level == security_state::WARNING ||
                   security_level == security_state::DANGEROUS;
    _securityLevel = SecurityLevelOf(security_level);
    std::u16string title = contents->GetTitle();
    _title = base::SysUTF16ToNSString(title.empty() ? url_formatter::FormatUrl(url)
                                                    : title);
    if (auto* favicons =
            favicon::ContentFaviconDriver::FromWebContents(contents);
        favicons && favicons->FaviconIsValid()) {
      gfx::Image image = favicons->GetFavicon();
      _favicon = image.IsEmpty() ? nil : image.ToNSImage();
    }
    // Chromium's toolbar and tab strip state: a frame loading on its own or a
    // same-document navigation doesn't show stop.
    _isLoading = contents->IsLoading() && contents->ShouldShowLoadingUI();
    _loadProgress = contents->GetLoadProgress();
    _canGoBack = contents->GetController().CanGoBack();
    _canGoForward = contents->GetController().CanGoForward();
    _isAudible = IsAudible(contents);
    _isMuted = contents->IsAudioMuted();
    _mediaPlayback = MediaPlaybackOf(contents);
    _isPlayingMedia = IsPlayingMedia(contents);
    _mediaActions = MediaActionsOf(contents);
    _isCrashed = contents->IsCrashed();
    _canCaptureFullPage =
        !_isNewTabPage && clair::PageCapture::CanCapture(contents);
    _indicators = IndicatorsOf(contents);
    NSMutableArray<id<ClairInfobar>>* infobars = [NSMutableArray array];
    if (auto* manager =
            infobars::ContentInfoBarManager::FromWebContents(contents)) {
      for (infobars::InfoBar* infobar : manager->infobars()) {
        if (ConfirmInfoBarDelegate* delegate =
                infobar->delegate()->AsConfirmInfoBarDelegate()) {
          [infobars addObject:[[ClairChromiumInfobar alloc]
                                  initWithInfobar:infobar
                                         delegate:delegate]];
        }
      }
    }
    _infobars = [infobars copy];
  }
  return self;
}
@end

@interface ClairChromiumPin : NSObject <ClairPin>
- (instancetype)initWithPin:(const clair::Pin&)pin
                       tabs:(NSArray<id<ClairTab>>*)tabs
              isAtPinnedURL:(BOOL)isAtPinnedURL
                   isListed:(BOOL)isListed;
@end

@implementation ClairChromiumPin
@synthesize pinID = _pinID;
@synthesize isFavorite = _isFavorite;
@synthesize spaceID = _spaceID;
@synthesize folderID = _folderID;
@synthesize profileID = _profileID;
@synthesize url = _url;
@synthesize title = _title;
@synthesize name = _name;
@synthesize customIcon = _customIcon;
@synthesize icon = _icon;
@synthesize tabID = _tabID;
@synthesize tabs = _tabs;
@synthesize isAtPinnedURL = _isAtPinnedURL;
@synthesize isListed = _isListed;
@synthesize pinnedSplitID = _pinnedSplitID;

- (instancetype)initWithPin:(const clair::Pin&)pin
                       tabs:(NSArray<id<ClairTab>>*)tabs
              isAtPinnedURL:(BOOL)isAtPinnedURL
                   isListed:(BOOL)isListed {
  if ((self = [super init])) {
    clair::ClairPinStore* store = clair::ClairPinStore::Get();
    _pinID = base::SysUTF8ToNSString(pin.id);
    _isFavorite = pin.container.is_favorites();
    _spaceID = _isFavorite ? nil : base::SysUTF8ToNSString(pin.container.space);
    _folderID = pin.container.is_folder()
                    ? base::SysUTF8ToNSString(pin.container.folder)
                    : nil;
    _profileID = base::SysUTF8ToNSString(store->ProfileOf(pin));
    _url = net::NSURLWithGURL(pin.url) ?: [NSURL URLWithString:@"about:blank"];
    _title = base::SysUTF8ToNSString(pin.title);
    if (_title.length == 0) {
      _title = base::SysUTF16ToNSString(url_formatter::FormatUrl(pin.url));
    }
    _name =
        pin.look.name.empty() ? nil : base::SysUTF8ToNSString(pin.look.name);
    _customIcon =
        pin.look.icon.empty() ? nil : base::SysUTF8ToNSString(pin.look.icon);
    _icon = store->IconOf(pin.id);
    _tabs = [tabs copy] ?: @[];
    _tabID = _tabs.count ? _tabs.firstObject.tabID : ClairTabIDNone;
    _isAtPinnedURL = isAtPinnedURL;
    _isListed = isListed;
    _pinnedSplitID = pin.split.empty() ? nil : base::SysUTF8ToNSString(pin.split);
  }
  return self;
}
@end

@interface ClairChromiumFolder : NSObject <ClairFolder>
- (instancetype)initWithFolder:(const clair::Folder&)folder
                         items:(NSArray<id<ClairPinnedItem>>*)items;
@end

@implementation ClairChromiumFolder
@synthesize folderID = _folderID;
@synthesize spaceID = _spaceID;
@synthesize parentFolderID = _parentFolderID;
@synthesize name = _name;
@synthesize isOpen = _isOpen;
@synthesize items = _items;

- (instancetype)initWithFolder:(const clair::Folder&)folder
                         items:(NSArray<id<ClairPinnedItem>>*)items {
  if ((self = [super init])) {
    _folderID = base::SysUTF8ToNSString(folder.id);
    _spaceID = base::SysUTF8ToNSString(folder.container.space);
    _parentFolderID = folder.container.is_folder()
                          ? base::SysUTF8ToNSString(folder.container.folder)
                          : nil;
    _name = base::SysUTF8ToNSString(folder.name);
    _isOpen = clair::ClairPinStore::Get()->IsOpen(folder.id);
    _items = [items copy] ?: @[];
  }
  return self;
}
@end

@interface ClairChromiumPinnedSplit : NSObject <ClairPinnedSplit>
- (instancetype)initWithSplit:(const clair::PinnedSplit&)split
                         pins:(NSArray<id<ClairPin>>*)pins;
@end

@implementation ClairChromiumPinnedSplit
@synthesize pinnedSplitID = _pinnedSplitID;
@synthesize isFavorite = _isFavorite;
@synthesize spaceID = _spaceID;
@synthesize folderID = _folderID;
@synthesize profileID = _profileID;
@synthesize pins = _pins;
@synthesize ratio = _ratio;
@synthesize name = _name;

- (instancetype)initWithSplit:(const clair::PinnedSplit&)split
                         pins:(NSArray<id<ClairPin>>*)pins {
  if ((self = [super init])) {
    _pinnedSplitID = base::SysUTF8ToNSString(split.id);
    _isFavorite = split.container.is_favorites();
    _spaceID =
        _isFavorite ? nil : base::SysUTF8ToNSString(split.container.space);
    _folderID = split.container.is_folder()
                    ? base::SysUTF8ToNSString(split.container.folder)
                    : nil;
    _profileID = base::SysUTF8ToNSString(
        _isFavorite ? split.container.profile
                    : clair::ClairSpaceStore::Get()->ProfileOf(
                          split.container.space));
    _pins = [pins copy] ?: @[];
    _ratio = split.ratio;
    _name = split.name.empty() ? nil : base::SysUTF8ToNSString(split.name);
  }
  return self;
}
@end

@interface ClairChromiumPinnedItem : NSObject <ClairPinnedItem>
- (instancetype)initWithPin:(id<ClairPin>)pin
                      split:(id<ClairPinnedSplit>)split
                     folder:(id<ClairFolder>)folder;
@end

@implementation ClairChromiumPinnedItem
@synthesize pin = _pin;
@synthesize split = _split;
@synthesize folder = _folder;

- (instancetype)initWithPin:(id<ClairPin>)pin
                      split:(id<ClairPinnedSplit>)split
                     folder:(id<ClairFolder>)folder {
  if ((self = [super init])) {
    _pin = pin;
    _split = split;
    _folder = folder;
  }
  return self;
}
@end

@interface ClairChromiumSpace : NSObject <ClairSpace>
- (instancetype)initWithSpace:(const clair::Space&)space;
@end

@implementation ClairChromiumSpace
@synthesize spaceID = _spaceID;
@synthesize name = _name;
@synthesize icon = _icon;
@synthesize profileID = _profileID;

- (instancetype)initWithSpace:(const clair::Space&)space {
  if ((self = [super init])) {
    _spaceID = base::SysUTF8ToNSString(space.id);
    _name = base::SysUTF8ToNSString(space.name);
    _icon = space.icon.empty() ? nil : base::SysUTF8ToNSString(space.icon);
    _profileID = base::SysUTF8ToNSString(space.profile);
  }
  return self;
}
@end

// --- Observation ---------------------------------------------------------------

// Tells the lists when a tab's load progress or security state changes, so it
// rides the tab's coalesced push, when a bound tab's title, icon or URL
// changes, when its media session's state or actions change, and when a player
// in it starts or stops.
class ClairSpaceTabs::ProgressObserver
    : public content::WebContentsObserver,
      public favicon::FaviconDriverObserver,
      public media_session::mojom::MediaSessionObserver {
 public:
  ProgressObserver(ClairSpaceTabs* owner, content::WebContents* contents)
      : content::WebContentsObserver(contents), owner_(owner) {
    if (auto* favicons =
            favicon::ContentFaviconDriver::FromWebContents(contents)) {
      favicon_observation_.Observe(favicons);
    }
    // Every tab has a session, which stays inactive until its page plays.
    content::MediaSession::Get(contents)->AddObserver(
        media_session_receiver_.BindNewPipeAndPassRemote());
  }

  // media_session::mojom::MediaSessionObserver: the snapshot reads the
  // session itself, so these only say that it changed.
  void MediaSessionInfoChanged(
      media_session::mojom::MediaSessionInfoPtr info) override {
    owner_->TabChanged(web_contents());
  }
  void MediaSessionActionsChanged(
      const std::vector<media_session::mojom::MediaSessionAction>& actions)
      override {
    owner_->TabChanged(web_contents());
  }
  void MediaSessionMetadataChanged(
      const std::optional<media_session::MediaMetadata>& metadata) override {}
  void MediaSessionImagesChanged(
      const base::flat_map<media_session::mojom::MediaSessionImageType,
                           std::vector<media_session::MediaImage>>& images)
      override {}
  void MediaSessionPositionChanged(
      const std::optional<media_session::MediaPosition>& position) override {}

  // content::WebContentsObserver:
  void LoadProgressChanged(double progress) override {
    owner_->TabChanged(web_contents());
  }
  void DidGetUserInteraction(const blink::WebInputEvent& event) override {
    // Scrolling isn't an attempt to play.
    if (event.GetType() != blink::WebInputEvent::Type::kGestureScrollBegin) {
      web_contents()->SetUserData(kInteractionKey,
                                  std::make_unique<InteractionMark>());
    }
  }
  void PrimaryPageChanged(content::Page& page) override {
    web_contents()->RemoveUserData(kInteractionKey);
  }
  // A video without sound changes no media session.
  void MediaStartedPlaying(const MediaPlayerInfo& info,
                           const content::MediaPlayerId& id) override {
    owner_->TabChanged(web_contents());
  }
  void MediaStoppedPlaying(const MediaPlayerInfo& info,
                           const content::MediaPlayerId& id,
                           MediaStoppedReason reason) override {
    owner_->TabChanged(web_contents());
  }
  void DidStartNavigation(content::NavigationHandle* handle) override {
    // Its own page, by the address the user would see: chrome://newtab loads
    // from another.
    if (!handle->IsInPrimaryMainFrame() || handle->IsSameDocument() ||
        !IsPlaceholder(web_contents())) {
      return;
    }
    content::NavigationEntry* entry = handle->GetNavigationEntry();
    if (clair::IsNewTabPageURL(entry ? entry->GetVirtualURL()
                                     : handle->GetURL())) {
      return;
    }
    if (ClairBrowserWindow* window =
            ClairBrowserWindow::FromWebContents(web_contents())) {
      window->PlaceholderNavigates(web_contents());
    }
  }
  void TitleWasSet(content::NavigationEntry* entry) override {
    owner_->BoundTabUpdated(web_contents());
  }
  void DidFinishNavigation(content::NavigationHandle* handle) override {
    if (handle->IsInPrimaryMainFrame() && handle->HasCommitted()) {
      owner_->BoundTabUpdated(web_contents());
    }
  }
  void WebContentsDestroyed() override {
    favicon_observation_.Reset();
    media_session_receiver_.reset();
  }
  // A page stops being shown or playing sound.
  void OnVisibilityChanged(content::Visibility visibility) override {
    if (visibility == content::Visibility::HIDDEN) {
      owner_->MarkInUse(web_contents());
    }
  }
  void OnAudioStateChanged(bool audible) override {
    if (!audible) {
      owner_->MarkInUse(web_contents());
    }
  }

  // favicon::FaviconDriverObserver:
  void OnFaviconUpdated(favicon::FaviconDriver* favicon_driver,
                        NotificationIconType notification_icon_type,
                        const GURL& icon_url,
                        bool icon_url_changed,
                        const gfx::Image& image) override {
    if (notification_icon_type == NON_TOUCH_16_DIP && !image.IsEmpty()) {
      owner_->BoundFaviconUpdated(web_contents(), image.ToNSImage());
    }
  }
  // Mixed content can be found after a load has finished.
  void DidChangeVisibleSecurityState() override {
    owner_->TabChanged(web_contents());
  }
  // The page answered a close, before Chromium acts on the answer.
  void BeforeUnloadFired(bool proceed) override {
    if (ClairBrowserWindow* window =
            ClairBrowserWindow::FromWebContents(web_contents())) {
      window->BeforeUnloadFired(web_contents(), proceed);
    }
  }

 private:
  const raw_ptr<ClairSpaceTabs> owner_;
  base::ScopedObservation<favicon::FaviconDriver,
                          favicon::FaviconDriverObserver>
      favicon_observation_{this};
  mojo::Receiver<media_session::mojom::MediaSessionObserver>
      media_session_receiver_{this};
};

// --- ClairSpaceTabs ------------------------------------------------------------

// static
ClairSpaceTabs* ClairSpaceTabs::ForProfile(Profile* profile) {
  if (!profile) {
    return nullptr;
  }
  if (auto* existing =
          static_cast<ClairSpaceTabs*>(profile->GetUserData(kSpaceTabsKey))) {
    return existing;
  }
  auto owned = std::make_unique<ClairSpaceTabs>(profile);
  ClairSpaceTabs* raw = owned.get();
  profile->SetUserData(kSpaceTabsKey, std::move(owned));
  return raw;
}

// static
ClairSpaceTabs* ClairSpaceTabs::ForWebContents(content::WebContents* contents) {
  if (!contents) {
    return nullptr;
  }
  return static_cast<ClairSpaceTabs*>(
      contents->GetBrowserContext()->GetUserData(kSpaceTabsKey));
}

// static
std::vector<ClairSpaceTabs*> ClairSpaceTabs::All() {
  return std::vector<ClairSpaceTabs*>(Instances().begin(), Instances().end());
}

namespace clair {
namespace {
void FlushPins();
}  // namespace
}  // namespace clair

// static
void ClairSpaceTabs::FlushAll() {
  for (ClairSpaceTabs* tabs : All()) {
    tabs->Flush();
  }
  clair::FlushPins();
}

// static
void ClairSpaceTabs::SetRestoredTag(content::WebContents* contents,
                                    const std::string& space,
                                    std::optional<int> rank) {
  if (!contents || space.empty()) {
    return;
  }
  SpaceTag* tag = EnsureTag(contents);
  tag->space = space;
  tag->rank = rank;
}

// static
void ClairSpaceTabs::SetRestoredWindowTag(content::WebContents* contents,
                                          const std::string& group) {
  if (contents && !group.empty()) {
    EnsureTag(contents)->window = group;
  }
}

// static
base::Time ClairSpaceTabs::LastUsed(content::WebContents* contents) {
  SpaceTag* tag = GetTag(contents);
  return tag ? tag->last_used : base::Time();
}

// static
void ClairSpaceTabs::SetRestoredLastUsed(content::WebContents* contents,
                                         base::Time time) {
  if (contents && !time.is_null()) {
    SpaceTag* tag = EnsureTag(contents);
    tag->last_used = time;
    tag->written_last_used = time;
  }
}

void ClairSpaceTabs::MarkInUse(content::WebContents* contents) {
  if (!contents || IsPlaceholder(contents)) {
    return;
  }
  SetLastUsed(contents, base::Time::Now());
}

void ClairSpaceTabs::SetLastUsed(content::WebContents* contents,
                                 base::Time time) {
  SpaceTag* tag = EnsureTag(contents);
  tag->last_used = time;
  tabs::TabInterface* tab = tabs::TabInterface::MaybeGetFromContents(contents);
  BrowserWindowInterface* browser =
      tab ? tab->GetBrowserWindowInterface() : nullptr;
  SessionService* service =
      is_regular() ? SessionServiceFactory::GetForProfileIfExisting(profile_)
                   : nullptr;
  if (!service || !browser) {
    return;
  }
  const SessionID window_id = browser->GetSessionID();
  const SessionID tab_id = sessions::SessionTabHelper::IdForTab(contents);
  if (!window_id.is_valid() || !tab_id.is_valid()) {
    return;
  }
  service->AddTabExtraData(
      window_id, tab_id, clair::kLastUsedSessionKey,
      base::NumberToString(
          tag->last_used.ToDeltaSinceWindowsEpoch().InMicroseconds()));
  tag->written_last_used = tag->last_used;
}

// static
std::string ClairSpaceTabs::WindowTag(content::WebContents* contents) {
  SpaceTag* tag = GetTag(contents);
  return tag ? tag->window : std::string();
}

// static
void ClairSpaceTabs::SetRestoredPinTag(content::WebContents* contents,
                                       const std::string& pin,
                                       const clair::TabLook& look) {
  if (!contents) {
    return;
  }
  SpaceTag* tag = EnsureTag(contents);
  tag->pin = pin;
  tag->look = look;
  tag->written_pin = pin;
  tag->written_look = look;
}

// static
void ClairSpaceTabs::SetRestoredSplitName(content::WebContents* contents,
                                          const std::string& name) {
  if (!contents) {
    return;
  }
  SpaceTag* tag = EnsureTag(contents);
  tag->split_name = name;
  tag->written_split_name = name;
}

// static
void ClairSpaceTabs::SetRecordTag(content::WebContents* contents,
                                  const std::string& id,
                                  const std::string& order) {
  if (contents) {
    SpaceTag* tag = EnsureTag(contents);
    tag->record_id = id;
    tag->record_order = order;
  }
}

// static
std::string ClairSpaceTabs::RecordIDOf(content::WebContents* contents) {
  SpaceTag* tag = GetTag(contents);
  return tag ? tag->record_id : std::string();
}

// static
void ClairSpaceTabs::MoveRecordTag(content::WebContents* from,
                                   content::WebContents* to) {
  SpaceTag* tag = GetTag(from);
  if (!tag || !to) {
    return;
  }
  SetRecordTag(to, std::exchange(tag->record_id, std::string()),
               std::exchange(tag->record_order, std::string()));
}

// static
void ClairSpaceTabs::SetPendingPin(content::WebContents* contents,
                                   const std::string& pin) {
  if (!contents) {
    return;
  }
  SpaceTag* tag = EnsureTag(contents);
  tag->pin = pin;
  // A pinned tab's window shows its Space once it's active, which may be before
  // the lists hear of it.
  const clair::Pin* record = clair::ClairPinStore::Get()->Find(pin);
  if (record && !record->container.is_favorites()) {
    tag->space = record->container.space;
  }
}

// static
std::map<std::string, std::string> ClairSpaceTabs::SessionTags(
    content::WebContents* contents) {
  std::map<std::string, std::string> tags;
  SpaceTag* tag = GetTag(contents);
  ClairSpaceTabs* lists = ForWebContents(contents);
  tabs::TabInterface* tab = tabs::TabInterface::MaybeGetFromContents(contents);
  if (!tag || !lists || !lists->is_regular()) {
    return tags;
  }
  // A bound tab carries its pin, and a favorite's tab may have no Space.
  const std::string pin = lists->SessionPinOf(tab);
  if (tag->space.empty() && pin.empty()) {
    return tags;
  }
  if (!tag->space.empty()) {
    int rank = pin.empty() ? tag->written_rank : -1;
    if (auto list = lists->lists_.find(tag->space);
        tab && list != lists->lists_.end()) {
      auto it = std::ranges::find(list->second, tab->GetHandle());
      if (it != list->second.end()) {
        rank = static_cast<int>(it - list->second.begin());
      }
    }
    tags[clair::kSpaceSessionKey] = tag->space;
    if (rank >= 0) {
      tags[clair::kOrderSessionKey] = base::NumberToString(rank);
    }
  }
  if (std::string group = GroupOf(contents); !group.empty()) {
    tags[clair::kWindowSessionKey] = group;
  }
  if (!pin.empty()) {
    tags[clair::kPinSessionKey] = pin;
  }
  const clair::TabLook look = lists->LookOf(tab);
  if (!look.name.empty()) {
    tags[clair::kNameSessionKey] = look.name;
  }
  if (!look.icon.empty()) {
    tags[clair::kIconSessionKey] = look.icon;
  }
  // (split-view spec, "Naming a split")
  if (!tag->split_name.empty()) {
    tags[clair::kSplitNameSessionKey] = tag->split_name;
  }
  if (!tag->record_id.empty()) {
    tags[clair::kRecordSessionKey] = tag->record_id;
    tags[clair::kRecordOrderSessionKey] = tag->record_order;
  }
  if (!tag->last_used.is_null()) {
    tags[clair::kLastUsedSessionKey] = base::NumberToString(
        tag->last_used.ToDeltaSinceWindowsEpoch().InMicroseconds());
  }
  // A pin's or favorite's tab the last window's close unloads keeps its mark
  // through a rebuild. Only a tab bound to its pin now: one that kept a removed
  // pin's ID for Restore Last Closed Tab is a Today tab.
  if (tab && !lists->PinOf(tab).empty()) {
    ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab);
    ClairWindowGroup* group = holder ? ClairWindowGroup::Of(holder) : nullptr;
    if (group && group->IsLastWindowCloseCommitted()) {
      tags[clair::kUnloadSessionKey] = "1";
    }
  }
  return tags;
}

// static
void ClairSpaceTabs::MarkPlaceholder(content::WebContents* contents) {
  if (contents && !IsPlaceholder(contents)) {
    contents->SetUserData(kPlaceholderKey, std::make_unique<PlaceholderMark>());
  }
}

// static
bool ClairSpaceTabs::IsPlaceholder(content::WebContents* contents) {
  return contents && contents->GetUserData(kPlaceholderKey);
}

// static
bool ClairSpaceTabs::HadRecentInteraction(content::WebContents* contents) {
  auto* mark =
      static_cast<InteractionMark*>(contents->GetUserData(kInteractionKey));
  return mark && base::TimeTicks::Now() - mark->time < base::Seconds(5);
}

// static
bool ClairSpaceTabs::HasPlace(content::WebContents* contents) {
  SpaceTag* tag = GetTag(contents);
  return tag && (!tag->space.empty() || !tag->pin.empty());
}

// static
void ClairSpaceTabs::MarkOpenedFromLink(content::WebContents* contents,
                                       tabs::TabInterface* opener,
                                       bool in_background) {
  if (contents) {
    contents->SetUserData(
        kOpenedFromLinkKey,
        std::make_unique<OpenedFromLinkMark>(
            opener ? opener->GetHandle() : tabs::TabHandle(), in_background));
  }
}

namespace {

constexpr char kBlankSpacePrefix[] = "window-";

}  // namespace

// static
std::string ClairSpaceTabs::NewBlankSpace() {
  return kBlankSpacePrefix +
         base::Uuid::GenerateRandomV4().AsLowercaseString();
}

// static
bool ClairSpaceTabs::IsBlankSpace(std::string_view space) {
  return space.starts_with(kBlankSpacePrefix);
}

ClairSpaceTabs::ClairSpaceTabs(Profile* profile) : profile_(profile) {
  if (profile->IsOffTheRecord()) {
    static int next_private_space = 1;
    private_space_ =
        "private-" + base::NumberToString(next_private_space++);
  }
  Instances().insert(this);
  clair::ClairPinStore::Get()->AddObserver(this);
  if (!profile->IsOffTheRecord()) {
    session_restored_subscription_ =
        SessionRestore::RegisterOnSessionRestoredCallback(base::BindRepeating(
            &ClairSpaceTabs::SessionRestored, base::Unretained(this)));
  }
}

ClairSpaceTabs::~ClairSpaceTabs() {
  clair::ClairPinStore::Get()->RemoveObserver(this);
  Instances().erase(this);
  infobar_observations_.RemoveAllObservations();
  progress_observers_.clear();
  for (ClairBrowserWindow* window : windows_) {
    if (window->browser()) {
      window->browser()->tab_strip_model()->RemoveObserver(this);
    }
  }
}

void ClairSpaceTabs::AddBrowser(ClairBrowserWindow* window) {
  if (!window || std::ranges::find(windows_, window) != windows_.end()) {
    return;
  }
  windows_.push_back(window);
  TabStripModel* strip = window->browser()->tab_strip_model();
  strip->AddObserver(this);
  for (int i = 0; i < strip->count(); ++i) {
    Watch(strip->GetWebContentsAt(i));
    Insert(strip, strip->GetTabAtIndex(i), i);
  }
}

void ClairSpaceTabs::RemoveBrowser(ClairBrowserWindow* window) {
  auto it = std::ranges::find(windows_, window);
  if (it == windows_.end()) {
    return;
  }
  windows_.erase(it);
  TabStripModel* strip =
      window->browser() ? window->browser()->tab_strip_model() : nullptr;
  if (!strip) {
    return;
  }
  strip->RemoveObserver(this);
  for (int i = 0; i < strip->count(); ++i) {
    Unwatch(strip->GetWebContentsAt(i));
    Remove(strip->GetTabAtIndex(i));
  }
  // A blank window's list goes with it.
  if (window->is_blank()) {
    lists_.erase(window->shown_space());
  }
}

ClairBrowserWindow* ClairSpaceTabs::WindowFor(const TabStripModel* model) const {
  for (ClairBrowserWindow* window : windows_) {
    if (window->browser() && window->browser()->tab_strip_model() == model) {
      return window;
    }
  }
  return nullptr;
}

namespace {

// The tab `peek` is a Peek of, in its window, or null.
tabs::TabInterface* PeekParentOf(const tabs::TabInterface* peek) {
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(peek);
  return holder && holder->peeks() ? holder->peeks()->ParentOf(peek) : nullptr;
}

// Whether `a` and `b` are in one row: the same tab, or a split's two panes.
bool SameRow(const tabs::TabInterface* a, const tabs::TabInterface* b) {
  return a && b && (a == b || ClairSplits::PartnerOf(a) == b);
}

// Whether the row of `tab` was opened in the background from the row of
// `opener`, or from a row that was, however many times removed. Each step
// follows the openers of both panes of a split, since a split is one row.
bool OpenedFrom(const tabs::TabInterface* tab,
                const tabs::TabInterface* opener) {
  std::vector<const tabs::TabInterface*> pending{tab};
  std::set<const tabs::TabInterface*> seen;
  // A chain of openers can't loop, but the bound keeps a mistake from
  // hanging.
  while (!pending.empty() && seen.size() < 1000) {
    const tabs::TabInterface* row = pending.back();
    pending.pop_back();
    const tabs::TabInterface* panes[] = {row, ClairSplits::PartnerOf(row)};
    for (const tabs::TabInterface* pane : panes) {
      if (!pane || !seen.insert(pane).second) {
        continue;
      }
      SpaceTag* tag = GetTag(pane->GetContents());
      const tabs::TabInterface* parent = tag ? tag->opener.Get() : nullptr;
      if (!parent) {
        continue;
      }
      if (SameRow(parent, opener)) {
        return true;
      }
      pending.push_back(parent);
    }
  }
  return false;
}

// The tab whose row `tab` is in: a Peek's parent stands for its Peek, which
// opens links for it.
tabs::TabInterface* RowTabOf(tabs::TabInterface* tab) {
  tabs::TabInterface* parent = PeekParentOf(tab);
  return parent ? parent : tab;
}

// Whether the row holding `tab`, with its Peek and its split partner, is
// the row of `opener`, a row tab, or one opened from it.
bool InFamilyOf(tabs::TabInterface* tab, tabs::TabInterface* opener) {
  tabs::TabInterface* pane = RowTabOf(tab);
  return SameRow(pane, opener) || OpenedFrom(pane, opener);
}

// Where the row of `opener`, a row tab, starts in `list`: where either pane
// is listed, as a pinned split's page whose partner a Today tab replaced is
// only through that partner. Nothing when neither is, as for a pinned tab or
// a favorite.
std::optional<size_t> RowIndex(const std::vector<tabs::TabHandle>& list,
                               tabs::TabInterface* opener) {
  if (!opener) {
    return std::nullopt;
  }
  for (const tabs::TabInterface* pane :
       {static_cast<const tabs::TabInterface*>(opener),
        static_cast<const tabs::TabInterface*>(
            ClairSplits::PartnerOf(opener))}) {
    if (!pane) {
      continue;
    }
    auto it = std::ranges::find(list, pane->GetHandle());
    if (it != list.end()) {
      return static_cast<size_t>(it - list.begin());
    }
  }
  return std::nullopt;
}

// Where a link opened in a new foreground tab from `opener`, a row tab,
// joins `list`: directly after the opener's row, its Peek and split
// included, or at the top of the list when the row isn't in it.
size_t PlaceAfterRow(const std::vector<tabs::TabHandle>& list,
                     tabs::TabInterface* opener) {
  std::optional<size_t> row = RowIndex(list, opener);
  if (!row) {
    return 0;
  }
  size_t at = *row;
  while (at < list.size()) {
    tabs::TabInterface* tab = list[at].Get();
    if (!tab || !SameRow(RowTabOf(tab), opener)) {
      break;
    }
    ++at;
  }
  return at;
}

// Where a link opened in the background from `opener`, a row tab, joins
// `list`: after the opener's row and every row after it that was opened from
// it. With the row not listed (RowIndex), the walk starts at the top of the
// list.
size_t PlaceAfterFamily(const std::vector<tabs::TabHandle>& list,
                        tabs::TabInterface* opener) {
  if (!opener) {
    return 0;
  }
  size_t at = RowIndex(list, opener).value_or(0);
  while (at < list.size()) {
    tabs::TabInterface* tab = list[at].Get();
    if (!tab || !InFamilyOf(tab, opener)) {
      break;
    }
    ++at;
  }
  return at;
}

}  // namespace

std::string ClairSpaceTabs::SpaceOf(const tabs::TabInterface* tab) const {
  if (!tab) {
    return std::string();
  }
  const tabs::TabHandle handle = tab->GetHandle();
  for (const auto& [space, list] : lists_) {
    if (std::ranges::find(list, handle) != list.end()) {
      return space;
    }
  }
  // A pinned tab's is its pin's, and a favorite's tab has none. A bound tab's
  // Peek follows it.
  const tabs::TabInterface* bound = tab;
  std::string pin = PinOf(tab);
  if (pin.empty()) {
    bound = PeekParentOf(tab);
    pin = bound ? PinOf(bound) : std::string();
  }
  const clair::Pin* record =
      pin.empty() ? nullptr : clair::ClairPinStore::Get()->Find(pin);
  return record ? record->container.space : std::string();
}

bool ClairSpaceTabs::IsListed(const tabs::TabInterface* tab) const {
  if (!tab) {
    return false;
  }
  if (!SpaceOf(tab).empty() || !PinOf(tab).empty()) {
    return true;
  }
  const tabs::TabInterface* parent = PeekParentOf(tab);
  return parent && !PinOf(parent).empty();
}

std::string ClairSpaceTabs::PinOf(const tabs::TabInterface* tab) const {
  SpaceTag* tag = tab ? GetTag(tab->GetContents()) : nullptr;
  if (!tag || tag->pin.empty()) {
    return std::string();
  }
  auto found = bound_.find(tag->pin);
  return found != bound_.end() && found->second == tab->GetHandle()
             ? tag->pin
             : std::string();
}

std::string ClairSpaceTabs::SessionPinOf(const tabs::TabInterface* tab) const {
  std::string pin = PinOf(tab);
  if (!pin.empty()) {
    return pin;
  }
  // A tab closing as its pin stays, or after Remove Pin while the pin can
  // come back, keeps it for Reopen Closed Tab.
  SpaceTag* tag = tab ? GetTag(tab->GetContents()) : nullptr;
  if (!tag || tag->pin.empty()) {
    return std::string();
  }
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  return store->WasRemoved(tag->pin) ||
                 (store->Find(tag->pin) && !clair::BoundTabOf(tag->pin))
             ? tag->pin
             : std::string();
}

tabs::TabInterface* ClairSpaceTabs::BoundTab(std::string_view pin) const {
  auto found = bound_.find(std::string(pin));
  return found == bound_.end() ? nullptr : found->second.Get();
}

bool ClairSpaceTabs::IsFavoriteTab(const tabs::TabInterface* tab) const {
  const std::string pin = PinOf(tab);
  const clair::Pin* record =
      pin.empty() ? nullptr : clair::ClairPinStore::Get()->Find(pin);
  return record && record->container.is_favorites();
}

std::vector<tabs::TabInterface*> ClairSpaceTabs::PinnedTabsIn(
    const std::string& space) const {
  std::vector<tabs::TabInterface*> result;
  // Its folders' too, in the sidebar's order.
  for (const clair::Pin* pin : clair::ClairPinStore::Get()->AllPinsIn(space)) {
    if (tabs::TabInterface* tab = BoundTab(pin->id)) {
      result.push_back(tab);
    }
  }
  return result;
}

std::vector<tabs::TabInterface*> ClairSpaceTabs::FavoriteTabs() const {
  std::vector<tabs::TabInterface*> result;
  if (!is_regular()) {
    return result;
  }
  for (const clair::Pin* pin :
       clair::ClairPinStore::Get()->PinsIn(clair::PinContainer::OfProfile(
           clair::ClairProfiles::IDOf(profile_)))) {
    if (tabs::TabInterface* tab = BoundTab(pin->id)) {
      result.push_back(tab);
    }
  }
  return result;
}

clair::TabLook ClairSpaceTabs::LookOf(const tabs::TabInterface* tab) const {
  const std::string pin = PinOf(tab);
  if (!pin.empty()) {
    const clair::Pin* record = clair::ClairPinStore::Get()->Find(pin);
    return record ? record->look : clair::TabLook();
  }
  SpaceTag* tag = tab ? GetTag(tab->GetContents()) : nullptr;
  return tag ? tag->look : clair::TabLook();
}

std::string ClairSpaceTabs::NameOf(const tabs::TabInterface* tab) const {
  return LookOf(tab).name;
}

void ClairSpaceTabs::SetName(tabs::TabInterface* tab, const std::string& name) {
  if (!tab || !is_regular()) {
    return;
  }
  std::string cleaned(base::TrimWhitespaceASCII(name, base::TRIM_ALL));
  std::string cut;
  base::TruncateUTF8ToByteSize(cleaned, clair::ClairPinStore::kMaxNameLength,
                               &cut);
  const std::string pin = PinOf(tab);
  if (!pin.empty()) {
    clair::ClairPinStore::Get()->SetName(pin, cut);
    return;
  }
  SpaceTag* tag = EnsureTag(tab->GetContents());
  if (tag->look.name == cut) {
    return;
  }
  tag->look.name = cut;
  TabChanged(tab->GetContents());
  // Its session tags are written with its list.
  ListChanged(SpaceOf(tab));
}

void ClairSpaceTabs::SetIcon(tabs::TabInterface* tab, const std::string& icon) {
  if (!tab || !is_regular()) {
    return;
  }
  const std::string pin = PinOf(tab);
  if (!pin.empty()) {
    clair::ClairPinStore::Get()->SetCustomIcon(pin, icon);
    return;
  }
  SpaceTag* tag = EnsureTag(tab->GetContents());
  std::string cleaned = clair::ClairSpaceStore::CleanIcon(icon);
  if (tag->look.icon == cleaned) {
    return;
  }
  tag->look.icon = std::move(cleaned);
  TabChanged(tab->GetContents());
  // Its session tags are written with its list.
  ListChanged(SpaceOf(tab));
}

void ClairSpaceTabs::SetLookOfCopy(tabs::TabInterface* copy,
                                   const clair::TabLook& look) {
  SetName(copy, look.name);
  SetIcon(copy, look.icon);
}

namespace {

// The pinned or favorited split whose pages `tab` and `partner` are, or empty.
std::string PinnedSplitOf(const ClairSpaceTabs& lists,
                          const tabs::TabInterface* tab,
                          const tabs::TabInterface* partner) {
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  const clair::Pin* pin = store->Find(lists.PinOf(tab));
  const clair::Pin* other = store->Find(lists.PinOf(partner));
  return pin && other && !pin->split.empty() && pin->split == other->split
             ? pin->split
             : std::string();
}

}  // namespace

std::string ClairSpaceTabs::SplitNameOf(const tabs::TabInterface* tab) const {
  const tabs::TabInterface* partner = ClairSplits::PartnerOf(tab);
  if (!partner) {
    return std::string();
  }
  if (std::string split = PinnedSplitOf(*this, tab, partner); !split.empty()) {
    const clair::PinnedSplit* record =
        clair::ClairPinStore::Get()->FindSplit(split);
    return record ? record->name : std::string();
  }
  // Both panes carry it: a pane whose partner closed keeps its own, which
  // names no split with another tab.
  SpaceTag* tag = GetTag(tab->GetContents());
  SpaceTag* other = GetTag(partner->GetContents());
  return tag && other && tag->split_name == other->split_name
             ? tag->split_name
             : std::string();
}

void ClairSpaceTabs::SetSplitName(tabs::TabInterface* tab,
                                  const std::string& name) {
  tabs::TabInterface* partner = ClairSplits::PartnerOf(tab);
  if (!partner || !is_regular()) {
    return;
  }
  std::string cleaned(base::TrimWhitespaceASCII(name, base::TRIM_ALL));
  std::string cut;
  base::TruncateUTF8ToByteSize(cleaned, clair::ClairPinStore::kMaxNameLength,
                               &cut);
  if (std::string split = PinnedSplitOf(*this, tab, partner); !split.empty()) {
    clair::ClairPinStore::Get()->SetName(split, cut);
    TabChanged(tab->GetContents());
    TabChanged(partner->GetContents());
    return;
  }
  KeepSplitName(tab, cut);
  KeepSplitName(partner, cut);
}

void ClairSpaceTabs::KeepSplitName(tabs::TabInterface* tab,
                                   const std::string& name) {
  SpaceTag* tag = tab ? EnsureTag(tab->GetContents()) : nullptr;
  if (!tag || tag->split_name == name) {
    return;
  }
  tag->split_name = name;
  // Its snapshot and its session tags, with its list, or for a bound tab, as
  // a pinned split's page whose partner a Today tab replaced, its own.
  if (IsListed(tab)) {
    SplitChanged(tab);
  }
  if (!PinOf(tab).empty()) {
    changed_bound_.insert(tab->GetHandle());
    PostFlush();
  }
}

bool ClairSpaceTabs::IsAtPinnedURL(const tabs::TabInterface* tab) const {
  const std::string pin = PinOf(tab);
  const clair::Pin* record =
      pin.empty() ? nullptr : clair::ClairPinStore::Get()->Find(pin);
  if (!record) {
    return true;
  }
  content::NavigationEntry* entry =
      tab->GetContents()->GetController().GetLastCommittedEntry();
  if (!entry || entry->IsInitialEntry()) {
    return true;
  }
  // A redirect from the pinned URL counts as being at it.
  return clair::SamePinnedURL(entry->GetURL(), record->url) ||
         clair::SamePinnedURL(entry->GetVirtualURL(), record->url) ||
         clair::SamePinnedURL(entry->GetOriginalRequestURL(), record->url);
}

std::string ClairSpaceTabs::SpaceOf(content::WebContents* contents) const {
  return SpaceOf(contents ? tabs::TabInterface::MaybeGetFromContents(contents)
                          : nullptr);
}

std::string ClairSpaceTabs::IntendedSpaceOf(tabs::TabInterface* tab) const {
  std::string space = SpaceOf(tab);
  if (!space.empty() || !tab || !is_regular()) {
    return space;
  }
  // Whatever Space a tab carries, a blank window lists it as its own.
  if (ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab);
      holder && holder->is_blank()) {
    return holder->shown_space();
  }
  SpaceTag* tag = GetTag(tab->GetContents());
  if (!tag) {
    return std::string();
  }
  // A favorite's tab, bound or about to be, belongs to no Space, and leaves its
  // window's as it is.
  if (!tag->pin.empty()) {
    const clair::Pin* record = clair::ClairPinStore::Get()->Find(tag->pin);
    if (record && record->container.is_favorites() &&
        (PinOf(tab) == tag->pin || !BoundTab(tag->pin))) {
      return std::string();
    }
  }
  return clair::ClairSpaceStore::Get()->Contains(tag->space) ? tag->space
                                                              : std::string();
}

std::vector<tabs::TabInterface*> ClairSpaceTabs::TabsIn(
    const std::string& space) const {
  std::vector<tabs::TabInterface*> result;
  auto list = lists_.find(space);
  if (list == lists_.end()) {
    return result;
  }
  for (const tabs::TabHandle& handle : list->second) {
    if (tabs::TabInterface* tab = handle.Get()) {
      result.push_back(tab);
    }
  }
  return result;
}

std::vector<tabs::TabInterface*> ClairSpaceTabs::TabsIn(
    const std::string& space,
    const Browser* browser) const {
  std::vector<tabs::TabInterface*> result;
  for (tabs::TabInterface* tab : TabsIn(space)) {
    if (tab->GetBrowserWindowInterface() == browser) {
      result.push_back(tab);
    }
  }
  return result;
}

std::vector<ClairSpaceTabs::RecordRow> ClairSpaceTabs::RecordRows(
    const std::string& space,
    std::set<std::string>& seen) {
  std::vector<RecordRow> rows;
  auto list = lists_.find(space);
  if (!IsUserSpace(space) || list == lists_.end()) {
    return rows;
  }
  clair::ClairPinStore* pins = clair::ClairPinStore::Get();
  std::vector<std::string> keys;
  for (const tabs::TabHandle& handle : list->second) {
    tabs::TabInterface* tab = handle.Get();
    content::WebContents* contents = tab ? tab->GetContents() : nullptr;
    if (!contents || PeekParentOf(tab) || clair::IsPeekTab(contents)) {
      continue;
    }
    const GURL url = clair::RecordURLOf(contents);
    if (!url.is_valid() || clair::IsNewTabPageURL(url)) {
      continue;
    }
    SpaceTag* tag = EnsureTag(contents);
    // Another Mac pinned it in another profile, where it's about to reopen as
    // the pin's page.
    if (const clair::Pin* pin = pins->Find(tag->record_id);
        pin && !clair::BoundTabOf(pin->id) &&
        pins->ProfileOf(*pin) != clair::ClairProfiles::IDOf(profile_)) {
      continue;
    }
    if (tag->record_id.empty() || pins->Find(tag->record_id) ||
        !seen.insert(tag->record_id).second) {
      tag->record_id = base::Uuid::GenerateRandomV4().AsLowercaseString();
      tag->record_order.clear();
      seen.insert(tag->record_id);
    }
    rows.push_back({handle, tag->record_id, std::string()});
    keys.push_back(tag->record_order);
  }
  keys = clair::AscendingOrderKeys(std::move(keys));
  for (size_t i = 0; i < rows.size(); ++i) {
    rows[i].order = keys[i];
    EnsureTag(rows[i].tab.Get()->GetContents())->record_order = keys[i];
  }
  WriteSessionTags(space);
  return rows;
}

void ClairSpaceTabs::SortByRecords(const std::string& space) {
  auto found = lists_.find(space);
  if (found == lists_.end()) {
    return;
  }
  struct Unit {
    std::string order;
    std::string id;
    std::vector<tabs::TabHandle> tabs;
  };
  std::vector<Unit> units;
  for (const tabs::TabHandle& handle : found->second) {
    tabs::TabInterface* tab = handle.Get();
    SpaceTag* tag = tab ? GetTag(tab->GetContents()) : nullptr;
    const bool follows = !tag || tag->record_order.empty() || PeekParentOf(tab);
    if (follows && !units.empty()) {
      units.back().tabs.push_back(handle);
    } else {
      // One without a key at the top stays there.
      units.push_back({follows ? std::string() : tag->record_order,
                       follows ? std::string() : tag->record_id,
                       {handle}});
    }
  }
  std::ranges::stable_sort(units, [](const Unit& a, const Unit& b) {
    return std::tie(a.order, a.id) < std::tie(b.order, b.id);
  });
  std::vector<tabs::TabHandle> sorted;
  for (const Unit& unit : units) {
    sorted.insert(sorted.end(), unit.tabs.begin(), unit.tabs.end());
  }
  if (sorted != found->second) {
    found->second = std::move(sorted);
    ListChanged(space);
  }
}

std::vector<std::string> ClairSpaceTabs::SpacesWithTabs() const {
  std::vector<std::string> spaces;
  for (const auto& [space, list] : lists_) {
    if (!list.empty()) {
      spaces.push_back(space);
    }
  }
  return spaces;
}

id<ClairTab> ClairSpaceTabs::Snapshot(content::WebContents* contents) const {
  ClairTabID peek_parent_id = ClairTabIDNone;
  ClairTabID peek_id = ClairTabIDNone;
  ClairBrowserID browser_id = 0;
  tabs::TabInterface* tab = tabs::TabInterface::MaybeGetFromContents(contents);
  if (ClairBrowserWindow* window = ClairBrowserWindow::FromWebContents(contents)) {
    browser_id = window->browser()->GetSessionID().id();
    if (ClairPeeks* peeks = window->peeks(); peeks && tab) {
      if (tabs::TabInterface* peek = peeks->ShownPeekOf(tab)) {
        peek_id = peek->GetHandle().raw_value();
      }
      if (std::optional<int32_t> parent = peeks->ParentIDOf(tab)) {
        peek_parent_id = *parent;
      }
    }
  }
  const std::string pin = PinOf(tab);
  const std::string split_name = SplitNameOf(tab);
  tabs::TabInterface* partner = ClairSplits::PartnerOf(tab);
  return [[ClairChromiumTab alloc]
      initWithContents:contents
          peekParentID:peek_parent_id
                peekID:peek_id
               spaceID:base::SysUTF8ToNSString(SpaceOf(tab))
             browserID:browser_id
                 pinID:pin.empty() ? nil : base::SysUTF8ToNSString(pin)
                  look:LookOf(tab)
        splitPartnerID:partner ? clair::TabIDOf(partner->GetContents())
                               : ClairTabIDNone
         isLeadingPane:partner && ClairSplits::IsLeading(tab)
            splitRatio:ClairSplits::RatioOf(tab)
             splitName:split_name.empty()
                            ? nil
                            : base::SysUTF8ToNSString(split_name)];
}

id<ClairPin> ClairSpaceTabs::PinSnapshot(const clair::Pin& pin) const {
  NSMutableArray<id<ClairTab>>* tabs = [NSMutableArray array];
  tabs::TabInterface* bound = BoundTab(pin.id);
  if (bound) {
    [tabs addObject:Snapshot(bound->GetContents())];
    ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(bound);
    if (tabs::TabInterface* peek =
            holder && holder->peeks() ? holder->peeks()->PeekOf(bound)
                                      : nullptr) {
      [tabs addObject:Snapshot(peek->GetContents())];
    }
  }
  return [[ClairChromiumPin alloc] initWithPin:pin
                                          tabs:tabs
                                 isAtPinnedURL:!bound || IsAtPinnedURL(bound)
                                      isListed:IsPinListed(pin)];
}

NSArray<id<ClairTab>>* ClairSpaceTabs::Snapshots(const std::string& space) const {
  NSMutableArray<id<ClairTab>>* snapshots = [NSMutableArray array];
  for (tabs::TabInterface* tab : TabsIn(space)) {
    [snapshots addObject:Snapshot(tab->GetContents())];
  }
  return snapshots;
}

// --- Placing tabs ---

void ClairSpaceTabs::Insert(TabStripModel* model,
                            tabs::TabInterface* tab,
                            int index) {
  if (!tab) {
    return;
  }
  content::WebContents* contents = tab->GetContents();
  auto* mark = static_cast<OpenedFromLinkMark*>(
      contents->GetUserData(kOpenedFromLinkKey));
  const bool from_link = mark != nullptr;
  const bool in_background = mark && mark->in_background;
  const tabs::TabHandle opener = mark ? mark->opener : tabs::TabHandle();
  contents->RemoveUserData(kOpenedFromLinkKey);
  Remove(tab);
  ClairBrowserWindow* window = WindowFor(model);
  // A placeholder, marked before it joined the strip, is in no Space.
  if (IsPlaceholder(contents)) {
    return;
  }
  // A restored, imported or moved tab has a place already, as a new one that
  // unpinning a closed pin opens does (Unpin). One restored from a session
  // without Clair's tags has none.
  if (!HasPlace(contents) && !SessionRestore::IsRestoring(profile_)) {
    TabOpened(tab);
  }
  clair::ClairSpaceStore* store = clair::ClairSpaceStore::Get();
  SpaceTag* tag = GetTag(contents);
  // A tab that lands in a blank window joins its list, whatever Space or pin it
  // carries, as one an extension moves there.
  const bool blank = window && window->is_blank();
  if (blank && tag) {
    tag->pin.clear();
  }
  // A tab restored or opened for a pin binds to it, unless the pin is gone or
  // already has a tab.
  if (is_regular() && tag && !tag->pin.empty()) {
    if (Bind(tab, tag->pin)) {
      return;
    }
    if (!clair::ClairPinStore::Get()->WasRemoved(tag->pin)) {
      tag->pin.clear();
    }
  }
  std::string space;
  std::optional<int> rank;
  if (!is_regular()) {
    space = private_space_;
  } else if (blank) {
    space = window->shown_space();
    // One restored to it, or with it, has its place there.
    if (tag && IsBlankSpace(tag->space)) {
      rank = tag->rank;
    }
  } else if (tag && store->Contains(tag->space)) {
    // Restored from a session, or moved from another window.
    space = tag->space;
    rank = tag->rank;
  } else {
    // A new tab joins the Space its window shows, or, in a window that
    // shows none yet, a Space of its own profile. A Peek joins its parent's
    // once it's linked (PeekLinked).
    space = window && IsOwnSpace(window->shown_space())
                ? window->shown_space()
                : OwnSpace();
  }
  tag = EnsureTag(contents);
  tag->space = space;
  tag->rank = rank;
  if (!tag->listed) {
    tag->listed = NextListed();
  }

  std::vector<tabs::TabHandle>& list = lists_[space];
  size_t at = 0;
  if (rank) {
    // By its saved rank, after the tabs ranked the same: ties keep the
    // strip's order. Tabs listed since the restore count by their index.
    at = list.size();
    for (size_t i = 0; i < list.size(); ++i) {
      tabs::TabInterface* other = list[i].Get();
      SpaceTag* other_tag = other ? GetTag(other->GetContents()) : nullptr;
      const bool after = other_tag && other_tag->rank
                             ? *other_tag->rank > *rank
                             : static_cast<int>(i) >= *rank;
      if (after) {
        at = i;
        break;
      }
    }
  } else if (from_link) {
    // A link opened in the background follows the tab it was opened from
    // and the tabs opened from that one before it, as in Arc; one opened in
    // the foreground directly follows that tab. Either is one of the tabs
    // opened from it, which later links from it follow.
    // From a Peek, its parent's: a Peek opens with a forced index, so it has
    // no opener of its own to follow.
    tabs::TabInterface* row_opener = RowTabOf(opener.Get());
    tag->opener = row_opener ? row_opener->GetHandle() : tabs::TabHandle();
    at = in_background ? PlaceAfterFamily(list, row_opener)
                       : PlaceAfterRow(list, row_opener);
  } else if (index > 0) {
    // Directly after the nearest tab before it in the strip that belongs to
    // the same Space, which keeps a Peek being expanded below its parent.
    // At index 0, where clair::NewTabIndex puts new tabs, it goes to the top.
    for (int i = std::min(index, model->count()) - 1; i >= 0; --i) {
      tabs::TabInterface* before = model->GetTabAtIndex(i);
      if (!before || before == tab) {
        continue;
      }
      auto it = std::ranges::find(list, before->GetHandle());
      if (it != list.end()) {
        at = static_cast<size_t>(it - list.begin()) + 1;
        break;
      }
    }
  }
  list.insert(list.begin() + at, tab->GetHandle());
  ListChanged(space);
}

std::string ClairSpaceTabs::Remove(const tabs::TabInterface* tab) {
  std::string space = RemoveFromLists(tab);
  // A bound tab leaving for good leaves its pin in place, unbound.
  Unbind(tab, /*keep_tag=*/true);
  return space;
}

std::string ClairSpaceTabs::RemoveFromLists(const tabs::TabInterface* tab) {
  if (!tab) {
    return std::string();
  }
  const tabs::TabHandle handle = tab->GetHandle();
  for (auto& [space, list] : lists_) {
    if (std::erase(list, handle) > 0) {
      ListChanged(space);
      return space;
    }
  }
  return std::string();
}

// --- Binding ---

bool ClairSpaceTabs::Bind(tabs::TabInterface* tab, const std::string& pin) {
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  if (!tab || !is_regular() || ClairSpaceTabs::IsPlaceholder(tab->GetContents())) {
    return false;
  }
  // A tab Restore Last Closed Tab brings back with a removed pin brings the pin
  // back first. A pin of a deleted folder brings the folder back.
  if (!store->Find(pin) && store->WasRemoved(pin)) {
    store->RestorePin(pin);
  }
  const clair::Pin* record = store->Find(pin);
  if (!record || store->ProfileOf(*record) != clair::ClairProfiles::IDOf(profile_)) {
    return false;
  }
  if (tabs::TabInterface* bound = BoundTab(pin); bound && bound != tab) {
    return false;
  }
  const std::string old = PinOf(tab);
  if (!old.empty() && old != pin) {
    Unbind(tab, /*keep_tag=*/false);
  }
  content::WebContents* contents = tab->GetContents();
  SpaceTag* tag = EnsureTag(contents);
  // A Peek is in no list while its parent is bound; it follows it.
  for (tabs::TabInterface* member : FamilyOf(tab)) {
    RemoveFromLists(member);
    SpaceTag* member_tag = EnsureTag(member->GetContents());
    if (!record->container.is_favorites()) {
      member_tag->space = record->container.space;
    }
    member_tag->rank.reset();
  }
  bound_[pin] = tab->GetHandle();
  tag->pin = pin;
  // A tab a window shows is listed where its pin is.
  if (IsShownInAWindow(tab)) {
    store->SetShown(pin, true);
  }
  // The name moves into the record, which keeps its own. The icon doesn't: a
  // new pin has it already, and a tab Restore Last Closed Tab brings back may
  // carry one the user has removed from the pin since.
  if (!tag->look.name.empty() && record->look.name.empty()) {
    store->SetName(pin, tag->look.name);
  }
  tag->look = clair::TabLook();
  changed_bound_.insert(tab->GetHandle());
  clair::PinsChanged(record->container);
  TabChanged(contents);
  PostFlush();
  // A pin of a pinned split shows beside the other one's page, once both are
  // open in one window.
  if (!record->split.empty()) {
    base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE, base::BindOnce(&clair::JoinPinnedSplit, pin));
  }
  return true;
}

void ClairSpaceTabs::Unbind(const tabs::TabInterface* tab, bool keep_tag) {
  const std::string pin = PinOf(tab);
  if (pin.empty()) {
    return;
  }
  bound_.erase(pin);
  playing_.erase(pin);
  // Unpinned, it's the same item in the sidebar's records.
  if (SpaceTag* tag = EnsureTag(tab->GetContents()); tag->record_id != pin) {
    tag->record_id = pin;
    tag->record_order.clear();
  }
  clair::ClairPinStore::Get()->SetShown(pin, false);
  changed_bound_.erase(tab->GetHandle());
  if (!keep_tag) {
    EnsureTag(tab->GetContents())->pin.clear();
  }
  if (const clair::Pin* record = clair::ClairPinStore::Get()->Find(pin)) {
    clair::PinsChanged(record->container);
  }
}

void ClairSpaceTabs::ListInToday(tabs::TabInterface* tab,
                                 const std::string& space,
                                 int index) {
  if (!tab || space.empty()) {
    return;
  }
  std::vector<tabs::TabHandle> handles;
  for (tabs::TabInterface* member : FamilyOf(tab)) {
    RemoveFromLists(member);
    SpaceTag* tag = EnsureTag(member->GetContents());
    tag->space = space;
    tag->rank.reset();
    handles.push_back(member->GetHandle());
  }
  std::vector<tabs::TabHandle>& list = lists_[space];
  const size_t at = static_cast<size_t>(
      std::clamp(index, 0, static_cast<int>(list.size())));
  list.insert(list.begin() + at, handles.begin(), handles.end());
  ListChanged(space);
  TabChanged(tab->GetContents());
}

std::string ClairSpaceTabs::FallbackSpaceFor(tabs::TabInterface* tab) const {
  SpaceTag* tag = tab ? GetTag(tab->GetContents()) : nullptr;
  if (tag && IsOwnSpace(tag->space)) {
    return tag->space;
  }
  if (ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab);
      holder && IsOwnSpace(holder->shown_space())) {
    return holder->shown_space();
  }
  return OwnSpace();
}

bool ClairSpaceTabs::IsOwnSpace(const std::string& space) const {
  // ProfileOf is empty for an unknown Space.
  return !space.empty() && clair::ClairSpaceStore::Get()->ProfileOf(space) ==
                               clair::ClairProfiles::IDOf(profile_);
}

std::string ClairSpaceTabs::OwnSpace() const {
  // The Space a new window of the profile shows. A profile no Space uses has
  // none; its window hands its pages to clair.last_space.
  std::string space = ClairWindowGroup::SpaceForNewWindow(profile_);
  return space.empty() ? clair::ClairSpaceStore::Get()->last_space() : space;
}

namespace {

// What a new pin takes from `tab`: its URL, title, and custom name and icon.
clair::ClairPinStore::NewPin NewPinFrom(tabs::TabInterface* tab,
                                        const clair::TabLook& look) {
  content::WebContents* contents = tab->GetContents();
  content::NavigationEntry* entry =
      contents->GetController().GetLastCommittedEntry();
  clair::ClairPinStore::NewPin pin;
  pin.url = entry && !entry->IsInitialEntry() ? entry->GetURL()
                                              : contents->GetVisibleURL();
  pin.title = base::UTF16ToUTF8(contents->GetTitle());
  pin.look = look;
  pin.id = ClairSpaceTabs::RecordIDOf(contents);
  return pin;
}

// Keeps `tab`'s favicon as the pin's icon.
void TakeIcon(tabs::TabInterface* tab, const std::string& pin) {
  if (auto* favicons =
          favicon::ContentFaviconDriver::FromWebContents(tab->GetContents());
      favicons && favicons->FaviconIsValid()) {
    gfx::Image image = favicons->GetFavicon();
    if (!image.IsEmpty()) {
      clair::ClairPinStore::Get()->SetIcon(pin, image.ToNSImage());
    }
  }
}

}  // namespace

std::string ClairSpaceTabs::PinSplit(tabs::TabInterface* lead,
                                     tabs::TabInterface* trail,
                                     const clair::PinContainer& container,
                                     size_t index) {
  // A split of two Today tabs, as one item.
  for (tabs::TabInterface* tab : {lead, trail}) {
    if (!tab || !IsUserSpace(SpaceOf(tab)) || !PinOf(tab).empty() ||
        PeekParentOf(tab)) {
      return std::string();
    }
  }
  SpaceTag* lead_tag = EnsureTag(lead->GetContents());
  SpaceTag* trail_tag = EnsureTag(trail->GetContents());
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  const std::string split = store->CreateSplit(
      container, index, ClairSplits::RatioOf(lead),
      NewPinFrom(lead, lead_tag->look), NewPinFrom(trail, trail_tag->look),
      SplitNameOf(lead));
  const std::vector<const clair::Pin*> pins = store->PinsOfSplit(split);
  if (pins.size() != 2) {
    return std::string();
  }
  const std::string lead_pin = pins[0]->id;
  const std::string trail_pin = pins[1]->id;
  TakeIcon(lead, lead_pin);
  TakeIcon(trail, trail_pin);
  lead_tag->look = clair::TabLook();
  trail_tag->look = clair::TabLook();
  // The split's name is the pinned split's now.
  lead_tag->split_name.clear();
  trail_tag->split_name.clear();
  Bind(lead, lead_pin);
  Bind(trail, trail_pin);
  return split;
}

std::string ClairSpaceTabs::PinTab(tabs::TabInterface* tab,
                                   const clair::PinContainer& container,
                                   size_t index) {
  if (!tab || !IsUserSpace(SpaceOf(tab)) || !PinOf(tab).empty() ||
      PeekParentOf(tab)) {
    return std::string();
  }
  content::WebContents* contents = tab->GetContents();
  content::NavigationEntry* entry =
      contents->GetController().GetLastCommittedEntry();
  const GURL url = entry && !entry->IsInitialEntry() ? entry->GetURL()
                                                      : contents->GetVisibleURL();
  SpaceTag* tag = EnsureTag(contents);
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  const std::string pin =
      store->Create(container, index, url, base::UTF16ToUTF8(contents->GetTitle()),
                    tag->look, tag->record_id);
  if (pin.empty()) {
    return pin;
  }
  if (auto* favicons = favicon::ContentFaviconDriver::FromWebContents(contents);
      favicons && favicons->FaviconIsValid()) {
    gfx::Image image = favicons->GetFavicon();
    if (!image.IsEmpty()) {
      store->SetIcon(pin, image.ToNSImage());
    }
  }
  tag->look = clair::TabLook();
  Bind(tab, pin);
  return pin;
}

bool ClairSpaceTabs::PinBeside(tabs::TabInterface* tab,
                               const std::string& pin,
                               bool leading) {
  if (!tab || !IsUserSpace(SpaceOf(tab)) ||
      IsPlaceholder(tab->GetContents()) || !PinOf(tab).empty() ||
      PeekParentOf(tab)) {
    return false;
  }
  SpaceTag* tag = EnsureTag(tab->GetContents());
  const std::string added = clair::ClairPinStore::Get()->AddToNewSplit(
      pin, NewPinFrom(tab, tag->look), leading);
  if (added.empty()) {
    return false;
  }
  TakeIcon(tab, added);
  tag->look = clair::TabLook();
  Bind(tab, added);
  return true;
}

void ClairSpaceTabs::UnbindToToday(tabs::TabInterface* tab,
                                   const std::string& space,
                                   int index) {
  const std::string pin = PinOf(tab);
  if (pin.empty()) {
    return;
  }
  const clair::Pin* record = clair::ClairPinStore::Get()->Find(pin);
  const clair::TabLook look = record ? record->look : clair::TabLook();
  Unbind(tab, /*keep_tag=*/false);
  EnsureTag(tab->GetContents())->look = look;
  ListInToday(tab, space, index);
  changed_bound_.erase(tab->GetHandle());
}

void ClairSpaceTabs::UnbindForReopen(tabs::TabInterface* tab) {
  // The page reopening for the pin keeps it listed.
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  const std::string pin = PinOf(tab);
  const bool shown = store->WasShown(pin);
  Unbind(tab, /*keep_tag=*/false);
  store->SetShown(pin, shown);
}

void ClairSpaceTabs::TabShown(tabs::TabInterface* tab) {
  if (!tab || !is_regular()) {
    return;
  }
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  tabs::TabInterface* parent = PeekParentOf(tab);
  tabs::TabInterface* row = parent ? parent : tab;
  for (tabs::TabInterface* pane : {row, ClairSplits::PartnerOf(row)}) {
    const std::string pin = PinOf(pane);
    if (!pin.empty() && store->SetShown(pin, true)) {
      BoundChanged(pane);
    }
  }
}

bool ClairSpaceTabs::IsPinListed(const clair::Pin& pin) const {
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  // Either pin lists the split.
  const clair::Pin* panes[] = {&pin, store->PartnerOf(pin.id)};
  return std::ranges::any_of(panes, [&](const clair::Pin* pane) {
    tabs::TabInterface* tab = pane ? BoundTab(pane->id) : nullptr;
    return tab && (store->WasShown(pane->id) || RowPlaysOrRecords(tab));
  });
}

bool ClairSpaceTabs::RowPlaysOrRecords(tabs::TabInterface* tab) const {
  return std::ranges::any_of(FamilyOf(tab), [](tabs::TabInterface* member) {
    return PlaysOrRecords(member->GetContents());
  });
}

void ClairSpaceTabs::PeekExpanded(tabs::TabInterface* peek,
                                  const std::string& space) {
  if (!peek || !is_regular() || IsListed(peek)) {
    return;
  }
  // At the top of Today, as any new tab.
  ListInToday(peek, space, 0);
}

void ClairSpaceTabs::OnPinsChanged(const clair::PinContainer& container) {
  if (!is_regular()) {
    return;
  }
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  const std::string profile = clair::ClairProfiles::IDOf(profile_);
  std::vector<std::pair<std::string, tabs::TabHandle>> bound(bound_.begin(),
                                                             bound_.end());
  for (const auto& [pin, handle] : bound) {
    tabs::TabInterface* tab = handle.Get();
    const clair::Pin* record = store->Find(pin);
    if (!tab) {
      bound_.erase(pin);
      continue;
    }
    if (!record) {
      // The pin was removed; its tab, unless it's closing, joins a Space's
      // Today tabs. It keeps the pin in its tag while Restore Last Closed Tab
      // can bring it back.
      Unbind(tab, /*keep_tag=*/true);
      ListInToday(tab, FallbackSpaceFor(tab), 0);
      continue;
    }
    if (store->ProfileOf(*record) != profile) {
      // It moved to another profile, which reopens the tab there; this one
      // closes.
      continue;
    }
    // It may have moved between a Space and the favorites, or between
    // Spaces, or changed its name.
    for (tabs::TabInterface* member : FamilyOf(tab)) {
      if (!record->container.is_favorites()) {
        EnsureTag(member->GetContents())->space = record->container.space;
      }
    }
    changed_bound_.insert(handle);
    TabChanged(tab->GetContents());
  }
  PostFlush();
}

void ClairSpaceTabs::BoundChanged(const tabs::TabInterface* tab) {
  const std::string pin = PinOf(tab);
  const clair::Pin* record =
      pin.empty() ? nullptr : clair::ClairPinStore::Get()->Find(pin);
  if (record) {
    clair::PinsChanged(record->container);
  }
}

void ClairSpaceTabs::BoundTabUpdated(content::WebContents* contents) {
  tabs::TabInterface* tab =
      contents ? tabs::TabInterface::MaybeGetFromContents(contents) : nullptr;
  const std::string pin = PinOf(tab);
  if (pin.empty()) {
    return;
  }
  // The pin's title follows its page only at the pinned URL.
  if (IsAtPinnedURL(tab) && !contents->GetTitle().empty()) {
    clair::ClairPinStore::Get()->SetTitle(pin,
                                          base::UTF16ToUTF8(contents->GetTitle()));
  }
  BoundChanged(tab);
}

void ClairSpaceTabs::BoundFaviconUpdated(content::WebContents* contents,
                                         NSImage* icon) {
  tabs::TabInterface* tab =
      contents ? tabs::TabInterface::MaybeGetFromContents(contents) : nullptr;
  const std::string pin = PinOf(tab);
  if (pin.empty() || !icon || !IsAtPinnedURL(tab)) {
    return;
  }
  clair::ClairPinStore::Get()->SetIcon(pin, icon);
}

std::vector<tabs::TabInterface*> ClairSpaceTabs::FamilyOf(
    tabs::TabInterface* tab) const {
  std::vector<tabs::TabInterface*> family{tab};
  ClairBrowserWindow* window =
      tab ? ClairBrowserWindow::FromWebContents(tab->GetContents()) : nullptr;
  if (window && window->peeks()) {
    if (tabs::TabInterface* peek = window->peeks()->PeekOf(tab)) {
      family.push_back(peek);
    }
  }
  return family;
}

std::vector<tabs::TabHandle> ClairSpaceTabs::TakeFamily(
    std::vector<tabs::TabHandle>& list,
    tabs::TabInterface* tab) const {
  std::vector<tabs::TabHandle> handles;
  for (tabs::TabInterface* member : FamilyOf(tab)) {
    handles.push_back(member->GetHandle());
  }
  std::erase_if(list, [&handles](const tabs::TabHandle& handle) {
    return std::ranges::find(handles, handle) != handles.end();
  });
  return handles;
}

void ClairSpaceTabs::MoveTab(tabs::TabInterface* tab, int index) {
  const std::string space = SpaceOf(tab);
  if (space.empty()) {
    return;
  }
  std::vector<tabs::TabHandle>& list = lists_[space];
  std::vector<tabs::TabHandle> handles = TakeFamily(list, tab);
  // A Today split moves as one block, its leading pane first, as the sidebar
  // counts it as one row.
  if (tabs::TabInterface* partner = ClairSplits::PartnerOf(tab);
      partner && std::ranges::find(list, partner->GetHandle()) != list.end()) {
    const std::vector<tabs::TabHandle> other = TakeFamily(list, partner);
    handles.insert(ClairSplits::IsLeading(partner) ? handles.begin()
                                                   : handles.end(),
                   other.begin(), other.end());
  }
  const size_t at = static_cast<size_t>(
      std::clamp(index, 0, static_cast<int>(list.size())));
  list.insert(list.begin() + at, handles.begin(), handles.end());
  ListChanged(space);
}

void ClairSpaceTabs::MoveTabBeside(tabs::TabInterface* tab,
                                   tabs::TabInterface* anchor,
                                   bool after) {
  const std::string space = SpaceOf(tab);
  if (space.empty() || !anchor || anchor == tab || SpaceOf(anchor) != space) {
    return;
  }
  // The anchor's Peek directly follows it, so after the anchor is after its
  // Peek.
  const tabs::TabHandle beside =
      (after ? FamilyOf(anchor).back() : anchor)->GetHandle();
  std::vector<tabs::TabHandle>& list = lists_[space];
  const std::vector<tabs::TabHandle> handles = TakeFamily(list, tab);
  auto it = std::ranges::find(list, beside);
  if (it != list.end() && after) {
    ++it;
  }
  list.insert(it, handles.begin(), handles.end());
  ListChanged(space);
}

void ClairSpaceTabs::SetSpace(tabs::TabInterface* tab,
                              const std::string& space) {
  if (!tab || !is_regular() ||
      !clair::ClairSpaceStore::Get()->Contains(space) || SpaceOf(tab) == space) {
    return;
  }
  std::vector<tabs::TabHandle> handles;
  for (tabs::TabInterface* member : FamilyOf(tab)) {
    Remove(member);
    SpaceTag* tag = EnsureTag(member->GetContents());
    tag->space = space;
    tag->rank.reset();
    handles.push_back(member->GetHandle());
  }
  std::vector<tabs::TabHandle>& list = lists_[space];
  list.insert(list.begin(), handles.begin(), handles.end());
  ListChanged(space);
}

void ClairSpaceTabs::MoveToTop(const std::vector<tabs::TabInterface*>& rows,
                               const std::string& space) {
  const size_t before = lists_[space].size();
  // Each goes to the top, so from the last one up.
  for (auto row = rows.rbegin(); row != rows.rend(); ++row) {
    std::vector<tabs::TabInterface*> panes = ClairSplits::PanesOf(*row);
    if (panes.empty()) {
      panes = {*row};
    }
    for (auto pane = panes.rbegin(); pane != panes.rend(); ++pane) {
      SetSpace(*pane, space);
    }
  }
  KeepFirst(space, lists_[space].size() - before);
}

void ClairSpaceTabs::KeepFirst(const std::string& space, size_t count) {
  // A restored tab ranks from 0.
  const std::vector<tabs::TabHandle>& list = lists_[space];
  const int first = static_cast<int>(std::min(count, list.size()));
  for (int i = 0; i < first; ++i) {
    if (tabs::TabInterface* tab = list[i].Get()) {
      EnsureTag(tab->GetContents())->rank = i - first;
    }
  }
}

void ClairSpaceTabs::PeekLinked(tabs::TabInterface* parent,
                                tabs::TabInterface* peek) {
  if (!peek) {
    return;
  }
  // A bound tab's Peek is in no list; it comes with its pin.
  if (!PinOf(parent).empty()) {
    RemoveFromLists(peek);
    if (std::string space = SpaceOf(parent); !space.empty()) {
      EnsureTag(peek->GetContents())->space = space;
    }
    BoundChanged(parent);
    return;
  }
  const std::string space = SpaceOf(parent);
  if (space.empty()) {
    return;
  }
  Remove(peek);
  EnsureTag(peek->GetContents())->space = space;
  std::vector<tabs::TabHandle>& list = lists_[space];
  auto it = std::ranges::find(list, parent->GetHandle());
  list.insert(it == list.end() ? list.end() : it + 1, peek->GetHandle());
  ListChanged(space);
}

void ClairSpaceTabs::SpaceRemoved(const std::string& space,
                                  const std::string& fallback) {
  auto found = lists_.find(space);
  if (found == lists_.end()) {
    return;
  }
  std::vector<tabs::TabHandle> left = std::move(found->second);
  lists_.erase(found);
  changed_spaces_.erase(space);
  std::vector<tabs::TabHandle> moved;
  for (const tabs::TabHandle& handle : left) {
    if (tabs::TabInterface* tab = handle.Get()) {
      EnsureTag(tab->GetContents())->space = fallback;
      moved.push_back(handle);
    }
  }
  if (moved.empty()) {
    return;
  }
  std::vector<tabs::TabHandle>& list = lists_[fallback];
  list.insert(list.begin(), moved.begin(), moved.end());
  ListChanged(fallback);
}

// --- Moving between windows ---

void ClairSpaceTabs::BeginMove(tabs::TabInterface* tab) {
  if (tab) {
    moving_.insert(tab->GetHandle());
  }
}

void ClairSpaceTabs::EndMove(tabs::TabInterface* tab) {
  if (!tab) {
    return;
  }
  moving_.erase(tab->GetHandle());
  // Its `browserID` changed, and the session holds it under another window.
  if (SpaceTag* tag = GetTag(tab->GetContents())) {
    tag->written_space.clear();
    tag->written_rank = -1;
    tag->written_window.clear();
    tag->written_pin.reset();
    tag->written_look.reset();
  }
  if (!PinOf(tab).empty()) {
    changed_bound_.insert(tab->GetHandle());
    BoundChanged(tab);
    PostFlush();
  } else if (tabs::TabInterface* parent = PeekParentOf(tab);
             parent && !PinOf(parent).empty()) {
    BoundChanged(parent);
  }
  ListChanged(SpaceOf(tab));
}

void ClairSpaceTabs::ListPlaceholder(TabStripModel* model,
                                     tabs::TabInterface* tab) {
  if (!tab) {
    return;
  }
  tab->GetContents()->RemoveUserData(kPlaceholderKey);
  // Index 0 puts it at the top of the shown Space's list.
  Insert(model, tab, 0);
}

// --- Pushes ---

void ClairSpaceTabs::ListChanged(const std::string& space) {
  if (space.empty()) {
    return;
  }
  changed_spaces_.insert(space);
  PostFlush();
}

void ClairSpaceTabs::AllListsChanged() {
  for (const auto& [pin, handle] : bound_) {
    if (tabs::TabInterface* tab = handle.Get()) {
      if (SpaceTag* tag = GetTag(tab->GetContents())) {
        tag->written_window.clear();
      }
      changed_bound_.insert(handle);
    }
  }
  PostFlush();
  for (const auto& [space, list] : lists_) {
    for (const tabs::TabHandle& handle : list) {
      if (tabs::TabInterface* tab = handle.Get()) {
        if (SpaceTag* tag = GetTag(tab->GetContents())) {
          tag->written_window.clear();
        }
      }
    }
    ListChanged(space);
  }
}

void ClairSpaceTabs::TabChanged(content::WebContents* contents) {
  const ClairTabID tab_id = clair::TabIDOf(contents);
  if (tab_id == ClairTabIDNone) {
    return;
  }
  changed_tabs_.insert(static_cast<int32_t>(tab_id));
  PostFlush();
  // A closed folder lists a tab while it plays or records, or its Peek does, so
  // its pin is pushed as that starts and ends.
  tabs::TabInterface* tab = tabs::TabInterface::MaybeGetFromContents(contents);
  if (tabs::TabInterface* parent = PeekParentOf(tab)) {
    tab = parent;
  }
  const std::string pin = PinOf(tab);
  if (pin.empty()) {
    return;
  }
  const bool plays = RowPlaysOrRecords(tab);
  if (plays != playing_.contains(pin)) {
    if (plays) {
      playing_.insert(pin);
    } else {
      playing_.erase(pin);
    }
    BoundChanged(tab);
  }
}

void ClairSpaceTabs::SplitChanged(tabs::TabInterface* tab) {
  if (!tab) {
    return;
  }
  // A pane of the split a window shows.
  if (IsShownInAWindow(tab)) {
    TabShown(tab);
  }
  TabChanged(tab->GetContents());
  ListChanged(SpaceOf(tab));
  BoundChanged(tab);
}

void ClairSpaceTabs::KeepSplitsTogether(std::vector<tabs::TabHandle>& list) {
  // Each split whose tabs are both in the list is one row: the leading pane and
  // its Peek, then the trailing pane and its, at the place of the pane listed
  // first, as a new tab joins the top of the list before Chromium makes it a
  // split.
  std::set<tabs::TabHandle> done;
  bool moved = true;
  while (moved) {
    moved = false;
    for (const tabs::TabHandle& handle : list) {
      tabs::TabInterface* tab = handle.Get();
      tabs::TabInterface* partner = ClairSplits::PartnerOf(tab);
      if (!partner || done.contains(handle) ||
          std::ranges::find(list, partner->GetHandle()) == list.end()) {
        continue;
      }
      done.insert(handle);
      done.insert(partner->GetHandle());
      tabs::TabInterface* lead = ClairSplits::IsLeading(tab) ? tab : partner;
      tabs::TabInterface* trail = lead == tab ? partner : tab;
      SpaceTag* lead_tag = GetTag(lead->GetContents());
      SpaceTag* trail_tag = GetTag(trail->GetContents());
      tabs::TabInterface* anchor =
          lead_tag && trail_tag && trail_tag->listed &&
                  (!lead_tag->listed || trail_tag->listed < lead_tag->listed)
              ? trail
              : lead;
      std::vector<tabs::TabHandle> block;
      for (tabs::TabInterface* pane : {lead, trail}) {
        for (tabs::TabInterface* member : FamilyOf(pane)) {
          if (std::ranges::find(list, member->GetHandle()) != list.end()) {
            block.push_back(member->GetHandle());
          }
        }
      }
      const size_t anchor_at = static_cast<size_t>(
          std::ranges::find(list, anchor->GetHandle()) - list.begin());
      size_t before = 0;
      for (size_t i = 0; i < anchor_at; ++i) {
        if (std::ranges::find(block, list[i]) != block.end()) {
          ++before;
        }
      }
      std::vector<tabs::TabHandle> rest;
      for (const tabs::TabHandle& other : list) {
        if (std::ranges::find(block, other) == block.end()) {
          rest.push_back(other);
        }
      }
      rest.insert(rest.begin() + (anchor_at - before), block.begin(),
                  block.end());
      if (rest != list) {
        list = std::move(rest);
        moved = true;
        break;
      }
    }
  }
}

void ClairSpaceTabs::TabOpened(tabs::TabInterface* tab) {
  if (tab) {
    opened_tabs_.push_back(tab->GetHandle());
    PostFlush();
  }
}

void ClairSpaceTabs::PostFlush() {
  if (flush_posted_) {
    return;
  }
  flush_posted_ = true;
  base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE,
      base::BindOnce(&ClairSpaceTabs::Flush, weak_factory_.GetWeakPtr()));
}

void ClairSpaceTabs::Flush() {
  flush_posted_ = false;
  std::set<std::string> spaces = std::move(changed_spaces_);
  changed_spaces_.clear();
  std::set<int32_t> changed = std::move(changed_tabs_);
  changed_tabs_.clear();
  if (is_regular() && !(spaces.empty() && changed.empty())) {
    clair::ClairSidebarRecords::Get()->Changed();
  }
  for (const std::string& space : spaces) {
    // Handles of tabs that went without a removal, as at shutdown.
    if (auto list = lists_.find(space); list != lists_.end()) {
      std::erase_if(list->second, [](const tabs::TabHandle& handle) {
        return !handle.Get();
      });
      KeepSplitsTogether(list->second);
    }
    if (is_regular()) {
      WriteSessionTags(space);
    }
    clair::NotifyTabsInSpace(space);
  }
  // After the lists that add them.
  for (const tabs::TabHandle& handle : std::exchange(opened_tabs_, {})) {
    if (ClairBrowserWindow* holder =
            ClairBrowserWindow::HolderOf(handle.Get())) {
      [holder->clair_window() tabDidOpen:handle.raw_value()];
    }
  }
  std::set<tabs::TabHandle> bound = std::move(changed_bound_);
  changed_bound_.clear();
  if (SessionService* service =
          is_regular() ? SessionServiceFactory::GetForProfileIfExisting(profile_)
                       : nullptr) {
    for (const tabs::TabHandle& handle : bound) {
      tabs::TabInterface* tab = handle.Get();
      if (tab && !PinOf(tab).empty()) {
        SpaceTag* tag = EnsureTag(tab->GetContents());
        WriteTabTags(tab, service, tag->space, /*rank=*/-1);
      }
    }
  }
  for (int32_t raw : changed) {
    tabs::TabInterface* tab = tabs::TabHandle(raw).Get();
    if (tab && IsListed(tab)) {
      clair::NotifyTab(Snapshot(tab->GetContents()));
    }
  }
}

// --- The last window's close ---

void ClairSpaceTabs::WriteUnloadTags(ClairBrowserWindow* window, bool unload) {
  SessionService* service =
      window && is_regular()
          ? SessionServiceFactory::GetForProfileIfExisting(profile_)
          : nullptr;
  if (!service) {
    return;
  }
  // Before the window's close reaches SessionService::WindowClosing, which
  // keeps its tabs as they are in the session for the next window.
  const SessionID window_id = window->browser()->GetSessionID();
  TabStripModel* strip = window->browser()->tab_strip_model();
  for (int i = 0; i < strip->count(); ++i) {
    tabs::TabInterface* tab = strip->GetTabAtIndex(i);
    // Bound to a pin or favorite now; a removed pin's ID kept for Restore
    // Last Closed Tab doesn't count.
    if (!tab || PinOf(tab).empty()) {
      continue;
    }
    const SessionID tab_id =
        sessions::SessionTabHelper::IdForTab(tab->GetContents());
    if (window_id.is_valid() && tab_id.is_valid()) {
      service->AddTabExtraData(window_id, tab_id, clair::kUnloadSessionKey,
                               unload ? "1" : "0");
    }
  }
}

bool ClairSpaceTabs::HoldsTabsToKeep(ClairBrowserWindow* window) const {
  if (!window || !is_regular()) {
    return false;
  }
  TabStripModel* strip = window->browser()->tab_strip_model();
  for (int i = 0; i < strip->count(); ++i) {
    tabs::TabInterface* tab = strip->GetTabAtIndex(i);
    content::WebContents* contents = tab ? tab->GetContents() : nullptr;
    if (contents && !IsPlaceholder(contents) && !clair::IsPeekTab(contents) &&
        !clair::IsNewTabPageURL(contents->GetVisibleURL()) &&
        PinOf(tab).empty()) {
      return true;
    }
  }
  return false;
}

// --- Sessions ---

void ClairSpaceTabs::WriteSessionTags(const std::string& space) {
  auto list = lists_.find(space);
  if (list == lists_.end()) {
    return;
  }
  SessionService* service =
      SessionServiceFactory::GetForProfileIfExisting(profile_);
  // Restored ranks have done their work once the list is written, unless
  // session restore is still creating windows: a later window's tabs find
  // their places among these by comparing ranks, which skip the new tab pages
  // and Peeks it dropped, so they can't be compared with indexes here.
  const bool restoring = SessionRestore::IsRestoring(profile_);
  int index = 0;
  for (const tabs::TabHandle& handle : list->second) {
    tabs::TabInterface* tab = handle.Get();
    if (!tab) {
      continue;
    }
    if (!restoring) {
      EnsureTag(tab->GetContents())->rank.reset();
    }
    WriteTabTags(tab, service, space, index);
    ++index;
  }
}

void ClairSpaceTabs::SessionRestored(Profile* profile, int tab_count) {
  if (profile != profile_) {
    return;
  }
  for (const auto& [space, list] : lists_) {
    for (const tabs::TabHandle& handle : list) {
      if (tabs::TabInterface* tab = handle.Get()) {
        EnsureTag(tab->GetContents())->rank.reset();
      }
    }
  }
  // A closed folder lists what the restored windows show, not the tabs that
  // were active for a moment as their windows filled. Later, once each window
  // shows its own.
  base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE, base::BindOnce(&ClairSpaceTabs::KeepOnlyShownListed,
                                weak_factory_.GetWeakPtr()));
}

void ClairSpaceTabs::KeepOnlyShownListed() {
  clair::ClairPinStore* store = clair::ClairPinStore::Get();
  for (const auto& [pin, handle] : bound_) {
    tabs::TabInterface* tab = handle.Get();
    if (tab && !IsShownInAWindow(tab) && store->SetShown(pin, false)) {
      BoundChanged(tab);
    }
  }
}

void ClairSpaceTabs::WriteTabTags(tabs::TabInterface* tab,
                                  SessionService* service,
                                  const std::string& space,
                                  int rank) {
  content::WebContents* contents = tab->GetContents();
  SpaceTag* tag = EnsureTag(contents);
  BrowserWindowInterface* browser = tab->GetBrowserWindowInterface();
  const std::string group = GroupOf(contents);
  // Its pin, and its name and icon.
  const std::string pin = SessionPinOf(tab);
  const clair::TabLook look = LookOf(tab);
  if (!service || !browser ||
      (tag->written_space == space && tag->written_rank == rank &&
       tag->written_window == group && tag->written_pin == pin &&
       tag->written_look == look &&
       tag->written_split_name == tag->split_name &&
       tag->written_record_id == tag->record_id &&
       tag->written_record_order == tag->record_order)) {
    return;
  }
  const SessionID window_id = browser->GetSessionID();
  const SessionID tab_id = sessions::SessionTabHelper::IdForTab(contents);
  if (!window_id.is_valid() || !tab_id.is_valid()) {
    return;
  }
  if (!space.empty()) {
    service->AddTabExtraData(window_id, tab_id, clair::kSpaceSessionKey, space);
  }
  if (rank >= 0) {
    service->AddTabExtraData(window_id, tab_id, clair::kOrderSessionKey,
                             base::NumberToString(rank));
  }
  if (!group.empty()) {
    service->AddTabExtraData(window_id, tab_id, clair::kWindowSessionKey,
                             group);
  }
  // Written even when empty, so a tab unpinned, or left without its name or
  // icon, doesn't come back with what it had.
  service->AddTabExtraData(window_id, tab_id, clair::kPinSessionKey, pin);
  service->AddTabExtraData(window_id, tab_id, clair::kNameSessionKey,
                           look.name);
  service->AddTabExtraData(window_id, tab_id, clair::kIconSessionKey,
                           look.icon);
  // (split-view spec, "Naming a split")
  service->AddTabExtraData(window_id, tab_id, clair::kSplitNameSessionKey,
                           tag->split_name);
  service->AddTabExtraData(window_id, tab_id, clair::kRecordSessionKey,
                           tag->record_id);
  service->AddTabExtraData(window_id, tab_id, clair::kRecordOrderSessionKey,
                           tag->record_order);
  tag->written_record_id = tag->record_id;
  tag->written_record_order = tag->record_order;
  tag->written_space = space;
  tag->written_rank = rank;
  tag->written_window = group;
  tag->written_pin = pin;
  tag->written_look = look;
  tag->written_split_name = tag->split_name;
}

// --- TabStripModelObserver ---

void ClairSpaceTabs::OnTabStripModelChanged(
    TabStripModel* model,
    const TabStripModelChange& change,
    const TabStripSelectionChange& selection) {
  switch (change.type()) {
    case TabStripModelChange::kInserted:
      for (const auto& inserted : change.GetInsert()->contents) {
        Watch(inserted.contents);
        // A tab Clair moves keeps its place.
        if (inserted.tab && moving_.contains(inserted.tab->GetHandle())) {
          continue;
        }
        Insert(model, inserted.tab, inserted.index);
      }
      break;
    case TabStripModelChange::kRemoved:
      // A tab moving to another window comes back with its tag.
      for (const auto& removed : change.GetRemove()->contents) {
        if (removed.tab && moving_.contains(removed.tab->GetHandle())) {
          continue;
        }
        Unwatch(removed.contents);
        const std::string space = Remove(removed.tab);
        // A Today tab that closes is gone from the sidebar, unless its window
        // closes with it or Clair quits, which keep their tabs.
        if (removed.remove_reason == TabRemovedReason::kDeleted &&
            IsUserSpace(space) && !model->closing_all() &&
            !browser_shutdown::IsTryingToQuit() &&
            !browser_shutdown::HasShutdownStarted()) {
          clair::ClairSidebarRecords::Get()->Removed(
              RecordIDOf(removed.contents));
        }
        // A window showing a still of the tab shows no tab.
        if (removed.remove_reason == TabRemovedReason::kDeleted &&
            removed.tab) {
          const tabs::TabHandle handle = removed.tab->GetHandle();
          for (ClairBrowserWindow* window : windows_) {
            if (window->still_tab() == handle) {
              window->StillTabClosed();
            }
          }
        }
      }
      break;
    case TabStripModelChange::kReplaced: {
      const TabStripModelChange::Replace* replace = change.GetReplace();
      Unwatch(replace->old_contents);
      Watch(replace->new_contents);
      // The tab keeps its handle; its Space moves to the new contents.
      if (SpaceTag* old_tag = GetTag(replace->old_contents)) {
        SpaceTag* new_tag = EnsureTag(replace->new_contents);
        new_tag->space = old_tag->space;
        new_tag->rank = old_tag->rank;
        new_tag->pin = old_tag->pin;
        new_tag->look = old_tag->look;
        new_tag->split_name = old_tag->split_name;
        new_tag->record_id = old_tag->record_id;
        new_tag->record_order = old_tag->record_order;
      }
      ListChanged(SpaceOf(replace->tab));
      BoundChanged(replace->tab);
      break;
    }
    case TabStripModelChange::kMoved:
    case TabStripModelChange::kSelectionOnly:
      // The strip's order means nothing to the user.
      break;
  }
}

void ClairSpaceTabs::OnTabChangedAt(tabs::TabInterface* tab,
                                    TabChangeType change_type) {
  TabChanged(tab->GetContents());
}

void ClairSpaceTabs::OnTabStripModelDestroyed(TabStripModel* model) {
  std::erase_if(windows_, [model](ClairBrowserWindow* window) {
    return !window->browser() || window->browser()->tab_strip_model() == model;
  });
}

// --- Infobars and progress ---

void ClairSpaceTabs::Watch(content::WebContents* contents) {
  if (!contents) {
    return;
  }
  auto* manager = infobars::ContentInfoBarManager::FromWebContents(contents);
  if (manager && !infobar_observations_.IsObservingSource(manager)) {
    infobar_observations_.AddObservation(manager);
  }
  if (std::ranges::none_of(progress_observers_, [contents](const auto& observer) {
        return observer->web_contents() == contents;
      })) {
    progress_observers_.push_back(
        std::make_unique<ProgressObserver>(this, contents));
  }
}

void ClairSpaceTabs::Unwatch(content::WebContents* contents) {
  if (!contents) {
    return;
  }
  auto* manager = infobars::ContentInfoBarManager::FromWebContents(contents);
  if (manager && infobar_observations_.IsObservingSource(manager)) {
    infobar_observations_.RemoveObservation(manager);
  }
  std::erase_if(progress_observers_, [contents](const auto& observer) {
    return observer->web_contents() == contents;
  });
}

void ClairSpaceTabs::InfobarChanged(infobars::InfoBar* infobar) {
  if (content::WebContents* contents =
          infobars::ContentInfoBarManager::WebContentsFromInfoBar(infobar)) {
    TabChanged(contents);
  }
}

void ClairSpaceTabs::OnInfoBarAdded(infobars::InfoBar* infobar) {
  if (infobar->delegate()->GetIdentifier() ==
      infobars::InfoBarDelegate::TAB_SHARING_INFOBAR_DELEGATE) {
    // Chromium puts one on every tab while a tab is shared, and stops sharing
    // when the shared tab's goes. It stays, unseen: the shared tab shows a
    // recording dot and a border instead.
    return;
  }
  if (!infobar->delegate()->AsConfirmInfoBarDelegate()) {
    // Only confirm infobars have a native bar. Others are logged and dismissed
    // once the manager has finished adding this one.
    LOG(WARNING) << "Clair: dismissing an infobar the native window can't "
                    "show (identifier "
                 << static_cast<int>(infobar->delegate()->GetIdentifier())
                 << ")";
    // Its tab may close, taking the infobar and its manager, before then.
    base::WeakPtr<infobars::InfoBar> weak_infobar = infobar->AsWeakPtr();
    dispatch_async(dispatch_get_main_queue(), ^{
      if (weak_infobar && weak_infobar->owner()) {
        weak_infobar->RemoveSelf();
      }
    });
    return;
  }
  InfobarChanged(infobar);
}

void ClairSpaceTabs::OnInfoBarRemoved(infobars::InfoBar* infobar,
                                      bool animate) {
  InfobarChanged(infobar);
}

void ClairSpaceTabs::OnInfoBarReplaced(infobars::InfoBar* old_infobar,
                                       infobars::InfoBar* new_infobar) {
  InfobarChanged(new_infobar);
}

void ClairSpaceTabs::OnManagerWillBeDestroyed(
    infobars::InfoBarManager* manager) {
  if (infobar_observations_.IsObservingSource(manager)) {
    infobar_observations_.RemoveObservation(manager);
  }
}

// --- The host's Space calls ----------------------------------------

namespace clair {

namespace {

NSHashTable<id<ClairSpacesObserver>>* Observers() {
  static NSHashTable<id<ClairSpacesObserver>>* observers =
      [NSHashTable weakObjectsHashTable];
  return observers;
}

// Pushes each container's pins once per run-loop turn, after the tab lists.
class PinPusher : public ClairPinStore::Observer {
 public:
  static PinPusher* Get() {
    static base::NoDestructor<PinPusher> pusher;
    return pusher.get();
  }

  PinPusher() { ClairPinStore::Get()->AddObserver(this); }

  void Changed(const PinContainer& container) {
    pending_.insert(container.Section());
    if (posted_) {
      return;
    }
    posted_ = true;
    base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE, base::BindOnce([] { PinPusher::Get()->Flush(); }));
  }

  void Flush() {
    posted_ = false;
    std::set<PinContainer> pending = std::move(pending_);
    pending_.clear();
    for (const PinContainer& container : pending) {
      if (container.is_favorites()) {
        // Favorites and favorited splits.
        NSArray<id<ClairPinnedItem>>* items =
            FavoriteItemSnapshots(container.profile);
        for (id<ClairSpacesObserver> observer in Observers().allObjects) {
          [observer favoritesDidChange:items
                             ofProfile:base::SysUTF8ToNSString(container.profile)];
        }
        continue;
      }
      // A Space's pinned items, folders included.
      NSArray<id<ClairPinnedItem>>* items = PinnedItemSnapshots(container.space);
      for (id<ClairSpacesObserver> observer in Observers().allObjects) {
        [observer pinnedItemsDidChange:items
                               inSpace:base::SysUTF8ToNSString(container.space)];
      }
    }
  }

  // ClairPinStore::Observer:
  void OnPinsChanged(const PinContainer& container) override {
    Changed(container);
  }

 private:
  std::set<PinContainer> pending_;
  bool posted_ = false;
};

void FlushPins() {
  PinPusher::Get()->Flush();
}

// Tells the observers when the store changes.
class StoreWatcher : public ClairSpaceStore::Observer {
 public:
  StoreWatcher() { ClairSpaceStore::Get()->AddObserver(this); }

  // ClairSpaceStore::Observer:
  void OnSpacesChanged() override {
    KeepLastUsedProfileOnASpace();
    NSArray<id<ClairSpace>>* spaces = SpaceSnapshots();
    for (id<ClairSpacesObserver> observer in Observers().allObjects) {
      [observer spacesDidChange:spaces];
    }
  }
};

}  // namespace

bool IsPlayingOrCapturing(content::WebContents* contents) {
  return contents && (contents->IsCurrentlyAudible() ||
                      CaptureIndicatorsOf(contents) != ClairTabIndicatorsNone);
}

ClairTabID TabIDOf(content::WebContents* contents) {
  tabs::TabInterface* tab =
      contents ? tabs::TabInterface::MaybeGetFromContents(contents) : nullptr;
  return tab ? tab->GetHandle().raw_value() : ClairTabIDNone;
}

NSInteger InfobarIDOf(const infobars::InfoBar* infobar) {
  return reinterpret_cast<NSInteger>(infobar);
}

void AddSpacesObserver(id<ClairSpacesObserver> observer) {
  static base::NoDestructor<StoreWatcher> watcher;
  PinPusher::Get();
  ClairProfiles::Get()->Start();
  [Observers() addObject:observer];
}

void NotifySidebarRecords() {
  for (id<ClairSpacesObserver> observer in Observers().allObjects) {
    if ([observer respondsToSelector:@selector(sidebarRecordsDidChange)]) {
      [observer sidebarRecordsDidChange];
    }
  }
}

void NotifyProfiles(NSArray<id<ClairProfile>>* profiles) {
  for (id<ClairSpacesObserver> observer in Observers().allObjects) {
    [observer profilesDidChange:profiles];
  }
}

void NotifyContentBlocking() {
  for (id<ClairSpacesObserver> observer in Observers().allObjects) {
    [observer contentBlockingDidChange];
  }
}

void KeepLastUsedProfileOnASpace() {
  ProfileManager* manager = g_browser_process->profile_manager();
  if (!manager) {
    return;
  }
  ClairSpaceStore* store = ClairSpaceStore::Get();
  const std::string last_used =
      manager->GetLastUsedProfileDir().BaseName().AsUTF8Unsafe();
  if (store->SpaceCountOf(last_used) > 0) {
    return;
  }
  const std::string profile = store->ProfileOf(store->last_space());
  if (!profile.empty()) {
    profiles::SetLastUsedProfile(base::FilePath::FromUTF8Unsafe(profile));
  }
}

NSArray<id<ClairSpace>>* SpaceSnapshots() {
  NSMutableArray<id<ClairSpace>>* spaces = [NSMutableArray array];
  for (const Space& space : ClairSpaceStore::Get()->spaces()) {
    [spaces addObject:[[ClairChromiumSpace alloc] initWithSpace:space]];
  }
  return spaces;
}

NSArray<id<ClairTab>>* TabsInSpace(const std::string& space) {
  NSMutableArray<id<ClairTab>>* tabs = [NSMutableArray array];
  for (ClairSpaceTabs* lists : ClairSpaceTabs::All()) {
    [tabs addObjectsFromArray:lists->Snapshots(space)];
  }
  return tabs;
}

void NotifyTabsInSpace(const std::string& space) {
  if (Observers().count == 0) {
    return;
  }
  NSArray<id<ClairTab>>* tabs = TabsInSpace(space);
  NSString* space_id = base::SysUTF8ToNSString(space);
  for (id<ClairSpacesObserver> observer in Observers().allObjects) {
    [observer tabsDidChange:tabs inSpace:space_id];
  }
}

void NotifyTab(id<ClairTab> tab) {
  for (id<ClairSpacesObserver> observer in Observers().allObjects) {
    [observer tabDidChange:tab];
  }
}

void NotifyProtectedMediaRequest(content::WebContents* contents) {
  tabs::TabInterface* tab = tabs::TabInterface::MaybeGetFromContents(contents);
  if (!tab || Observers().count == 0) {
    return;
  }
  ClairSpaceTabs* lists = ClairSpaceTabs::ForProfile(
      Profile::FromBrowserContext(contents->GetBrowserContext()));
  if (!lists || !lists->IsListed(tab)) {
    return;
  }
  id<ClairTab> snapshot = lists->Snapshot(contents);
  for (id<ClairSpacesObserver> observer in Observers().allObjects) {
    [observer tabDidRequestProtectedMedia:snapshot];
  }
}

namespace {

// Closes the tabs of a deleted Space in every window, each with its
// leave-page confirmation, and removes it.
void CloseTabsOfDeletedSpace(const std::string& space,
                             const std::string& neighbour) {
  ClairSpaceStore* store = ClairSpaceStore::Get();
  if (!store->Contains(space)) {
    return;
  }
  for (ClairSpaceTabs* lists : ClairSpaceTabs::All()) {
    if (!lists->is_regular()) {
      continue;
    }
    std::vector<tabs::TabHandle> handles;
    for (tabs::TabInterface* tab : lists->PinnedTabsIn(space)) {
      handles.push_back(tab->GetHandle());
    }
    for (tabs::TabInterface* tab : lists->TabsIn(space)) {
      handles.push_back(tab->GetHandle());
    }
    for (const tabs::TabHandle& handle : handles) {
      tabs::TabInterface* tab = handle.Get();
      ClairBrowserWindow* window =
          tab ? ClairBrowserWindow::FromWebContents(tab->GetContents())
              : nullptr;
      TabStripModel* strip =
          window ? window->browser()->tab_strip_model() : nullptr;
      const int strip_index =
          strip ? strip->GetIndexOfTab(tab) : TabStripModel::kNoTab;
      if (strip_index != TabStripModel::kNoTab) {
        strip->CloseWebContentsAt(
            strip_index, TabCloseTypes::CLOSE_USER_GESTURE |
                             TabCloseTypes::CLOSE_CREATE_HISTORICAL_TAB);
      }
    }
  }
  if (store->last_space() == space) {
    store->SetLastSpace(neighbour);
  }
  if (store->Remove(space)) {
    for (ClairSpaceTabs* lists : ClairSpaceTabs::All()) {
      lists->SpaceRemoved(space, neighbour);
    }
    // Its pinned tabs go, for good; a tab still bound to one, as one whose
    // leave-page confirmation is up, joins the neighbour's Today tabs.
    ClairPinStore::Get()->RemoveContainer(PinContainer::OfSpace(space));
  }
}

// Opens `url` as a tab of `space`, at `rank` in its list, in `window`'s strip,
// without activating it. Chromium counts it as looked at now, or at
// `last_active` when given.
tabs::TabInterface* OpenTabInSpace(ClairBrowserWindow* window,
                                   const GURL& url,
                                   const std::string& space,
                                   int rank,
                                   const std::string& pin = std::string(),
                                   const TabLook& look = TabLook(),
                                   base::Time last_active = base::Time()) {
  Profile* profile = window->browser()->GetProfile();
  content::WebContents::CreateParams create_params(profile);
  create_params.last_active_time = last_active;
  std::unique_ptr<content::WebContents> contents =
      content::WebContents::Create(create_params);
  // Its Space and place, before it joins the strip, as a restored tab's, and
  // the pin it's bound to.
  ClairSpaceTabs::SetRestoredTag(contents.get(), space, rank);
  if (!pin.empty() || look != TabLook()) {
    ClairSpaceTabs::SetRestoredPinTag(contents.get(), pin, look);
  }
  contents->GetController().LoadURL(
      url.is_valid() ? url : GURL(chrome::kChromeUINewTabURL),
      content::Referrer(), ui::PAGE_TRANSITION_AUTO_TOPLEVEL, std::string());
  content::WebContents* raw = contents.get();
  TabStripModel* strip = window->browser()->tab_strip_model();
  strip->InsertWebContentsAt(strip->count(), std::move(contents),
                             AddTabTypes::ADD_NONE);
  return tabs::TabInterface::MaybeGetFromContents(raw);
}

// Closes `row` and its Peek at once, without their pages asking before leaving.
// A window with a still of it shows no tab.
void CloseReopened(tabs::TabHandle handle) {
  tabs::TabInterface* row = handle.Get();
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(row);
  if (!row || !holder) {
    return;
  }
  for (ClairBrowserWindow* window : ClairBrowserWindow::All()) {
    window->DropPendingTakeOf(row);
  }
  TabStripModel* strip = holder->browser()->tab_strip_model();
  std::vector<tabs::TabHandle> family;
  if (holder->peeks()) {
    if (tabs::TabInterface* peek = holder->peeks()->PeekOf(row)) {
      family.push_back(peek->GetHandle());
    }
  }
  family.push_back(handle);
  for (const tabs::TabHandle& member : family) {
    tabs::TabInterface* tab = member.Get();
    const int index = tab ? strip->GetIndexOfTab(tab) : TabStripModel::kNoTab;
    if (index != TabStripModel::kNoTab) {
      strip->DetachAndDeleteWebContentsAt(index);
    }
  }
}

// Each group showing `space` on a member of another profile than the Space's
// switches to its member for the Space's profile.
void SwapGroupsShowing(const std::string& space) {
  const std::string profile = ClairSpaceStore::Get()->ProfileOf(space);
  for (ClairWindowGroup* group : ClairWindowGroup::RegularByActivation()) {
    ClairBrowserWindow* shown = group->shown();
    if (shown && group->shown_space() == space &&
        ClairProfiles::IDOf(shown->browser()->GetProfile()) != profile) {
      group->ShowSpaceInNewProfile();
    }
  }
}

// Reopens each of `rows`, in order, as a tab of `space` in its window group's
// member for the Space's profile, from `first_rank` on, and closes the
// originals. In a window that showed one of them, the tab reopened from it
// becomes active, and the group shows its member. Two rows that were a split's
// panes are a split again, with its ratio and the pane focused last focused.
// With `from`, a blank window holding them, they reopen in `into` instead, which
// comes forward, and `from` closes.
void ReopenInProfile(std::vector<tabs::TabHandle> rows,
                     const std::string& space,
                     int first_rank,
                     base::WeakPtr<ClairBrowserWindow> from = nullptr,
                     base::WeakPtr<ClairWindowGroup> into = nullptr) {
  ClairSpaceStore* store = ClairSpaceStore::Get();
  const std::string profile = store->ProfileOf(space);
  ClairProfiles::Get()->Load(
      profile,
      base::BindOnce(
          [](std::vector<tabs::TabHandle> rows, std::string space,
             int first_rank, bool all_tabs,
             base::WeakPtr<ClairBrowserWindow> from,
             base::WeakPtr<ClairWindowGroup> into, Profile* loaded) {
            if (!loaded || !ClairSpaceStore::Get()->Contains(space) ||
                (all_tabs && (!from || !into))) {
              return;
            }
            struct SplitPanes {
              tabs::TabHandle lead;
              tabs::TabHandle trail;
              double ratio;
              // (split-view spec, "Naming a split")
              std::string name;
            };
            std::vector<SplitPanes> splits;
            // The pane of each that isn't the one focused last.
            std::set<tabs::TabHandle> unfocused;
            for (const tabs::TabHandle& handle : rows) {
              tabs::TabInterface* partner = ClairSplits::PartnerOf(handle.Get());
              if (partner && ClairSplits::IsLeading(handle.Get()) &&
                  std::ranges::find(rows, partner->GetHandle()) != rows.end()) {
                ClairSpaceTabs* lists =
                    ClairSpaceTabs::ForWebContents(handle.Get()->GetContents());
                splits.push_back(
                    {handle, partner->GetHandle(),
                     ClairSplits::RatioOf(handle.Get()),
                     lists ? lists->SplitNameOf(handle.Get()) : std::string()});
                unfocused.insert(ClairSplits::LastFocusedPane(handle.Get()) ==
                                         partner
                                     ? handle
                                     : partner->GetHandle());
              }
            }
            // Each row's reopened tab. The profile is loaded, so each member
            // comes at once and this is complete after the loop.
            auto reopened_of = base::MakeRefCounted<
                base::RefCountedData<std::map<tabs::TabHandle, tabs::TabHandle>>>();
            const std::string profile = ClairProfiles::IDOf(loaded);
            // What each window shows now: the first row to reopen swaps every
            // window showing the Space, and hides what the others show. A split
            // is shown by its focused pane.
            std::set<tabs::TabHandle> shown_rows;
            for (const tabs::TabHandle& handle : rows) {
              ClairBrowserWindow* holder =
                  ClairBrowserWindow::HolderOf(handle.Get());
              if (holder && holder->IsActiveRow(handle.Get()) &&
                  !holder->IsHiddenMember() && !unfocused.contains(handle)) {
                shown_rows.insert(handle);
              }
            }
            if (all_tabs) {
              if (shown_rows.empty()) {
                shown_rows.insert(rows.front());
              }
              // So that no other of its tabs shows as each closes.
              from->ShowNoTab(/*command_bar=*/false);
            }
            // When a split's other pane counts as looked at: before any of them
            // reopens (ClairSplits::LastFocusedPane).
            const base::Time before = base::Time::Now() - base::Microseconds(1);
            int rank = first_rank;
            for (const tabs::TabHandle& handle : rows) {
              tabs::TabInterface* row = handle.Get();
              ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(row);
              ClairWindowGroup* group = all_tabs ? into.get()
                                        : holder ? ClairWindowGroup::Of(holder)
                                                 : nullptr;
              if (!row || !holder || !group) {
                continue;
              }
              const bool shown = shown_rows.contains(handle);
              const std::string previous = group->shown_space();
              const GURL url = row->GetContents()->GetVisibleURL();
              const int this_rank = rank++;
              // A bound tab reopens bound to its pin, and a tab keeps its name
              // and icon.
              ClairSpaceTabs* lists =
                  ClairSpaceTabs::ForWebContents(row->GetContents());
              std::string pin = lists ? lists->PinOf(row) : std::string();
              // A Today tab another Mac pinned here binds to that pin.
              if (const Pin* record = ClairPinStore::Get()->Find(
                      ClairSpaceTabs::RecordIDOf(row->GetContents()));
                  pin.empty() && record && !BoundTabOf(record->id) &&
                  ClairPinStore::Get()->ProfileOf(*record) == profile) {
                pin = record->id;
              }
              const TabLook look =
                  lists && pin.empty() ? lists->LookOf(row) : TabLook();
              // The profile is loaded, so the member comes at once.
              group->EnsureMember(
                  profile,
                  base::BindOnce(
                      [](tabs::TabHandle handle, GURL url, std::string space,
                         int rank, bool shown, std::string previous,
                         std::string pin, TabLook look,
                         base::Time last_active,
                         base::WeakPtr<ClairBrowserWindow> holder,
                         scoped_refptr<base::RefCountedData<
                             std::map<tabs::TabHandle, tabs::TabHandle>>>
                             reopened_of,
                         ClairBrowserWindow* member) {
                        if (!member) {
                          return;
                        }
                        // The original lets go of its pin first, so the
                        // reopened tab binds to it.
                        if (tabs::TabInterface* row = handle.Get();
                            row && !pin.empty()) {
                          if (ClairSpaceTabs* lists =
                                  ClairSpaceTabs::ForWebContents(
                                      row->GetContents());
                              lists && !lists->PinOf(row).empty()) {
                            lists->UnbindForReopen(row);
                          }
                        }
                        tabs::TabInterface* reopened = OpenTabInSpace(
                            member, url, space, rank, pin, look, last_active);
                        if (reopened) {
                          reopened_of->data[handle] = reopened->GetHandle();
                          if (tabs::TabInterface* row = handle.Get()) {
                            ClairSpaceTabs::MoveRecordTag(
                                row->GetContents(), reopened->GetContents());
                          }
                        }
                        if (shown && reopened) {
                          ClairWindowGroup* group =
                              ClairWindowGroup::Of(member);
                          if (group && group->shown() != member) {
                            member->BeginSwapIn(previous, group->shown());
                          }
                          member->ActivateTab(reopened);
                          if (group) {
                            group->SwapTo(member, previous);
                          }
                        }
                        // Every other group showing the Space swaps to its
                        // member for the Space's profile too, before the
                        // original closes: its outgoing member, hidden, then
                        // shows no still of it to replace.
                        SwapGroupsShowing(space);
                        CloseReopened(handle);
                      },
                      handle, url, space, this_rank, shown, previous, pin,
                      look, unfocused.contains(handle) ? before : base::Time(),
                      holder->GetWeakPtr(), reopened_of));
            }
            for (const SplitPanes& split : splits) {
              auto lead = reopened_of->data.find(split.lead);
              auto trail = reopened_of->data.find(split.trail);
              if (lead == reopened_of->data.end() ||
                  trail == reopened_of->data.end()) {
                continue;
              }
              tabs::TabInterface* lead_tab = lead->second.Get();
              tabs::TabInterface* trail_tab = trail->second.Get();
              ClairBrowserWindow* window =
                  ClairBrowserWindow::HolderOf(lead_tab);
              if (lead_tab && trail_tab && window && window->splits() &&
                  window == ClairBrowserWindow::HolderOf(trail_tab)) {
                window->splits()->Make(lead_tab, trail_tab,
                                       /*other_leading=*/false, split.ratio,
                                       /*focus=*/nullptr);
                // A pinned split's name stays its record's; a Today split's
                // goes to the reopened panes.
                ClairSpaceTabs* lists =
                    ClairSpaceTabs::ForWebContents(lead_tab->GetContents());
                if (lists && lists->SplitNameOf(lead_tab) != split.name) {
                  lists->KeepSplitName(lead_tab, split.name);
                  lists->KeepSplitName(trail_tab, split.name);
                }
              }
            }
            if (all_tabs) {
              ClairSpaceTabs::ForProfile(loaded)->KeepFirst(
                  space, reopened_of->data.size());
              if (into && into->shown()) {
                into->shown()->Activate();
              }
              if (from) {
                from->CloseIfEmptied();
              }
            }
          },
          std::move(rows), space, first_rank, /*all_tabs=*/!!from,
          from, into));
}

}  // namespace

void DeleteSpace(const std::string& space) {
  ClairSpaceStore* store = ClairSpaceStore::Get();
  std::optional<size_t> index = store->IndexOf(space);
  if (!index || store->spaces().size() <= 1) {
    return;
  }
  // The Space before it, or the one after when it was first.
  const std::string neighbour =
      store->spaces()[*index > 0 ? *index - 1 : 1].id;
  // Each window showing it shows the neighbour first, which may be of another
  // profile, whose member may need its profile loaded.
  std::vector<ClairWindowGroup*> showing;
  for (ClairWindowGroup* group : ClairWindowGroup::RegularByActivation()) {
    if (group->shown_space() == space) {
      showing.push_back(group);
    }
  }
  // Its tabs close once every window showing it has moved on, which is at
  // once when none does.
  base::RepeatingClosure barrier = base::BarrierClosure(
      showing.size(),
      base::BindOnce(&CloseTabsOfDeletedSpace, space, neighbour));
  for (ClairWindowGroup* group : showing) {
    group->ShowSpace(neighbour,
                     base::BindOnce(
                         [](base::RepeatingClosure barrier, ClairBrowserWindow*) {
                           barrier.Run();
                         },
                         barrier));
  }
}

namespace {

// Once no window shows `space`: what is left in it moves to `rest`, and it goes.
void FinishRemovingSpace(const std::string& space,
                         const std::string& rest,
                         const std::string& neighbour) {
  ClairSpaceStore* store = ClairSpaceStore::Get();
  ClairPinStore* pins = ClairPinStore::Get();
  if (!store->Contains(space) || !store->Contains(rest) ||
      !store->Contains(neighbour)) {
    return;
  }
  const PinContainer end = PinContainer::OfSpace(rest);
  for (const std::string& child :
       pins->ChildrenOf(PinContainer::OfSpace(space))) {
    if (pins->FindFolder(child)) {
      MoveFolder(child, end, std::numeric_limits<size_t>::max());
      continue;
    }
    const std::vector<const Pin*> panes = pins->PinsOfSplit(child);
    MovePin(panes.empty() ? child : panes[0]->id, end,
            std::numeric_limits<size_t>::max());
  }
  std::vector<tabs::TabHandle> rows;
  for (ClairSpaceTabs* lists : ClairSpaceTabs::All()) {
    if (!lists->is_regular()) {
      continue;
    }
    for (tabs::TabInterface* tab : lists->TabsIn(space)) {
      rows.push_back(tab->GetHandle());
    }
  }
  // From the last, as each goes to the top. A Peek and a split's other pane
  // have moved with theirs by then.
  for (auto row = rows.rbegin(); row != rows.rend(); ++row) {
    if (tabs::TabInterface* tab = row->Get()) {
      MoveTabToSpace(tab, rest);
    }
  }
  if (store->last_space() == space) {
    store->SetLastSpace(neighbour);
  }
  if (store->Remove(space)) {
    for (ClairSpaceTabs* lists : ClairSpaceTabs::All()) {
      lists->SpaceRemoved(space, rest);
    }
    pins->RemoveContainer(PinContainer::OfSpace(space));
  }
}

}  // namespace

void RemoveSpaceKeepingItems(const std::string& space) {
  ClairSpaceStore* store = ClairSpaceStore::Get();
  std::optional<size_t> index = store->IndexOf(space);
  if (!index || store->spaces().size() <= 1) {
    return;
  }
  const std::string neighbour =
      store->spaces()[*index > 0 ? *index - 1 : 1].id;
  const std::string rest = store->spaces()[*index > 0 ? 0 : 1].id;
  std::vector<ClairWindowGroup*> showing;
  for (ClairWindowGroup* group : ClairWindowGroup::RegularByActivation()) {
    if (group->shown_space() == space) {
      showing.push_back(group);
    }
  }
  base::RepeatingClosure barrier = base::BarrierClosure(
      showing.size(),
      base::BindOnce(&FinishRemovingSpace, space, rest, neighbour));
  for (ClairWindowGroup* group : showing) {
    group->ShowSpace(neighbour,
                     base::BindOnce(
                         [](base::RepeatingClosure barrier, ClairBrowserWindow*) {
                           barrier.Run();
                         },
                         barrier));
  }
}

void MoveTabToSpace(tabs::TabInterface* tab, const std::string& space) {
  ClairSpaceTabs* lists =
      tab ? ClairSpaceTabs::ForWebContents(tab->GetContents()) : nullptr;
  ClairSpaceStore* store = ClairSpaceStore::Get();
  if (!lists || !lists->is_regular() || !store->Contains(space)) {
    return;
  }
  ClairBrowserWindow* window =
      ClairBrowserWindow::FromWebContents(tab->GetContents());
  // A Peek moves with its parent.
  if (window && window->peeks()) {
    if (tabs::TabInterface* parent = window->peeks()->ParentOf(tab)) {
      tab = parent;
    }
  }
  // A blank window's tabs move all at once (ReopenAllTabs, and
  // ClairBrowserWindow::HandAllTabsTo).
  if (lists->SpaceOf(tab) == space ||
      ClairSpaceTabs::IsBlankSpace(lists->SpaceOf(tab))) {
    return;
  }
  // A pinned tab moves with its pin, to the end of the other Space's pinned
  // tabs.
  if (const std::string pin = lists->PinOf(tab); !pin.empty()) {
    MovePin(pin, PinContainer::OfSpace(space),
            std::numeric_limits<size_t>::max());
    return;
  }
  // A Today split moves whole, the other pane after this one. A pinned split's
  // page whose partner a Today tab replaced stays with its pin, and the split
  // ends.
  tabs::TabInterface* partner = ClairSplits::PartnerOf(tab);
  const bool whole_split = partner && lists->PinOf(partner).empty() &&
                           lists->SpaceOf(partner) == lists->SpaceOf(tab);
  // A page can't change profile; it reopens at the top of the other Space, in
  // its profile, a Today split as a split.
  if (store->ProfileOf(space) != ClairProfiles::IDOf(lists->profile())) {
    std::vector<tabs::TabHandle> rows{tab->GetHandle()};
    if (whole_split) {
      rows = {ClairSplits::PanesOf(tab)[0]->GetHandle(),
              ClairSplits::PanesOf(tab)[1]->GetHandle()};
    }
    ReopenInProfile(std::move(rows), space, /*first_rank=*/0);
    return;
  }
  // Another window with a still of it picks its next tab, as if the tab had
  // closed there.
  for (ClairBrowserWindow* other : ClairBrowserWindow::All()) {
    if (other != window && other->still_tab() == tab->GetHandle()) {
      other->StillTabClosed();
    }
  }
  const bool follows = window && window->IsActiveRow(tab);
  if (partner && !whole_split) {
    if (window && window->splits()) {
      window->splits()->Separate(tab);
    }
    partner = nullptr;
  }
  lists->SetSpace(tab, space);
  if (partner) {
    lists->SetSpace(partner, space);
  }
  // The window follows its active tab, which stays active.
  if (follows) {
    window->FollowActiveTab();
  }
}

void ReopenAllTabs(ClairBrowserWindow* window,
                   const std::string& space,
                   base::WeakPtr<ClairWindowGroup> group) {
  std::vector<tabs::TabHandle> rows;
  for (tabs::TabInterface* row : window->TodayRows()) {
    const std::vector<tabs::TabInterface*> panes = ClairSplits::PanesOf(row);
    if (panes.empty()) {
      rows.push_back(row->GetHandle());
    }
    for (tabs::TabInterface* pane : panes) {
      rows.push_back(pane->GetHandle());
    }
  }
  ReopenInProfile(std::move(rows), space, /*first_rank=*/0,
                  window->GetWeakPtr(), group);
}

void SetSpaceProfile(const std::string& space, const std::string& profile) {
  ClairSpaceStore* store = ClairSpaceStore::Get();
  const std::string old_profile = store->ProfileOf(space);
  if (old_profile.empty() || old_profile == profile ||
      !store->SetProfile(space, profile)) {
    return;
  }
  // Every tab of the Space, in its order, Peeks left out: the open pinned tabs,
  // which reopen bound to their pins, then the Today tabs.
  std::vector<tabs::TabHandle> rows;
  for (ClairSpaceTabs* lists : ClairSpaceTabs::All()) {
    if (!lists->is_regular() ||
        ClairProfiles::IDOf(lists->profile()) != old_profile) {
      continue;
    }
    for (tabs::TabInterface* tab : lists->PinnedTabsIn(space)) {
      rows.push_back(tab->GetHandle());
    }
    for (tabs::TabInterface* tab : lists->TabsIn(space)) {
      ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab);
      if (holder && holder->peeks() && holder->peeks()->ParentOf(tab)) {
        continue;
      }
      rows.push_back(tab->GetHandle());
    }
  }
  if (rows.empty()) {
    // No tab to reopen, but a window may still show the Space.
    ClairProfiles::Get()->Load(
        profile, base::BindOnce(
                     [](std::string space, Profile* loaded) {
                       if (loaded && ClairSpaceStore::Get()->Contains(space)) {
                         SwapGroupsShowing(space);
                       }
                     },
                     space));
    return;
  }
  ReopenInProfile(std::move(rows), space, /*first_rank=*/0);
}

// --- Pins ---

tabs::TabInterface* BoundTabOf(std::string_view pin) {
  for (ClairSpaceTabs* lists : ClairSpaceTabs::All()) {
    if (tabs::TabInterface* tab = lists->BoundTab(pin)) {
      return tab;
    }
  }
  return nullptr;
}

namespace {

id<ClairPin> PinSnapshotOf(const Pin& pin) {
  for (ClairSpaceTabs* lists : ClairSpaceTabs::All()) {
    if (lists->BoundTab(pin.id)) {
      return lists->PinSnapshot(pin);
    }
  }
  // A split's pin may be listed for the other one's page.
  const Pin* partner = ClairPinStore::Get()->PartnerOf(pin.id);
  ClairSpaceTabs* lists = nullptr;
  for (ClairSpaceTabs* candidate : ClairSpaceTabs::All()) {
    if (partner && candidate->BoundTab(partner->id)) {
      lists = candidate;
    }
  }
  return [[ClairChromiumPin alloc] initWithPin:pin
                                          tabs:@[]
                                 isAtPinnedURL:YES
                                      isListed:lists && lists->IsPinListed(pin)];
}

}  // namespace

NSArray<id<ClairPin>>* PinSnapshots(const PinContainer& container) {
  NSMutableArray<id<ClairPin>>* pins = [NSMutableArray array];
  for (const Pin* pin : ClairPinStore::Get()->PinsIn(container)) {
    [pins addObject:PinSnapshotOf(*pin)];
  }
  return pins;
}

namespace {

// A container's items as snapshots, in order: its pins, splits and folders,
// each with its own items.
NSArray<id<ClairPinnedItem>>* ItemSnapshots(const PinContainer& container) {
  NSMutableArray<id<ClairPinnedItem>>* items = [NSMutableArray array];
  ClairPinStore* store = ClairPinStore::Get();
  // `id` is Objective-C's type here, so the child's ID is `child`.
  for (const std::string& child : store->ChildrenOf(container)) {
    if (const Pin* pin = store->Find(child)) {
      [items addObject:[[ClairChromiumPinnedItem alloc]
                           initWithPin:PinSnapshotOf(*pin)
                                 split:nil
                                folder:nil]];
    } else if (const PinnedSplit* split = store->FindSplit(child)) {
      NSMutableArray<id<ClairPin>>* pins = [NSMutableArray array];
      for (const Pin* pane : store->PinsOfSplit(child)) {
        [pins addObject:PinSnapshotOf(*pane)];
      }
      [items addObject:[[ClairChromiumPinnedItem alloc]
                           initWithPin:nil
                                 split:[[ClairChromiumPinnedSplit alloc]
                                           initWithSplit:*split
                                                    pins:pins]
                                folder:nil]];
    } else if (const Folder* folder = store->FindFolder(child)) {
      [items addObject:[[ClairChromiumPinnedItem alloc]
                           initWithPin:nil
                                 split:nil
                                folder:[[ClairChromiumFolder alloc]
                                           initWithFolder:*folder
                                                    items:ItemSnapshots(
                                                              folder->Contents())]]];
    }
  }
  return items;
}

}  // namespace

NSArray<id<ClairPinnedItem>>* PinnedItemSnapshots(const std::string& space) {
  return ItemSnapshots(PinContainer::OfSpace(space));
}

NSArray<id<ClairPinnedItem>>* FavoriteItemSnapshots(const std::string& profile) {
  return ItemSnapshots(PinContainer::OfProfile(profile));
}

void PinsChanged(const PinContainer& container) {
  if (container.space.empty() && container.profile.empty()) {
    return;
  }
  PinPusher::Get()->Changed(container);
}

void UpdateWindowTitles() {
  for (ClairBrowserWindow* window : ClairBrowserWindow::All()) {
    window->UpdateTitleBar();
  }
}

void PinTab(tabs::TabInterface* tab,
            const std::string& folder,
            size_t index,
            bool favorite) {
  ClairSpaceTabs* lists =
      tab ? ClairSpaceTabs::ForWebContents(tab->GetContents()) : nullptr;
  if (!lists || !lists->is_regular()) {
    return;
  }
  const std::string space = lists->SpaceOf(tab);
  if (!lists->IsUserSpace(space) || !lists->PinOf(tab).empty()) {
    return;
  }
  // Into a folder of its Space; the store refuses one of another Space.
  const PinContainer container =
      favorite ? PinContainer::OfProfile(ClairProfiles::IDOf(lists->profile()))
      : folder.empty() ? PinContainer::OfSpace(space)
                       : PinContainer::OfFolder(space, folder);
  // A split of two Today tabs is pinned as one; one with a pinned split's page,
  // whose partner a Today tab replaced, isn't.
  if (tabs::TabInterface* partner = ClairSplits::PartnerOf(tab)) {
    if (!lists->PinOf(partner).empty() || lists->SpaceOf(partner) != space) {
      return;
    }
    tabs::TabInterface* lead = ClairSplits::IsLeading(tab) ? tab : partner;
    lists->PinSplit(lead, lead == tab ? partner : tab, container, index);
    return;
  }
  lists->PinTab(tab, container, index);
}

void JoinPinnedSplit(const std::string& pin) {
  ClairPinStore* store = ClairPinStore::Get();
  const Pin* record = store->Find(pin);
  const PinnedSplit* split = record ? store->FindSplit(record->split) : nullptr;
  const std::vector<const Pin*> panes =
      split ? store->PinsOfSplit(split->id) : std::vector<const Pin*>();
  if (panes.size() != 2) {
    return;
  }
  tabs::TabInterface* lead = BoundTabOf(panes[0]->id);
  tabs::TabInterface* trail = BoundTabOf(panes[1]->id);
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(lead);
  if (!lead || !trail || !holder || holder != ClairBrowserWindow::HolderOf(trail) ||
      !holder->splits() || ClairSplits::PartnerOf(lead) == trail ||
      lead->IsSplit() || trail->IsSplit()) {
    return;
  }
  holder->splits()->Make(lead, trail, /*other_leading=*/false, split->ratio,
                         /*focus=*/nullptr);
}

void SeparatePinnedSplit(const std::string& split) {
  ClairPinStore* store = ClairPinStore::Get();
  const std::vector<const Pin*> panes = store->PinsOfSplit(split);
  if (panes.size() != 2) {
    return;
  }
  tabs::TabInterface* lead = BoundTabOf(panes[0]->id);
  tabs::TabInterface* trail = BoundTabOf(panes[1]->id);
  store->SeparateSplit(split);
  if (lead && ClairSplits::PartnerOf(lead) == trail) {
    if (ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(lead)) {
      holder->splits()->Separate(lead);
    }
  }
}

namespace {

// The bound tab of a pin that moved within its profile follows it: it keeps its
// page, and its window follows it when it's the active row.
void BoundTabMoved(tabs::TabHandle handle, const Pin* record) {
  tabs::TabInterface* bound = handle.Get();
  if (!bound || !record) {
    return;
  }
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(bound);
  // A pinned tab that left a Space leaves the stills of it there.
  if (!record->container.is_favorites()) {
    for (ClairBrowserWindow* other : ClairBrowserWindow::All()) {
      if (other != holder && other->still_tab() == handle &&
          other->shown_space() != record->container.space) {
        other->StillTabClosed();
      }
    }
  }
  if (holder && holder->IsActiveRow(bound)) {
    holder->FollowActiveTab();
  }
}

// Closes the page of an item that is another profile's favorite now. A page
// can't change profile, and a favorite has no Space for a window to follow it
// to: the favorite opens it again there.
void ClosePageOfFavorite(tabs::TabHandle handle) {
  tabs::TabInterface* tab = handle.Get();
  ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab);
  ClairSpaceTabs* lists =
      tab ? ClairSpaceTabs::ForWebContents(tab->GetContents()) : nullptr;
  if (!holder || !lists) {
    return;
  }
  if (!lists->PinOf(tab).empty()) {
    lists->UnbindForReopen(tab);
  }
  if (holder->IsActiveRow(tab)) {
    holder->ShowNoTab(/*command_bar=*/false);
  }
  CloseReopened(handle);
}

// The tabs of `pins`, which moved together from `old_profile` to `space`, or to
// the favorites when it's empty, follow them. In another profile they reopen
// there, bound to their pins, all at once, so a split's are a split again.
void BoundTabsMoved(
    const std::vector<std::pair<std::string, tabs::TabHandle>>& pins,
    const std::string& space,
    const std::string& old_profile) {
  ClairPinStore* store = ClairPinStore::Get();
  std::vector<tabs::TabHandle> reopening;
  for (const auto& [pin, handle] : pins) {
    const Pin* record = store->Find(pin);
    if (record && store->ProfileOf(*record) != old_profile) {
      if (space.empty()) {
        ClosePageOfFavorite(handle);
      } else if (handle.Get()) {
        reopening.push_back(handle);
      }
      continue;
    }
    BoundTabMoved(handle, record);
  }
  if (!reopening.empty()) {
    ReopenInProfile(std::move(reopening), space, /*first_rank=*/0);
  }
}

// `pins` moved from under the closed folder `from`, or none, to `to`. A closed
// folder they weren't under lists those a window shows, not the ones shown
// before they came.
void KeepShownUnder(const std::vector<std::string>& pins,
                    const std::string& from,
                    const PinContainer& to) {
  ClairPinStore* store = ClairPinStore::Get();
  const std::string closed = store->ClosedFolderAround(to);
  if (closed.empty() || closed == from) {
    return;
  }
  for (const std::string& pin : pins) {
    store->SetShown(pin, IsShownInAWindow(BoundTabOf(pin)));
  }
}

}  // namespace

void MovePin(const std::string& pin, const PinContainer& to, size_t index) {
  ClairPinStore* store = ClairPinStore::Get();
  const Pin* record = store->Find(pin);
  if (!record) {
    return;
  }
  const std::string old_closed = store->ClosedFolderAround(record->container);
  const std::string old_profile = store->ProfileOf(*record);
  // A pinned split's pins move together.
  std::vector<std::pair<std::string, tabs::TabHandle>> moved;
  std::vector<std::string> ids = {pin};
  if (!record->split.empty()) {
    ids.clear();
    for (const Pin* pane : store->PinsOfSplit(record->split)) {
      ids.push_back(pane->id);
    }
  }
  for (const std::string& id : ids) {
    tabs::TabInterface* bound = BoundTabOf(id);
    moved.emplace_back(id, bound ? bound->GetHandle() : tabs::TabHandle::Null());
  }
  if (!store->Move(pin, to, index)) {
    return;
  }
  KeepShownUnder(ids, old_closed, to);
  BoundTabsMoved(moved, to.space, old_profile);
}

void ApplyPinRecords(std::vector<Folder> folders,
                     std::vector<PinnedSplit> splits,
                     std::vector<Pin> pins) {
  ClairPinStore* store = ClairPinStore::Get();
  struct Bound {
    std::string pin;
    tabs::TabHandle tab;
    std::string profile;
    PinContainer container;
  };
  std::vector<Bound> bound;
  for (const Pin* pin : store->All()) {
    if (tabs::TabInterface* tab = BoundTabOf(pin->id)) {
      bound.push_back({pin->id, tab->GetHandle(), store->ProfileOf(*pin),
                       pin->container});
    }
  }
  std::vector<std::string> added;
  for (const Pin& pin : pins) {
    if (!store->Find(pin.id)) {
      added.push_back(pin.id);
    }
  }
  store->ApplyRecords(std::move(folders), std::move(splits), std::move(pins));
  // Those that went to another profile reopen there, by where they went and
  // came from, so that a split's two are a split again.
  std::map<std::pair<std::string, std::string>,
           std::vector<std::pair<std::string, tabs::TabHandle>>>
      moved;
  for (const Bound& each : bound) {
    const Pin* record = store->Find(each.pin);
    if (record && record->container != each.container) {
      moved[{record->container.space, each.profile}].emplace_back(each.pin,
                                                                  each.tab);
    }
  }
  // A Today tab another Mac pinned stays open, as the pin's, or moves with it
  // to the pin's profile.
  for (const std::string& pin : added) {
    const Pin* record = store->Find(pin);
    tabs::TabInterface* tab = TabWithRecordID(pin);
    if (!record || !tab) {
      continue;
    }
    ClairSpaceTabs* lists = ClairSpaceTabs::ForWebContents(tab->GetContents());
    const std::string profile = ClairProfiles::IDOf(lists->profile());
    if (store->ProfileOf(*record) == profile) {
      lists->BindToPin(tab, pin);
    } else {
      moved[{record->container.space, profile}].emplace_back(pin,
                                                             tab->GetHandle());
    }
  }
  for (const auto& [places, tabs] : moved) {
    BoundTabsMoved(tabs, places.first, places.second);
  }
}

// --- Folders ---

void SetFolderOpen(const std::string& folder, bool open) {
  ClairPinStore* store = ClairPinStore::Get();
  std::set<std::string> shown;
  if (!open) {
    // Closed, it lists the tabs a window shows.
    for (const Pin* pin : store->PinsUnder(folder)) {
      if (IsShownInAWindow(BoundTabOf(pin->id))) {
        shown.insert(pin->id);
      }
    }
  }
  store->SetOpen(folder, open, shown);
}

void MoveFolder(const std::string& folder,
                const PinContainer& to,
                size_t index) {
  ClairPinStore* store = ClairPinStore::Get();
  const Folder* record = store->FindFolder(folder);
  if (!record) {
    return;
  }
  const std::string old_profile =
      ClairSpaceStore::Get()->ProfileOf(record->container.space);
  const std::string old_closed = store->ClosedFolderAround(record->container);
  // Those in it at every depth.
  std::vector<std::string> pins;
  std::vector<std::pair<std::string, tabs::TabHandle>> bound;
  for (const Pin* pin : store->PinsUnder(folder)) {
    pins.push_back(pin->id);
    if (tabs::TabInterface* tab = BoundTabOf(pin->id)) {
      bound.emplace_back(pin->id, tab->GetHandle());
    }
  }
  if (!store->Move(folder, to, index)) {
    return;
  }
  KeepShownUnder(pins, old_closed, to);
  // Its open pinned tabs move as Move to Space moves one.
  BoundTabsMoved(bound, to.space, old_profile);
}

void DuplicateFolder(const std::string& folder) {
  ClairPinStore::Get()->DuplicateFolder(folder);
}

void DeleteFolder(const std::string& folder) {
  ClairPinStore* store = ClairPinStore::Get();
  if (!store->FindFolder(folder)) {
    return;
  }
  std::vector<tabs::TabHandle> handles;
  for (const Pin* pin : store->PinsUnder(folder)) {
    if (tabs::TabInterface* tab = BoundTabOf(pin->id)) {
      handles.push_back(tab->GetHandle());
    }
  }
  // Removed before its tabs close, as one removal, so their own entries in the
  // recently closed list are the newer, and each brings the folder back with
  // it.
  store->RemoveFolder(folder, /*remember=*/true);
  for (const tabs::TabHandle& handle : handles) {
    tabs::TabInterface* tab = handle.Get();
    if (ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab)) {
      holder->CloseTab(tab);
    }
  }
}

void CloseTabsInFolder(const std::string& folder) {
  ClairPinStore* store = ClairPinStore::Get();
  // Close This Folder: each tab it lists through the close flow, as Clear
  // Today closes its tabs; the pins stay, and so do the pages it doesn't list.
  struct Closing {
    tabs::TabHandle tab;
    // A pinned split's open split, which closes as one: a pane closed alone
    // takes its pin out of the split.
    bool as_split = false;
  };
  std::vector<Closing> closing;
  std::set<std::string> splits;
  for (const Pin* pin : store->PinsUnder(folder)) {
    tabs::TabInterface* tab = BoundTabOf(pin->id);
    ClairSpaceTabs* lists =
        tab ? ClairSpaceTabs::ForWebContents(tab->GetContents()) : nullptr;
    if (!lists || !lists->IsPinListed(*pin)) {
      continue;
    }
    const Pin* partner = store->PartnerOf(pin->id);
    const bool as_split =
        partner && ClairSplits::PartnerOf(tab) &&
        ClairSplits::PartnerOf(tab) == BoundTabOf(partner->id);
    if (as_split && !splits.insert(pin->split).second) {
      continue;
    }
    closing.push_back({tab->GetHandle(), as_split});
  }
  for (const Closing& one : closing) {
    tabs::TabInterface* tab = one.tab.Get();
    ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab);
    if (!holder) {
      continue;
    }
    if (one.as_split) {
      holder->CloseSplit(tab);
    } else {
      holder->CloseTab(tab);
    }
  }
}

std::string TurnFolderIntoSpace(const std::string& folder) {
  ClairPinStore* store = ClairPinStore::Get();
  ClairSpaceStore* spaces = ClairSpaceStore::Get();
  const Folder* record = store->FindFolder(folder);
  if (!record) {
    return std::string();
  }
  const PinContainer contents = record->Contents();
  // After the last Space, named after the folder, without an icon, with its
  // Space's profile.
  const std::string created =
      spaces->Create(record->name, std::string(),
                     spaces->ProfileOf(contents.space));
  if (created.empty()) {
    return created;
  }
  // Its items become the new Space's pinned items, in order, with their tabs,
  // as Move to Space moves them; each folder brings what it holds.
  const PinContainer section = PinContainer::OfSpace(created);
  for (const std::string& child : store->ChildrenOf(contents)) {
    if (store->FindFolder(child)) {
      MoveFolder(child, section, std::numeric_limits<size_t>::max());
      continue;
    }
    // Either pin of a split moves both.
    const std::vector<const Pin*> panes = store->PinsOfSplit(child);
    MovePin(panes.empty() ? child : panes[0]->id, section,
            std::numeric_limits<size_t>::max());
  }
  store->RemoveFolder(folder, /*remember=*/false);
  return created;
}

void RemovePin(const std::string& pin) {
  ClairPinStore* store = ClairPinStore::Get();
  if (!store->Find(pin)) {
    return;
  }
  // A pinned split's pins go together, with their tabs.
  std::vector<tabs::TabHandle> handles;
  const Pin* record = store->Find(pin);
  std::vector<std::string> ids = {pin};
  if (!record->split.empty()) {
    ids.clear();
    for (const Pin* pane : store->PinsOfSplit(record->split)) {
      ids.push_back(pane->id);
    }
  }
  for (const std::string& id : ids) {
    if (tabs::TabInterface* bound = BoundTabOf(id)) {
      handles.push_back(bound->GetHandle());
    }
  }
  // Removed before its tab closes, so the tab's own entry in the recently
  // closed list is the newer, and brings the pin back with it.
  store->Remove(pin, /*remember=*/true);
  if (handles.size() == 2 &&
      ClairSplits::PartnerOf(handles[0].Get()) == handles[1].Get()) {
    if (ClairBrowserWindow* holder =
            ClairBrowserWindow::HolderOf(handles[0].Get())) {
      holder->CloseSplit(handles[0].Get());
    }
    return;
  }
  for (const tabs::TabHandle& handle : handles) {
    tabs::TabInterface* tab = handle.Get();
    if (ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(tab)) {
      holder->CloseTab(tab);
    }
  }
}

void ReturnToPinnedURL(const std::string& pin) {
  const Pin* record = ClairPinStore::Get()->Find(pin);
  tabs::TabInterface* tab = BoundTabOf(pin);
  if (!record || !tab) {
    return;
  }
  // A new navigation the browser starts, so Back returns.
  tab->GetContents()->GetController().LoadURL(
      record->url, content::Referrer(), ui::PAGE_TRANSITION_AUTO_BOOKMARK,
      std::string());
}

void ReplacePinnedURLWithCurrent(const std::string& pin) {
  ClairPinStore* store = ClairPinStore::Get();
  tabs::TabInterface* tab = BoundTabOf(pin);
  if (!store->Find(pin) || !tab) {
    return;
  }
  content::WebContents* contents = tab->GetContents();
  content::NavigationEntry* entry =
      contents->GetController().GetLastCommittedEntry();
  if (!entry || entry->IsInitialEntry()) {
    return;
  }
  store->SetURL(pin, entry->GetURL());
  if (!contents->GetTitle().empty()) {
    store->SetTitle(pin, base::UTF16ToUTF8(contents->GetTitle()));
  }
  if (auto* favicons = favicon::ContentFaviconDriver::FromWebContents(contents);
      favicons && favicons->FaviconIsValid() && !favicons->GetFavicon().IsEmpty()) {
    store->SetIcon(pin, favicons->GetFavicon().ToNSImage());
  }
}

void SetPinnedURL(const std::string& pin, const GURL& url) {
  ClairPinStore::Get()->SetURL(pin, url);
}

void SetPinName(const std::string& pin, const std::string& name) {
  std::string cleaned(base::TrimWhitespaceASCII(name, base::TRIM_ALL));
  ClairPinStore::Get()->SetName(pin, cleaned);
  UpdateWindowTitles();
}

void SetPinIcon(const std::string& pin, const std::string& icon) {
  ClairPinStore::Get()->SetCustomIcon(pin, icon);
}

namespace {

// When a page that opens for `pin`, a pane of `split`, counts as looked at: at
// `now` for the pane the split's record has focused, and otherwise just before
// the other pane's page, so that the split shows with that one focused
// (ClairSplits::LastFocusedPane).
base::Time LastActiveTimeInSplit(ClairSpaceTabs* lists,
                                 const Pin& pin,
                                 const PinnedSplit& split,
                                 base::Time now) {
  if (pin.split_index == split.focused_pane) {
    return now;
  }
  const Pin* other = ClairPinStore::Get()->PartnerOf(pin.id);
  tabs::TabInterface* tab = other ? lists->BoundTab(other->id) : nullptr;
  return (tab ? tab->GetLastActiveTime() : now) - base::Microseconds(1);
}

}  // namespace

void OpenPin(ClairBrowserWindow* window, const std::string& pin) {
  ClairSpaceTabs* lists = window ? window->space_tabs() : nullptr;
  ClairPinStore* store = ClairPinStore::Get();
  const Pin* record = store->Find(pin);
  if (!lists || !window->ShowsSpaces() || !record ||
      store->ProfileOf(*record) != ClairProfiles::IDOf(lists->profile())) {
    return;
  }
  // A pinned split opens each page that isn't open, and shows both as a split
  // with its ratio.
  if (const PinnedSplit* split = store->FindSplit(record->split)) {
    std::vector<tabs::TabHandle> panes;
    const base::Time now = base::Time::Now();
    for (const Pin* pane : store->PinsOfSplit(split->id)) {
      tabs::TabInterface* tab = lists->BoundTab(pane->id);
      if (!tab) {
        tab = OpenTabInSpace(window, pane->url, std::string(), -1, pane->id,
                             TabLook(),
                             LastActiveTimeInSplit(lists, *pane, *split, now));
      }
      if (tab) {
        panes.push_back(tab->GetHandle());
      }
    }
    if (panes.size() == 2) {
      window->ShowPinnedSplit(panes[0].Get(), panes[1].Get(), split->ratio);
    }
    return;
  }
  // One tab per pin.
  if (tabs::TabInterface* bound = lists->BoundTab(pin)) {
    window->ActivateRow(bound);
    return;
  }
  std::unique_ptr<content::WebContents> contents = content::WebContents::Create(
      content::WebContents::CreateParams(window->browser()->GetProfile()));
  ClairSpaceTabs::SetPendingPin(contents.get(), pin);
  contents->GetController().LoadURL(record->url, content::Referrer(),
                                    ui::PAGE_TRANSITION_AUTO_BOOKMARK,
                                    std::string());
  TabStripModel* strip = window->browser()->tab_strip_model();
  strip->InsertWebContentsAt(strip->count(), std::move(contents),
                             AddTabTypes::ADD_ACTIVE);
}

void Unpin(ClairBrowserWindow* window, const std::string& pin, int index) {
  ClairSpaceTabs* lists = window ? window->space_tabs() : nullptr;
  ClairPinStore* store = ClairPinStore::Get();
  const Pin* record = store->Find(pin);
  if (!lists || !window->ShowsSpaces() || !record ||
      store->ProfileOf(*record) != ClairProfiles::IDOf(lists->profile())) {
    return;
  }
  // A favorite becomes a Today tab of the Space the window shows.
  const std::string space = record->container.is_favorites()
                                ? window->shown_space()
                                : record->container.space;
  if (!ClairSpaceStore::Get()->Contains(space)) {
    return;
  }
  // A pinned split becomes a Today split, its pages opening when they aren't.
  if (const PinnedSplit* split = store->FindSplit(record->split)) {
    const double ratio = split->ratio;
    // Its name goes with its pages.
    const std::string split_name = split->name;
    std::vector<tabs::TabHandle> panes;
    std::vector<const Pin*> pins = store->PinsOfSplit(split->id);
    // A page that isn't open opens in the window of the one that is, so the
    // two can be a split.
    ClairBrowserWindow* home = window;
    for (const Pin* pane : pins) {
      if (ClairBrowserWindow* holder =
              ClairBrowserWindow::HolderOf(lists->BoundTab(pane->id))) {
        home = holder;
        break;
      }
    }
    // Before either page leaves its pin, which finds the other's.
    std::vector<base::Time> last_active;
    const base::Time now = base::Time::Now();
    for (const Pin* pane : pins) {
      last_active.push_back(LastActiveTimeInSplit(lists, *pane, *split, now));
    }
    for (size_t i = 0; i < pins.size(); ++i) {
      // The bridge may pass INT_MAX for the end.
      const int at = static_cast<int>(std::min<int64_t>(
          int64_t{index} + static_cast<int64_t>(i),
          std::numeric_limits<int>::max()));
      tabs::TabInterface* tab = lists->BoundTab(pins[i]->id);
      if (tab) {
        lists->UnbindToToday(tab, space, at);
      } else {
        tab = OpenTabInSpace(home, pins[i]->url, space, at, std::string(),
                             pins[i]->look, last_active[i]);
        // Unpinned, it's the same item in the sidebar's records, as in Unbind.
        if (tab) {
          ClairSpaceTabs::SetRecordTag(tab->GetContents(), pins[i]->id,
                                       std::string());
        }
        lists->TabOpened(tab);
      }
      if (tab) {
        lists->KeepSplitName(tab, split_name);
        panes.push_back(tab->GetHandle());
      }
    }
    store->Remove(pin, /*remember=*/false);
    tabs::TabInterface* lead = panes.size() == 2 ? panes[0].Get() : nullptr;
    tabs::TabInterface* trail = panes.size() == 2 ? panes[1].Get() : nullptr;
    ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(lead);
    // Both pages open in two windows come together in this one.
    if (lead && trail && holder != ClairBrowserWindow::HolderOf(trail) &&
        ClairSplits::PartnerOf(lead) != trail) {
      window->ShowPinnedSplit(lead, trail, ratio);
      return;
    }
    if (lead && trail && holder && ClairSplits::PartnerOf(lead) != trail &&
        !lead->IsSplit() && !trail->IsSplit()) {
      holder->splits()->Make(lead, trail, /*other_leading=*/false, ratio,
                             /*focus=*/nullptr);
    }
    if (holder && lead && holder->IsActiveRow(lead)) {
      holder->FollowActiveTab();
    }
    return;
  }
  if (tabs::TabInterface* bound = lists->BoundTab(pin)) {
    lists->UnbindToToday(bound, space, index);
    store->Remove(pin, /*remember=*/false);
    ClairBrowserWindow* holder = ClairBrowserWindow::HolderOf(bound);
    if (holder && holder->IsActiveRow(bound)) {
      holder->FollowActiveTab();
    }
    return;
  }
  // A pin without a page opens one, in the background.
  const GURL url = record->url;
  const TabLook look = record->look;
  store->Remove(pin, /*remember=*/false);
  tabs::TabInterface* opened =
      OpenTabInSpace(window, url, space, index, std::string(), look);
  if (opened) {
    ClairSpaceTabs::SetRecordTag(opened->GetContents(), pin, std::string());
  }
  lists->TabOpened(opened);
}

bool SplitPinWithTab(ClairBrowserWindow* window,
                     const std::string& pin,
                     tabs::TabInterface* tab,
                     bool tab_leading) {
  ClairSpaceTabs* lists = window ? window->space_tabs() : nullptr;
  ClairPinStore* store = ClairPinStore::Get();
  const Pin* record = store->Find(pin);
  if (!lists || !window->ShowsSpaces() || !window->splits() || !tab ||
      tab->IsSplit() || !record ||
      store->ProfileOf(*record) != ClairProfiles::IDOf(lists->profile()) ||
      ClairSpaceTabs::ForWebContents(tab->GetContents()) != lists) {
    return false;
  }
  const GURL url = record->url;
  // From here the pinned tab is a pane of the split, saved, whatever becomes
  // of its page.
  if (!lists->PinBeside(tab, pin, tab_leading)) {
    return false;
  }
  const tabs::TabHandle handle = tab->GetHandle();
  tabs::TabInterface* page = lists->BoundTab(pin);
  if (!page) {
    page = OpenTabInSpace(window, url, std::string(), -1, pin);
  }
  window->ShowPinnedSplit(tab_leading ? handle.Get() : page,
                          tab_leading ? page : handle.Get(), /*ratio=*/0.5);
  // The dropped tab's pane, whichever was focused last.
  if (tabs::TabInterface* dropped = handle.Get()) {
    window->ActivateTab(dropped);
  }
  return true;
}

bool RestoreRemovedPin(ClairBrowserWindow* window) {
  ClairSpaceTabs* lists = window ? window->space_tabs() : nullptr;
  if (!lists || !lists->is_regular()) {
    return false;
  }
  ClairPinStore* store = ClairPinStore::Get();
  const ClairPinStore::Removal* removal =
      store->NewestRemoval(ClairProfiles::IDOf(lists->profile()));
  if (!removal) {
    return false;
  }
  base::Time newest;
  if (sessions::TabRestoreService* service =
          TabRestoreServiceFactory::GetForProfile(window->browser()->GetProfile());
      service && !service->entries().empty()) {
    newest = service->entries().front()->timestamp;
  }
  // The newer of the two comes back.
  if (removal->time <= newest) {
    return false;
  }
  return store->Restore(removal);
}

bool HasRemovedPin(ClairBrowserWindow* window) {
  ClairSpaceTabs* lists = window ? window->space_tabs() : nullptr;
  return lists && lists->is_regular() &&
         ClairPinStore::Get()->NewestRemoval(
             ClairProfiles::IDOf(lists->profile()));
}

namespace {

// When `window`'s profile last closed something Restore Last Closed Tab
// brings back: a tab or window Chromium keeps, or a removed pin.
std::optional<base::Time> NewestClosed(ClairBrowserWindow* window) {
  ClairSpaceTabs* lists = window ? window->space_tabs() : nullptr;
  if (!lists || !lists->is_regular()) {
    return std::nullopt;
  }
  std::optional<base::Time> newest;
  if (sessions::TabRestoreService* service =
          TabRestoreServiceFactory::GetForProfile(lists->profile());
      service && !service->entries().empty()) {
    newest = service->entries().front()->timestamp;
  }
  if (const ClairPinStore::Removal* removal = ClairPinStore::Get()->NewestRemoval(
          ClairProfiles::IDOf(lists->profile()));
      removal && (!newest || removal->time > *newest)) {
    newest = removal->time;
  }
  return newest;
}

// The member of `window`'s group whose profile closed something last, or
// `window` itself.
ClairBrowserWindow* MemberToRestoreIn(ClairBrowserWindow* window) {
  ClairWindowGroup* group = ClairWindowGroup::Of(window);
  if (!group || !group->is_regular()) {
    return window;
  }
  ClairBrowserWindow* target = window;
  std::optional<base::Time> newest = NewestClosed(window);
  for (ClairBrowserWindow* member : group->members()) {
    if (member == window) {
      continue;
    }
    if (std::optional<base::Time> closed = NewestClosed(member);
        closed && (!newest || *closed > *newest)) {
      newest = closed;
      target = member;
    }
  }
  return target;
}

}  // namespace

bool RestoreLastClosed(ClairBrowserWindow* window) {
  // In a blank window with no other kind open, the last regular window's close
  // may be what closed last.
  if (window->is_blank() &&
      ClairWindowGroup::RestoreLastWindow(window->browser()->GetProfile())) {
    return true;
  }
  ClairBrowserWindow* target = MemberToRestoreIn(window);
  if (RestoreRemovedPin(target)) {
    return true;
  }
  if (target == window) {
    return false;
  }
  // The restored tab's context shows its browser, a hidden member, which
  // the group switches to (ClairBrowserWindow::Show()).
  chrome::RestoreTab(target->browser());
  return true;
}

bool CanRestoreLastClosed(ClairBrowserWindow* window) {
  ClairWindowGroup* group = ClairWindowGroup::Of(window);
  if (!group) {
    return HasRemovedPin(window);
  }
  if (window->is_blank() && ClairWindowGroup::CanReopenLastWindow()) {
    return true;
  }
  for (ClairBrowserWindow* member : group->members()) {
    if (NewestClosed(member)) {
      return true;
    }
  }
  return false;
}

bool IsOtherSite(const GURL& url, const GURL& current) {
  if (!url.is_valid() || !current.is_valid()) {
    return false;
  }
  // As in Arc: another host is another site, subdomains and "www." included;
  // another port isn't.
  return url.scheme() != current.scheme() ||
         url.host() != current.host();
}

bool LeavesFavorite(ClairBrowserWindow* window, const GURL& url) {
  ClairSpaceTabs* lists = window ? window->space_tabs() : nullptr;
  tabs::TabInterface* active =
      window ? window->browser()->tab_strip_model()->GetActiveTab() : nullptr;
  // A favorited split's pane loads it in place, as Arc's does. A favorite's
  // page is in no other split.
  return lists && active && lists->IsFavoriteTab(active) &&
         !active->IsSplit() &&
         IsOtherSite(url, active->GetContents()->GetLastCommittedURL());
}

}  // namespace clair
