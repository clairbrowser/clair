// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#import "chrome/browser/clair/window/clair_autocomplete.h"

#include <algorithm>
#include <map>
#include <memory>
#include <optional>
#include <set>
#include <string>
#include <vector>

#include "base/functional/bind.h"
#include "base/i18n/case_conversion.h"
#include "base/location.h"
#include "base/memory/raw_ptr.h"
#include "base/memory/weak_ptr.h"
#include "base/strings/strcat.h"
#include "base/strings/sys_string_conversions.h"
#include "base/task/cancelable_task_tracker.h"
#include "base/task/sequenced_task_runner.h"
#include "chrome/browser/autocomplete/chrome_autocomplete_provider_client.h"
#include "chrome/browser/autocomplete/chrome_autocomplete_scheme_classifier.h"
#include "chrome/browser/bookmarks/bookmark_model_factory.h"
#include "chrome/browser/clair/window/clair_browser_window.h"
#include "chrome/browser/clair/window/clair_splits.h"
#include "chrome/browser/favicon/favicon_service_factory.h"
#include "chrome/browser/history/history_service_factory.h"
#include "chrome/browser/history/top_sites_factory.h"
#import "chrome/browser/clair/clair_space_tabs.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/search_engines/template_url_service_factory.h"
#include "chrome/browser/ui/browser.h"
#include "chrome/browser/ui/browser_window.h"
#include "chrome/browser/ui/browser_window/public/browser_window_interface.h"
#include "chrome/browser/ui/browser_window/public/browser_window_interface_iterator.h"
#include "chrome/browser/ui/navigator/browser_navigator.h"
#include "chrome/browser/ui/navigator/browser_navigator_params.h"
#include "chrome/browser/ui/tabs/tab_strip_model.h"
#include "chrome/browser/ui/tabs/tab_strip_model_observer.h"
#include "chrome/browser/ui/tabs/tab_strip_user_gesture_details.h"
#include "components/bookmarks/browser/bookmark_model.h"
#include "components/bookmarks/browser/bookmark_utils.h"
#include "components/favicon/content/content_favicon_driver.h"
#include "components/favicon/core/favicon_service.h"
#include "components/favicon_base/favicon_types.h"
#include "components/history/core/browser/history_service.h"
#include "components/history/core/browser/top_sites.h"
#include "components/keyed_service/core/service_access_type.h"
#include "components/omnibox/browser/autocomplete_classifier.h"
#include "components/omnibox/browser/autocomplete_controller.h"
#include "components/omnibox/browser/autocomplete_controller_config.h"
#include "components/omnibox/browser/autocomplete_enums.h"
#include "components/omnibox/browser/autocomplete_input.h"
#include "components/omnibox/browser/autocomplete_match.h"
#include "components/omnibox/browser/autocomplete_provider.h"
#include "components/omnibox/browser/autocomplete_result.h"
#include "components/omnibox/browser/favicon_cache.h"
#include "components/search_engines/template_url.h"
#include "components/search_engines/template_url_data.h"
#include "components/search_engines/template_url_service.h"
#include "components/search_engines/template_url_starter_pack_data.h"
#include "components/url_formatter/url_formatter.h"
#include "content/public/browser/web_contents.h"
#include "net/base/apple/url_conversions.h"
#include "third_party/metrics_proto/omnibox_event.pb.h"
#include "ui/base/page_transition_types.h"
#include "ui/base/window_open_disposition.h"
#include "ui/gfx/image/image.h"
#include "url/gurl.h"
#include "url/url_constants.h"

namespace {

// Arc shows five rows.
constexpr size_t kMaxSuggestions = 5;

// What a row opens and how, kept for -openSuggestion:.
struct Destination {
  GURL url;
  ui::PageTransition transition = ui::PAGE_TRANSITION_TYPED;
  // The tab it switches to instead, if any.
  base::WeakPtr<content::WebContents> tab;
  // The match it shows, for -deleteSuggestion:. Empty for the empty-query
  // rows, which don't come from the controller.
  std::optional<AutocompleteMatch> match;
  // The site of the engine it offers to search with Tab, which keys its
  // icon, if any.
  GURL keyword_site;
};

}  // namespace

@interface ClairChromiumSuggestion : NSObject <ClairSuggestion>
@property(nonatomic) NSInteger suggestionID;
@property(nonatomic) ClairSuggestionKind kind;
@property(nonatomic, copy) NSString* contents;
@property(nonatomic, copy) NSString* descriptionText;
@property(nonatomic, copy, nullable) NSURL* destination;
@property(nonatomic, copy) NSString* fieldText;
@property(nonatomic, nullable) NSImage* icon;
@property(nonatomic) BOOL hasTabMatch;
@property(nonatomic, copy, nullable) NSString* keyword;
@property(nonatomic, copy, nullable) NSString* keywordName;
@property(nonatomic, nullable) NSImage* keywordIcon;
@property(nonatomic, copy, nullable) NSURL* keywordSearchURL;
@property(nonatomic) BOOL canDelete;
@end

@implementation ClairChromiumSuggestion

// The same suggestion, with the same ID, showing `icon` and offering its
// engine with `keywordIcon`.
- (ClairChromiumSuggestion*)suggestionWithIcon:(NSImage*)icon
                                   keywordIcon:(NSImage*)keywordIcon {
  ClairChromiumSuggestion* suggestion = [[ClairChromiumSuggestion alloc] init];
  suggestion.suggestionID = _suggestionID;
  suggestion.kind = _kind;
  suggestion.contents = _contents;
  suggestion.descriptionText = _descriptionText;
  suggestion.destination = _destination;
  suggestion.fieldText = _fieldText;
  suggestion.icon = icon;
  suggestion.hasTabMatch = _hasTabMatch;
  suggestion.keyword = _keyword;
  suggestion.keywordName = _keywordName;
  suggestion.keywordIcon = keywordIcon;
  suggestion.keywordSearchURL = _keywordSearchURL;
  suggestion.canDelete = _canDelete;
  return suggestion;
}

@end

@interface ClairChromiumAutocomplete ()
- (void)resultChanged;
- (void)tabLeftWindow:(content::WebContents*)contents;
@end

namespace {

class ControllerObserver : public AutocompleteController::Observer {
 public:
  explicit ControllerObserver(ClairChromiumAutocomplete* session)
      : session_(session) {}

  void OnResultChanged(AutocompleteController* controller,
                       bool default_match_changed) override {
    [session_ resultChanged];
  }

 private:
  ClairChromiumAutocomplete* __weak session_;
};

// Tells the session of each tab that leaves the window's strip, which no longer
// holds it by then.
class TabObserver : public TabStripModelObserver {
 public:
  explicit TabObserver(ClairChromiumAutocomplete* session)
      : session_(session) {}

  void OnTabStripModelChanged(
      TabStripModel* tab_strip_model,
      const TabStripModelChange& change,
      const TabStripSelectionChange& selection) override {
    if (change.type() != TabStripModelChange::kRemoved) {
      return;
    }
    for (const TabStripModelChange::RemovedTab& removed :
         change.GetRemove()->contents) {
      [session_ tabLeftWindow:removed.contents];
    }
  }

 private:
  ClairChromiumAutocomplete* __weak session_;
};

// Whether the user bookmarked `url`. `model` is the profile's bookmarks, or its
// original profile's in incognito.
bool IsBookmarked(bookmarks::BookmarkModel* model, const GURL& url) {
  return model && model->loaded() && bookmarks::IsBookmarkedByUser(model, url);
}

// `switches` is whether choosing the match switches to a tab that shows it.
ClairSuggestionKind KindOf(const AutocompleteMatch& match,
                           bool switches,
                           bookmarks::BookmarkModel* bookmark_model) {
  if (switches || match.type == omnibox::AutocompleteMatchType::kOpenTab) {
    return ClairSuggestionKindOpenTab;
  }
  if (AutocompleteMatch::IsSearchType(match.type)) {
    return ClairSuggestionKindSearch;
  }
  // A bookmarked page looks the same whether bookmarks or history suggested it.
  if (IsBookmarked(bookmark_model, match.destination_url)) {
    return ClairSuggestionKindBookmark;
  }
  if (match.type == omnibox::AutocompleteMatchType::kUrlWhatYouTyped) {
    return ClairSuggestionKindURL;
  }
  return ClairSuggestionKindHistory;
}

// The site search whose keyword `text` starts, or null (command-bar spec,
// "Site search from the start of a keyword"). Chromium offers one only for a
// whole keyword. Of several, the one added to the profile first. Chromium's
// built-in engines are left out: they match without being activated, so "b"
// would offer Bing.
const TemplateURL* SiteSearchStartingWith(const std::u16string& text,
                                          TemplateURLService* service) {
  TemplateURLService::TemplateURLVector engines;
  service->AddMatchingKeywords(base::i18n::ToLower(text),
                               /*supports_replacement_only=*/true, &engines);
  const TemplateURL* first = nullptr;
  for (const TemplateURL* engine : engines) {
    if (engine->type() == TemplateURL::NORMAL &&
        engine->is_active() == TemplateURLData::ActiveStatus::kTrue &&
        engine->prepopulate_id() == 0 &&
        engine->starter_pack_id() ==
            template_url_starter_pack_data::StarterPackId::kNone &&
        (!first || engine->id() < first->id())) {
      first = engine;
    }
  }
  return first;
}

}  // namespace

@implementation ClairChromiumAutocomplete {
  base::WeakPtr<ClairBrowserWindow> _browserWindow;
  ClairCommandBarMode _mode;
  id<ClairAutocompleteDelegate> __weak _delegate;
  std::unique_ptr<AutocompleteController> _controller;
  std::unique_ptr<ControllerObserver> _observer;
  std::unique_ptr<TabObserver> _tabObserver;
  std::vector<std::pair<NSInteger, Destination>> _destinations;
  NSInteger _nextSuggestionID;
  NSInteger _generation;
  BOOL _stopped;
  // Whether the query is empty, outside keyword mode.
  BOOL _showsEmptyQueryList;
  // Whether the arrow keys hold the list still (-holdSuggestions).
  BOOL _held;
  NSString* _keyword;
  NSString* _keywordName;
  NSImage* _keywordIcon;
  GURL _keywordSite;
  NSArray<id<ClairSuggestion>>* _lastSuggestions;
  // The text of the first query, which the bar opened with (empty, or the
  // page's address for Cmd+L). Unset until that query.
  std::optional<std::u16string> _startingText;
  BOOL _lastFinished;
  // The rows' favicons, as the omnibox keeps them: cached ones come back at
  // once, so rows don't flicker as the user types.
  std::unique_ptr<FaviconCache> _favicons;
  // Favicons that arrived since the rows were last published, by page URL.
  std::map<GURL, gfx::Image> _arrivedFavicons;
  // Search engines' icons that arrived since then, by site.
  std::map<GURL, gfx::Image> _arrivedEngineIcons;
  // Search engines' icons found this session, by site, and the sites whose
  // icon was looked up.
  std::map<GURL, gfx::Image> _engineIcons;
  std::set<GURL> _engineIconLookups;
  // For looking up an engine's icon by its site's host.
  favicon::FaviconService* _faviconService;
  std::unique_ptr<base::CancelableTaskTracker> _faviconTracker;
  BOOL _faviconsPending;
}

- (instancetype)initWithBrowserWindow:(ClairBrowserWindow*)browserWindow
                                 mode:(ClairCommandBarMode)mode
                             delegate:(id<ClairAutocompleteDelegate>)delegate {
  if ((self = [super init])) {
    _mode = mode;
    _delegate = delegate;
    _nextSuggestionID = 1;
    if (browserWindow) {
      _browserWindow = browserWindow->GetWeakPtr();
      Profile* profile = browserWindow->browser()->GetProfile();
      // The omnibox's own sources, bookmarks included.
      AutocompleteControllerConfig config{
          .provider_types = AutocompleteClassifier::DefaultOmniboxProviders()};
      _controller = std::make_unique<AutocompleteController>(
          std::make_unique<ChromeAutocompleteProviderClient>(profile), config);
      _observer = std::make_unique<ControllerObserver>(self);
      _controller->AddObserver(_observer.get());
      _tabObserver = std::make_unique<TabObserver>(self);
      browserWindow->browser()->tab_strip_model()->AddObserver(
          _tabObserver.get());
      // Read-only, so an incognito window shows the favicons its regular
      // profile has, as the omnibox does, and records nothing.
      _faviconService = FaviconServiceFactory::GetForProfile(
          profile, ServiceAccessType::EXPLICIT_ACCESS);
      _faviconTracker = std::make_unique<base::CancelableTaskTracker>();
      _favicons = std::make_unique<FaviconCache>(
          _faviconService,
          HistoryServiceFactory::GetForProfile(
              profile, ServiceAccessType::EXPLICIT_ACCESS));
    }
  }
  return self;
}

- (void)dealloc {
  [self stop];
}

- (Profile*)profile {
  return _browserWindow ? _browserWindow->browser()->GetProfile() : nullptr;
}

// The bookmarks the rows check, the original profile's in incognito.
- (bookmarks::BookmarkModel*)bookmarkModel {
  Profile* profile = self.profile;
  return profile ? BookmarkModelFactory::GetForBrowserContext(profile) : nullptr;
}

// Whether the rows are the command bar's: with those that switch to an open
// tab and the site search the first offers. The developer bar's are Chromium's
// alone.
- (BOOL)isForCommandBar {
  return _mode != ClairCommandBarModeAddressBar;
}

- (NSString*)keyword {
  return _keyword;
}

- (NSString*)keywordName {
  return _keywordName;
}

- (NSImage*)keywordIcon {
  return _keywordIcon;
}

- (const Destination*)destinationOf:(NSInteger)suggestionID {
  auto found = std::ranges::find_if(
      _destinations, [&](const auto& entry) { return entry.first == suggestionID; });
  return found == _destinations.end() ? nullptr : &found->second;
}

// Republishes the rows with the favicons and engine icons that arrived,
// keeping their IDs, which tells ClairUI that only icons changed.
- (void)showArrivedFavicons {
  _faviconsPending = NO;
  std::map<GURL, gfx::Image> arrived;
  arrived.swap(_arrivedFavicons);
  std::map<GURL, gfx::Image> arrivedEngineIcons;
  arrivedEngineIcons.swap(_arrivedEngineIcons);
  if (_stopped) {
    return;
  }
  BOOL changed = NO;
  // The engine in keyword mode, which ClairUI reads on the next update.
  if (_keyword && !_keywordIcon) {
    if (auto found = arrivedEngineIcons.find(_keywordSite);
        found != arrivedEngineIcons.end()) {
      _keywordIcon = found->second.AsNSImage();
      changed = YES;
    }
  }
  NSMutableArray<id<ClairSuggestion>>* suggestions = [NSMutableArray array];
  for (id<ClairSuggestion> item in _lastSuggestions) {
    ClairChromiumSuggestion* suggestion = (ClairChromiumSuggestion*)item;
    const Destination* destination = [self destinationOf:suggestion.suggestionID];
    NSImage* icon = suggestion.icon;
    NSImage* keywordIcon = suggestion.keywordIcon;
    if (destination && !icon && suggestion.kind != ClairSuggestionKindSearch &&
        suggestion.kind != ClairSuggestionKindBookmark) {
      if (auto found = arrived.find(destination->url); found != arrived.end()) {
        icon = found->second.AsNSImage();
      }
    }
    if (destination && !keywordIcon && suggestion.keyword) {
      if (auto found = arrivedEngineIcons.find(destination->keyword_site);
          found != arrivedEngineIcons.end()) {
        keywordIcon = found->second.AsNSImage();
      }
    }
    if (icon == suggestion.icon && keywordIcon == suggestion.keywordIcon) {
      [suggestions addObject:suggestion];
      continue;
    }
    [suggestions addObject:[suggestion suggestionWithIcon:icon
                                              keywordIcon:keywordIcon]];
    changed = YES;
  }
  if (changed) {
    [self publish:suggestions finished:_lastFinished];
  }
}

// Shows the icons that arrive in one turn of the run loop in a single update.
- (void)scheduleArrivedFavicons {
  if (_faviconsPending) {
    return;
  }
  _faviconsPending = YES;
  ClairChromiumAutocomplete* __weak weakSelf = self;
  base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE, base::BindOnce(^{
        [weakSelf showArrivedFavicons];
      }));
}

- (void)favicon:(const gfx::Image&)favicon arrivedForPageURL:(const GURL&)url {
  if (_stopped || favicon.IsEmpty()) {
    return;
  }
  _arrivedFavicons[url] = favicon;
  [self scheduleArrivedFavicons];
}

- (void)engineIcon:(const gfx::Image&)icon arrivedForSite:(const GURL&)site {
  // The first one found wins: the icon by URL and the host's may both come.
  if (_stopped || icon.IsEmpty() || _engineIcons.contains(site)) {
    return;
  }
  _engineIcons[site] = icon;
  _arrivedEngineIcons[site] = icon;
  [self scheduleArrivedFavicons];
}

// The site that keys `engine`'s icon: its search page's origin.
- (GURL)siteOfEngine:(const TemplateURL*)engine {
  TemplateURLService* service =
      self.profile ? TemplateURLServiceFactory::GetForProfile(self.profile)
                   : nullptr;
  if (!engine || !service) {
    return GURL();
  }
  const GURL search = engine->GenerateSearchURL(service->search_terms_data());
  return search.SchemeIsHTTPOrHTTPS() ? search.DeprecatedGetOriginAsURL()
                                      : GURL();
}

// A search engine's icon from the profile's favicon database, or nil. Like
// the omnibox, it looks the engine's favicon URL up first; as in Arc, it
// then takes any favicon of the engine's host, since a site often keeps its
// icon elsewhere than the engine says (duckduckgo.com/favicon.ico is
// /static-assets/favicons/favicon.ico). One not found yet shows when it
// arrives; an engine whose site was never visited has none.
- (NSImage*)iconForEngine:(const TemplateURL*)engine site:(const GURL&)site {
  if (!site.is_valid() || !_favicons) {
    return nil;
  }
  if (auto found = _engineIcons.find(site); found != _engineIcons.end()) {
    return found->second.AsNSImage();
  }
  if (!_engineIconLookups.insert(site).second) {
    return nil;
  }
  const GURL key = site;
  ClairChromiumAutocomplete* __weak weakSelf = self;
  if (engine->favicon_url().is_valid()) {
    const gfx::Image cached = _favicons->GetFaviconForIconUrl(
        engine->favicon_url(),
        base::BindOnce(^(const gfx::Image& icon) {
          [weakSelf engineIcon:icon arrivedForSite:key];
        }),
        /*notify_on_empty=*/false);
    if (!cached.IsEmpty()) {
      _engineIcons[site] = cached;
      return cached.AsNSImage();
    }
  }
  if (_faviconService) {
    // 16 pt at 2x.
    _faviconService->GetRawFaviconForPageURL(
        site, {favicon_base::IconType::kFavicon}, 32, /*fallback_to_host=*/true,
        base::BindOnce(^(const favicon_base::FaviconRawBitmapResult& result) {
          if (result.is_valid()) {
            [weakSelf engineIcon:gfx::Image::CreateFrom1xPNGBytes(result.bitmap_data)
                  arrivedForSite:key];
          }
        }),
        _faviconTracker.get());
  }
  return nil;
}

// The page's favicon from the profile's favicon database, or nil. One not
// cached yet is fetched, and shows when it arrives.
- (NSImage*)faviconForPageURL:(const GURL&)url {
  if (!_favicons) {
    return nil;
  }
  const GURL pageURL = url;
  ClairChromiumAutocomplete* __weak weakSelf = self;
  const gfx::Image cached = _favicons->GetFaviconForPageUrl(
      url, base::BindOnce(^(const gfx::Image& favicon) {
        [weakSelf favicon:favicon arrivedForPageURL:pageURL];
      }));
  return cached.AsNSImage();
}

// A page's address as the omnibox puts it in its field: without "http://" where
// that changes nothing.
- (NSString*)fieldTextOfURL:(const GURL&)url {
  const std::u16string text = url_formatter::FormatUrl(url);
  Profile* profile = self.profile;
  return base::SysUTF16ToNSString(
      profile ? AutocompleteInput::FormattedStringWithEquivalentMeaning(
                    url, text, ChromeAutocompleteSchemeClassifier(profile),
                    /*offset=*/nullptr)
              : text);
}

- (NSInteger)rememberDestination:(Destination)destination {
  const NSInteger suggestionID = _nextSuggestionID++;
  _destinations.emplace_back(suggestionID, std::move(destination));
  return suggestionID;
}

- (void)startWithText:(const std::u16string&)text
        inKeywordMode:(bool)keywordMode
     omitAsynchronous:(bool)omitAsynchronous {
  Profile* profile = self.profile;
  if (_stopped || !_controller || !profile) {
    return;
  }
  _showsEmptyQueryList = NO;
  ++_generation;
  _controller->Stop(AutocompleteStopReason::kClobbered);
  const metrics::OmniboxEventProto::PageClassification classification =
      _mode == ClairCommandBarModeNewTab
          ? metrics::OmniboxEventProto::INSTANT_NTP_WITH_OMNIBOX_AS_STARTING_FOCUS
          : metrics::OmniboxEventProto::OTHER;
  AutocompleteInput input(text, classification,
                          ChromeAutocompleteSchemeClassifier(profile));
  // Arc fills nothing in.
  input.set_prevent_inline_autocomplete(true);
  input.set_in_keyword_mode(keywordMode);
  input.set_allow_exact_keyword_match(keywordMode);
  input.set_omit_asynchronous_matches(omitAsynchronous);
  _controller->Start(input);
}

- (void)holdSuggestions {
  if (_stopped || _held) {
    return;
  }
  // First: the controller may report as it stops.
  _held = YES;
  _lastFinished = YES;
  // An empty query's most visited sites may still be on their way.
  ++_generation;
  if (_controller) {
    _controller->Stop(AutocompleteStopReason::kInteraction);
  }
}

// Sends the held list without the rows `gone` names, the others keeping their
// IDs.
- (void)dropHeldSuggestions:(BOOL (^)(NSInteger, const Destination&))gone {
  std::erase_if(_destinations, [&](const auto& entry) {
    return gone(entry.first, entry.second);
  });
  NSMutableArray<id<ClairSuggestion>>* kept = [NSMutableArray array];
  for (id<ClairSuggestion> suggestion in _lastSuggestions) {
    if ([self destinationOf:suggestion.suggestionID]) {
      [kept addObject:suggestion];
    }
  }
  if (kept.count < _lastSuggestions.count) {
    [self publish:kept finished:YES];
  }
}

- (void)queryText:(NSString*)text {
  if (_stopped) {
    return;
  }
  _held = NO;
  std::u16string query = base::SysNSStringToUTF16(text);
  if (!_startingText) {
    _startingText = query;
  }
  if (_keyword) {
    [self startWithText:base::StrCat({base::SysNSStringToUTF16(_keyword), u" ",
                                      query})
          inKeywordMode:true
       omitAsynchronous:false];
    return;
  }
  if (query.empty()) {
    [self showEmptyQueryList];
    return;
  }
  // Nothing goes to the search engine, or any other remote source, until the
  // user changes the text the bar opened with.
  [self startWithText:query
        inKeywordMode:false
     omitAsynchronous:query == *_startingText];
}

- (void)acceptKeywordOfSuggestion:(NSInteger)suggestionID text:(NSString*)text {
  Profile* profile = self.profile;
  if (_stopped || !profile || !_controller) {
    return;
  }
  NSString* keyword = nil;
  for (id<ClairSuggestion> suggestion in _lastSuggestions) {
    if (suggestion.suggestionID == suggestionID) {
      keyword = suggestion.keyword;
    }
  }
  if (!keyword.length) {
    return;
  }
  TemplateURLService* service = TemplateURLServiceFactory::GetForProfile(profile);
  TemplateURL* engine =
      service ? service->GetTemplateURLForKeyword(base::SysNSStringToUTF16(keyword))
              : nullptr;
  _keyword = keyword;
  _keywordName = engine ? base::SysUTF16ToNSString(engine->short_name()) : keyword;
  _keywordSite = [self siteOfEngine:engine];
  _keywordIcon = [self iconForEngine:engine site:_keywordSite];
  [self queryText:text];
}

- (void)clearKeywordWithText:(NSString*)text {
  _keyword = nil;
  _keywordName = nil;
  _keywordIcon = nil;
  _keywordSite = GURL();
  [self queryText:text];
}

// With an empty query, the window's other tabs by last use, in the command bar,
// then the profile's most visited sites. ungoogled-chromium's zero-suggest has no remote source,
// so this list is built here.
- (void)showEmptyQueryList {
  _showsEmptyQueryList = YES;
  ++_generation;
  if (_controller) {
    _controller->Stop(AutocompleteStopReason::kClobbered);
  }
  _destinations.clear();
  NSMutableArray<id<ClairSuggestion>>* suggestions = [NSMutableArray array];
  if (_browserWindow && self.isForCommandBar) {
    TabStripModel* strip = _browserWindow->browser()->tab_strip_model();
    std::vector<content::WebContents*> tabs;
    // Switching to the tab already shown would do nothing.
    for (int i = 0; i < strip->count(); ++i) {
      if (i != strip->active_index() &&
          !ClairSpaceTabs::IsPlaceholder(strip->GetWebContentsAt(i))) {
        tabs.push_back(strip->GetWebContentsAt(i));
      }
    }
    std::ranges::sort(tabs, [](content::WebContents* a, content::WebContents* b) {
      return a->GetLastActiveTimeTicks() > b->GetLastActiveTimeTicks();
    });
    for (content::WebContents* tab : tabs) {
      ClairChromiumSuggestion* suggestion = [[ClairChromiumSuggestion alloc] init];
      suggestion.kind = ClairSuggestionKindOpenTab;
      suggestion.contents = base::SysUTF16ToNSString(tab->GetTitle());
      suggestion.descriptionText = base::SysUTF16ToNSString(
          url_formatter::FormatUrl(tab->GetLastCommittedURL()));
      suggestion.destination = net::NSURLWithGURL(tab->GetLastCommittedURL());
      suggestion.fieldText = [self fieldTextOfURL:tab->GetLastCommittedURL()];
      suggestion.hasTabMatch = YES;
      if (auto* favicons = favicon::ContentFaviconDriver::FromWebContents(tab);
          favicons && favicons->FaviconIsValid()) {
        suggestion.icon = favicons->GetFavicon().ToNSImage();
      }
      suggestion.suggestionID =
          [self rememberDestination:Destination{tab->GetLastCommittedURL(),
                                                ui::PAGE_TRANSITION_AUTO_BOOKMARK,
                                                tab->GetWeakPtr()}];
      [suggestions addObject:suggestion];
    }
  }
  [self publish:suggestions finished:NO];

  Profile* profile = self.profile;
  scoped_refptr<history::TopSites> top_sites =
      profile ? TopSitesFactory::GetForProfile(profile) : nullptr;
  if (!top_sites) {
    [self publish:suggestions finished:YES];
    return;
  }
  const NSInteger generation = _generation;
  ClairChromiumAutocomplete* __weak weakSelf = self;
  NSArray<id<ClairSuggestion>>* tabSuggestions = [suggestions copy];
  top_sites->GetMostVisitedURLs(
      base::BindOnce(^(const history::MostVisitedURLList& sites) {
        [weakSelf addMostVisited:sites
                   toSuggestions:tabSuggestions
                      generation:generation];
      }));
}

// A tab the empty query's list offers to switch to closed or moved to another
// window: the list goes on without it. The bar a last tab's close opens is there
// before that tab has gone, and a page's unload handler can keep it longer.
- (void)tabLeftWindow:(content::WebContents*)contents {
  if (_stopped || !_showsEmptyQueryList) {
    return;
  }
  if (_held) {
    [self dropHeldSuggestions:^BOOL(NSInteger, const Destination& destination) {
      return destination.tab.get() == contents;
    }];
    return;
  }
  if (std::ranges::any_of(_destinations, [&](const auto& entry) {
        return entry.second.tab.get() == contents;
      })) {
    [self showEmptyQueryList];
  }
}

- (void)addMostVisited:(const history::MostVisitedURLList&)sites
         toSuggestions:(NSArray<id<ClairSuggestion>>*)tabs
            generation:(NSInteger)generation {
  if (_stopped || generation != _generation) {
    return;
  }
  NSMutableArray<id<ClairSuggestion>>* suggestions = [tabs mutableCopy];
  for (const history::MostVisitedURL& site : sites) {
    if (suggestions.count >= tabs.count + kMaxSuggestions) {
      break;
    }
    ClairChromiumSuggestion* suggestion = [[ClairChromiumSuggestion alloc] init];
    // A bookmarked page shows the bookmark icon.
    const bool bookmarked = IsBookmarked(self.bookmarkModel, site.url);
    suggestion.kind =
        bookmarked ? ClairSuggestionKindBookmark : ClairSuggestionKindHistory;
    suggestion.contents = base::SysUTF16ToNSString(
        site.title.empty() ? url_formatter::FormatUrl(site.url) : site.title);
    suggestion.descriptionText =
        base::SysUTF16ToNSString(url_formatter::FormatUrl(site.url));
    suggestion.destination = net::NSURLWithGURL(site.url);
    suggestion.fieldText = [self fieldTextOfURL:site.url];
    if (!bookmarked) {
      suggestion.icon = [self faviconForPageURL:site.url];
    }
    suggestion.suggestionID = [self
        rememberDestination:Destination{site.url, ui::PAGE_TRANSITION_AUTO_BOOKMARK,
                                        nullptr}];
    [suggestions addObject:suggestion];
  }
  [self publish:suggestions finished:YES];
}

- (void)resultChanged {
  if (_stopped || _held || !_controller) {
    return;
  }
  _destinations.clear();
  NSMutableArray<id<ClairSuggestion>>* suggestions = [NSMutableArray array];
  Profile* profile = self.profile;
  TemplateURLService* service =
      profile ? TemplateURLServiceFactory::GetForProfile(profile) : nullptr;
  bookmarks::BookmarkModel* bookmark_model = self.bookmarkModel;
  for (const AutocompleteMatch& match : _controller->result()) {
    if (suggestions.count >= kMaxSuggestions) {
      break;
    }
    if (!match.destination_url.is_valid()) {
      continue;
    }
    ClairChromiumSuggestion* suggestion = [[ClairChromiumSuggestion alloc] init];
    const bool switches =
        self.isForCommandBar && match.has_tab_match.value_or(false);
    suggestion.kind = KindOf(match, switches, bookmark_model);
    // The row's title, as the omnibox shows it first: a page's title comes
    // in `description`, with `swap_contents_and_description` set
    // (command-bar spec, "Suggestions from Chromium's autocomplete").
    const bool swapped = match.swap_contents_and_description;
    suggestion.contents = base::SysUTF16ToNSString(
        swapped ? match.description : match.contents);
    suggestion.descriptionText = base::SysUTF16ToNSString(
        swapped ? match.contents : match.description);
    suggestion.destination = net::NSURLWithGURL(match.destination_url);
    suggestion.fieldText = AutocompleteMatch::IsSearchType(match.type)
                               ? suggestion.contents
                               : [self fieldTextOfURL:match.destination_url];
    suggestion.hasTabMatch = switches;
    // Searches keep the magnifier, as in Arc, and bookmarked pages show the
    // bookmark icon without waiting on the favicon database.
    if (suggestion.kind != ClairSuggestionKindSearch &&
        suggestion.kind != ClairSuggestionKindBookmark) {
      suggestion.icon = [self faviconForPageURL:match.destination_url];
    }
    GURL keywordSite;
    std::u16string offered =
        self.isForCommandBar ? match.associated_keyword : std::u16string();
    // The first row also offers a site search the text only starts.
    if (self.isForCommandBar && offered.empty() && suggestions.count == 0 &&
        !_keyword && service) {
      if (const TemplateURL* engine = SiteSearchStartingWith(
              _controller->input().text(), service)) {
        offered = engine->keyword();
      }
    }
    if (!offered.empty()) {
      suggestion.keyword = base::SysUTF16ToNSString(offered);
      TemplateURL* engine =
          service ? service->GetTemplateURLForKeyword(offered) : nullptr;
      suggestion.keywordName =
          engine ? base::SysUTF16ToNSString(engine->short_name())
                 : suggestion.keyword;
      // command-bar spec, "Site search keywords": the engine's icon.
      if (engine) {
        keywordSite = [self siteOfEngine:engine];
        suggestion.keywordIcon = [self iconForEngine:engine site:keywordSite];
        suggestion.keywordSearchURL = net::NSURLWithGURL(
            engine->GenerateSearchURL(service->search_terms_data()));
      }
    }
    suggestion.canDelete = match.SupportsDeletion();
    suggestion.suggestionID = [self
        rememberDestination:Destination{match.destination_url, match.transition,
                                        nullptr, match, keywordSite}];
    [suggestions addObject:suggestion];
  }
  [self publish:suggestions finished:_controller->done()];
}

- (void)deleteSuggestion:(NSInteger)suggestionID {
  if (_stopped || !_controller) {
    return;
  }
  auto found = std::ranges::find_if(
      _destinations, [&](const auto& entry) { return entry.first == suggestionID; });
  if (found == _destinations.end() || !found->second.match ||
      !found->second.match->SupportsDeletion()) {
    return;
  }
  // A copy: Chromium sends the shorter list during the call, which replaces
  // _destinations. Providers find what to delete by its URL or contents.
  const AutocompleteMatch match = *found->second.match;
  // A page typed without a scheme is in history twice, as http: and as the
  // https: page it was upgraded to. The history index doesn't learn the
  // first until later, so the match may not carry it as a duplicate, and
  // deleting the match alone would let the page come back. Delete it too.
  const GURL& url = match.destination_url;
  if (match.deletable && !AutocompleteMatch::IsSearchType(match.type) &&
      url.SchemeIsHTTPOrHTTPS()) {
    GURL::Replacements other_scheme;
    other_scheme.SetSchemeStr(url.SchemeIs(url::kHttpsScheme) ? url::kHttpScheme
                                                              : url::kHttpsScheme);
    if (history::HistoryService* history = HistoryServiceFactory::GetForProfile(
            self.profile, ServiceAccessType::EXPLICIT_ACCESS)) {
      history->DeleteURLs({url.ReplaceComponents(other_scheme)});
    }
  }
  _controller->DeleteMatch(match);
  if (_held) {
    [self dropHeldSuggestions:^BOOL(NSInteger rowID, const Destination&) {
      return rowID == suggestionID;
    }];
  }
}

- (void)publish:(NSArray<id<ClairSuggestion>>*)suggestions finished:(BOOL)finished {
  _lastSuggestions = [suggestions copy];
  _lastFinished = finished;
  [_delegate autocomplete:self
      didUpdateSuggestions:_lastSuggestions
                  finished:finished];
}

// The open tab of this profile the row switches to, but for `except` and a
// window's placeholder, which shows nothing; or null.
- (tabs::TabInterface*)tabFor:(const Destination&)destination
                       except:(content::WebContents*)except {
  content::WebContents* target = destination.tab.get();
  Profile* profile = self.profile;
  tabs::TabInterface* found = nullptr;
  ForEachCurrentBrowserWindowInterfaceOrderedByActivation(
      [&](BrowserWindowInterface* browser) {
        if (browser->GetProfile() != profile) {
          return true;
        }
        TabStripModel* strip = browser->GetTabStripModel();
        for (int i = 0; i < strip->count(); ++i) {
          content::WebContents* contents = strip->GetWebContentsAt(i);
          if (contents == except || ClairSpaceTabs::IsPlaceholder(contents)) {
            continue;
          }
          if (target ? contents == target
                     : contents->GetLastCommittedURL() == destination.url) {
            found = strip->GetTabAtIndex(i);
            return false;
          }
        }
        return true;
      });
  return found;
}

// Activates that tab, in its window. Returns whether there is one.
- (BOOL)switchToTab:(const Destination&)destination
             except:(content::WebContents*)except {
  tabs::TabInterface* tab = [self tabFor:destination except:except];
  if (!tab) {
    return NO;
  }
  BrowserWindowInterface* browser = tab->GetBrowserWindowInterface();
  TabStripModel* strip = browser->GetTabStripModel();
  strip->ActivateTabAt(strip->GetIndexOfTab(tab),
                       TabStripUserGestureDetails(
                           TabStripUserGestureDetails::GestureType::kOther));
  browser->GetWindow()->Activate();
  return YES;
}

// Opens the page beside the row the window shows, as the trailing, focused pane
// of a split with it. With `hasTabMatch` the open tab joins the split, if it's
// a favorite or in the Space shown, in no split, and in this window or one it
// can be taken from. Returns whether it made one: all that could refuse it is
// checked first, and the split is made before SplitTabs() returns.
- (BOOL)openInSplit:(const Destination&)destination
        hasTabMatch:(BOOL)hasTabMatch {
  ClairBrowserWindow* window = _browserWindow.get();
  tabs::TabInterface* row = window->HighlightedRow();
  if (!row || row->IsSplit() || !ClairSplits::CanSplit(row) ||
      !window->CanBringHere(row)) {
    return NO;
  }
  ClairSpaceTabs* lists = window->space_tabs();
  if (tabs::TabInterface* tab =
          hasTabMatch ? [self tabFor:destination except:row->GetContents()]
                      : nullptr) {
    const std::string space = lists ? lists->SpaceOf(tab) : std::string();
    if (tab->IsSplit() || !ClairSplits::CanSplit(tab) ||
        !window->CanBringHere(tab) ||
        (!space.empty() && space != window->shown_space())) {
      return NO;
    }
    window->SplitTabs(row, tab, /*other_leading=*/false);
    return YES;
  }
  // A new tab, in the background until the split shows it.
  NavigateParams params(window->browser(), destination.url,
                        destination.transition);
  params.disposition = WindowOpenDisposition::kNewBackgroundTab;
  params.window_action = NavigateParams::WindowAction::kNoAction;
  Navigate(&params);
  content::WebContents* contents = params.navigated_or_inserted_contents;
  tabs::TabInterface* tab =
      contents ? tabs::TabInterface::MaybeGetFromContents(contents) : nullptr;
  if (!tab) {
    // Nothing to put in a split, as for an address another app opens.
    return YES;
  }
  // The split's row keeps the shown Today tab's place.
  if (lists && lists->PinOf(row).empty()) {
    ClairSplits::PlaceBeside(tab, row, /*after=*/true);
  }
  window->SplitTabs(row, tab, /*other_leading=*/false);
  return YES;
}

- (void)openSuggestion:(NSInteger)suggestionID
           disposition:(ClairOpenDisposition)disposition {
  if (_stopped || !_browserWindow) {
    return;
  }
  auto found = std::ranges::find_if(
      _destinations, [&](const auto& entry) { return entry.first == suggestionID; });
  if (found == _destinations.end()) {
    return;
  }
  const Destination destination = found->second;
  BOOL hasTabMatch = destination.tab.get() != nullptr;
  for (id<ClairSuggestion> suggestion in _lastSuggestions) {
    if (suggestion.suggestionID == suggestionID && suggestion.hasTabMatch) {
      hasTabMatch = YES;
    }
  }
  Browser* browser = _browserWindow->browser();
  // The command bar stays open on the session, and the page opens in a tab of
  // its own, whatever tab already shows it.
  const bool in_background =
      disposition == ClairOpenDispositionNewBackgroundTab;
  if (!in_background) {
    [self stop];
  }
  if (disposition == ClairOpenDispositionSplit &&
      [self openInSplit:destination hasTabMatch:hasTabMatch]) {
    return;
  }
  const bool replaces = disposition == ClairOpenDispositionReplacingCurrentPage;
  tabs::TabInterface* replaced =
      replaces ? browser->tab_strip_model()->GetActiveTab() : nullptr;
  const tabs::TabHandle replaced_tab =
      replaced ? replaced->GetHandle() : tabs::TabHandle::Null();
  if (hasTabMatch && !in_background &&
      [self switchToTab:destination
                 except:replaced ? replaced->GetContents() : nullptr]) {
    // The page chosen shows in its own tab, and the one it was to take the
    // place of goes.
    if (tabs::TabInterface* tab = replaced_tab.Get(); tab && _browserWindow) {
      _browserWindow->CloseTab(tab);
    }
    return;
  }
  NavigateParams params(browser, destination.url, destination.transition);
  switch (disposition) {
    case ClairOpenDispositionCurrentTab:
      params.disposition = WindowOpenDisposition::kCurrentTab;
      break;
    case ClairOpenDispositionNewForegroundTab:
    // No split could be made.
    case ClairOpenDispositionSplit:
      params.disposition = WindowOpenDisposition::kNewForegroundTab;
      break;
    case ClairOpenDispositionNewBackgroundTab:
      params.disposition = WindowOpenDisposition::kNewBackgroundTab;
      break;
    case ClairOpenDispositionNewWindow:
      params.disposition = WindowOpenDisposition::kNewWindow;
      break;
    case ClairOpenDispositionReplacingCurrentPage:
      params.disposition = WindowOpenDisposition::kCurrentTab;
      params.should_replace_current_entry = true;
      break;
  }
  // Another site leaves a favorite's page as it is, in a new Today tab.
  if (params.disposition == WindowOpenDisposition::kCurrentTab &&
      clair::LeavesFavorite(_browserWindow.get(), destination.url)) {
    params.disposition = WindowOpenDisposition::kNewForegroundTab;
  }
  // A background tab leaves the keyboard with the command bar.
  params.window_action = in_background
                             ? NavigateParams::WindowAction::kNoAction
                             : NavigateParams::WindowAction::kShowWindow;
  Navigate(&params);
}

- (void)stop {
  if (_stopped) {
    return;
  }
  _stopped = YES;
  if (_controller) {
    _controller->Stop(AutocompleteStopReason::kInteraction);
    _controller->RemoveObserver(_observer.get());
  }
  _observer.reset();
  // Takes itself off the strip, if that's still there.
  _tabObserver.reset();
  _controller.reset();
  _favicons.reset();
  _arrivedFavicons.clear();
  _arrivedEngineIcons.clear();
  // Cancels the host lookups in flight.
  _faviconTracker.reset();
  _faviconService = nullptr;
  _delegate = nil;
}

@end
