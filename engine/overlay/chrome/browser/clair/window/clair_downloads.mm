// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/window/clair_downloads.h"

#include <errno.h>
#include <limits.h>
#include <sys/fsgetpath.h>
#include <sys/mount.h>
#include <sys/stat.h>

#include <algorithm>
#include <optional>
#include <utility>

#include "base/apple/foundation_util.h"
#include "base/base64.h"
#include "base/files/file_path.h"
#include "base/process/process.h"
#include "base/strings/string_number_conversions.h"
#include "base/strings/sys_string_conversions.h"
#include "base/values.h"
#include "chrome/browser/browser_process.h"
#include "chrome/browser/clair/window/clair_browser_window.h"
#include "chrome/browser/download/download_status_updater.h"
#include "chrome/browser/download/offline_item_utils.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/profiles/profile_manager.h"
#include "chrome/browser/ui/browser.h"
#include "chrome/grit/generated_resources.h"
#include "components/download/public/common/download_interrupt_reasons.h"
#include "components/download/public/common/download_item.h"
#include "components/download/public/common/download_item_impl.h"
#include "components/pref_registry/pref_registry_syncable.h"
#include "components/prefs/pref_service.h"
#include "components/prefs/scoped_user_pref_update.h"
#include "content/public/browser/download_item_utils.h"
#include "content/public/browser/download_manager.h"
#include "net/base/filename_util.h"
#include "net/http/http_response_headers.h"
#include "ui/base/l10n/l10n_util.h"
#include "ui/base/page_transition_types.h"

@interface ClairChromiumDownload : NSObject <ClairDownload>
@property(nonatomic, copy) NSString* downloadID;
@property(nonatomic, copy) NSString* fileName;
@property(nonatomic) ClairDownloadState state;
@property(nonatomic) int64_t receivedBytes;
@property(nonatomic) int64_t totalBytes;
@property(nonatomic) NSTimeInterval timeLeft;
@property(nonatomic, copy, nullable) NSDate* finishedAt;
@property(nonatomic) ClairDownloadFailure failure;
@property(nonatomic, copy, nullable) NSString* failureText;
@property(nonatomic) BOOL canResume;
@property(nonatomic) BOOL isSeen;
@end

@implementation ClairChromiumDownload
@end

namespace {

// The bookmarks of a profile's downloaded files, as clair_downloads.h says.
constexpr char kFilesPref[] = "clair.downloads.files";
constexpr char kFileID[] = "id";
constexpr char kFileBookmark[] = "bookmark";
constexpr char kFileIdentity[] = "file";
// The downloads list shows fewer, and the button goes further back only past
// files that are gone; an older one is looked for where it was saved.
constexpr size_t kMaxFiles = 20;

// Why a download ended without its file, or NONE for one the user cancelled and
// any other. Not for one an extension cancelled: Chromium doesn't tell.
download::DownloadInterruptReason FailureOf(download::DownloadItem* item) {
  if (item->GetState() == download::DownloadItem::INTERRUPTED) {
    return item->GetLastReason();
  }
  if (item->GetState() != download::DownloadItem::CANCELLED) {
    return download::DOWNLOAD_INTERRUPT_REASON_NONE;
  }
  const download::DownloadInterruptReason target_failure =
      static_cast<download::DownloadItemImpl*>(item)->target_failure();
  if (target_failure != download::DOWNLOAD_INTERRUPT_REASON_NONE) {
    return target_failure;
  }
  // Chromium also cancels a page it can't save, as if it were shutting down.
  return item->GetLastReason() ==
                 download::DOWNLOAD_INTERRUPT_REASON_USER_CANCELED
             ? download::DOWNLOAD_INTERRUPT_REASON_NONE
             : item->GetLastReason();
}

// Says why `download` was interrupted: with Chromium's own words, but for those
// that don't fit a row's status.
void Explain(ClairChromiumDownload* download,
             download::DownloadInterruptReason reason) {
  switch (reason) {
    case download::DOWNLOAD_INTERRUPT_REASON_NETWORK_DISCONNECTED:
      download.failure = ClairDownloadFailureNoConnection;
      return;
    // "No file".
    case download::DOWNLOAD_INTERRUPT_REASON_SERVER_BAD_CONTENT:
      download.failure = ClairDownloadFailureFileNotAvailable;
      return;
    // "Shutdown", for a page that couldn't be saved.
    case download::DOWNLOAD_INTERRUPT_REASON_USER_SHUTDOWN:
    // "Download error", which says no more than that it failed.
    case download::DOWNLOAD_INTERRUPT_REASON_FILE_FAILED:
    case download::DOWNLOAD_INTERRUPT_REASON_FILE_HASH_MISMATCH:
    case download::DOWNLOAD_INTERRUPT_REASON_SERVER_NO_RANGE:
    case download::DOWNLOAD_INTERRUPT_REASON_SERVER_CROSS_ORIGIN_REDIRECT:
      download.failure = ClairDownloadFailureOther;
      return;
    default:
      download.failure = ClairDownloadFailureOther;
      download.failureText = base::SysUTF16ToNSString(
          OfflineItemUtils::GetFailStateMessage(
              OfflineItemUtils::ConvertDownloadInterruptReasonToFailState(
                  reason)));
  }
}

// The name of the file it saves to, or the one Chromium would give it while it
// has none. For one the server refused, Chromium's has the extension of the
// server's error page, unless the page, the server or the user named it.
NSString* NameOf(download::DownloadItem* item) {
  const net::HttpResponseHeaders* headers = item->GetResponseHeaders().get();
  const bool is_refused = headers && headers->response_code() >= 400;
  base::FilePath name = item->GetFileNameToReportUser().BaseName();
  if (name.empty() ||
      (is_refused && item->GetTargetDisposition() !=
                         download::DownloadItem::TARGET_DISPOSITION_PROMPT)) {
    name = net::GenerateFileName(
        item->GetURL(), item->GetContentDisposition(),
        /*referrer_charset=*/std::string(), item->GetSuggestedFilename(),
        is_refused ? std::string() : item->GetMimeType(),
        l10n_util::GetStringUTF8(IDS_DEFAULT_DOWNLOAD_FILENAME));
  }
  return base::SysUTF8ToNSString(name.AsUTF8Unsafe());
}

ClairDownloadState StateOf(download::DownloadItem* item) {
  switch (item->GetState()) {
    case download::DownloadItem::IN_PROGRESS:
      return item->IsPaused() ? ClairDownloadStatePaused
                              : ClairDownloadStateInProgress;
    case download::DownloadItem::COMPLETE:
      return ClairDownloadStateComplete;
    case download::DownloadItem::CANCELLED:
      return ClairDownloadStateCancelled;
    case download::DownloadItem::INTERRUPTED:
      return ClairDownloadStateInterrupted;
    default:
      return ClairDownloadStateInProgress;
  }
}

// When this session's downloads start: the process's start, or failing that
// when the first native window opened.
base::Time SessionStart() {
  static const base::Time start = [] {
    base::Time created = base::Process::Current().CreationTime();
    return created.is_null() ? base::Time::Now() : created;
  }();
  return start;
}

// Whether the user asked for the download: a store install's isn't one.
bool IsUserDownload(download::DownloadItem* item) {
  return !item->IsTransient() &&
         item->GetDownloadSource() !=
             download::DownloadSource::EXTENSION_INSTALLER;
}

// Whether something in a page started the download, and not an address the user
// typed or chose in the command bar or opened from another app.
bool IsFromPage(download::DownloadItem* item) {
  const ui::PageTransition transition = item->GetTransitionType();
  return ui::PageTransitionCoreTypeIs(transition, ui::PAGE_TRANSITION_LINK) ||
         ui::PageTransitionCoreTypeIs(transition,
                                      ui::PAGE_TRANSITION_FORM_SUBMIT) ||
         ui::PageTransitionCoreTypeIs(transition,
                                      ui::PAGE_TRANSITION_AUTO_SUBFRAME) ||
         ui::PageTransitionCoreTypeIs(transition,
                                      ui::PAGE_TRANSITION_MANUAL_SUBFRAME);
}

PrefService* PrefsOf(content::DownloadManager* manager) {
  return Profile::FromBrowserContext(manager->GetBrowserContext())->GetPrefs();
}

// The kept file of the download `guid`, or null.
const base::DictValue* KeptFile(const base::ListValue& files,
                                const std::string& guid) {
  for (const base::Value& file : files) {
    const std::string* id =
        file.is_dict() ? file.GetDict().FindString(kFileID) : nullptr;
    if (id && *id == guid) {
      return &file.GetDict();
    }
  }
  return nullptr;
}

// Whether the file is in a Trash, its volume's or the user's.
bool IsInTrash(NSURL* file) {
  NSURLRelationship relationship = NSURLRelationshipOther;
  return [NSFileManager.defaultManager getRelationship:&relationship
                                           ofDirectory:NSTrashDirectory
                                              inDomain:0
                                           toItemAtURL:file
                                                 error:nil] &&
         relationship == NSURLRelationshipContains;
}

// What tells a file from another at the same path: its ID on its volume, which
// it keeps as it's moved and renamed. Empty when it can't be read.
std::string IdentityOf(const base::FilePath& path) {
  struct stat info;
  return !path.empty() && stat(path.value().c_str(), &info) == 0
             ? base::NumberToString(static_cast<uint64_t>(info.st_ino))
             : std::string();
}

// Where the file with this identity is on the volume `beside` is on: empty when
// there's none, and nullopt when that can't be told.
std::optional<base::FilePath> PathOfIdentity(const std::string& identity,
                                             const base::FilePath& beside) {
  uint64_t file_id = 0;
  struct statfs volume;
  if (!base::StringToUint64(identity, &file_id) ||
      statfs(beside.value().c_str(), &volume) != 0) {
    return std::nullopt;
  }
  std::string path(PATH_MAX, '\0');
  if (fsgetpath(path.data(), path.size(), &volume.f_fsid, file_id) > 0) {
    return base::FilePath(path.c_str());
  }
  return errno == ENOENT ? std::make_optional<base::FilePath>() : std::nullopt;
}

// A bookmark of the file as it's kept in the prefs, or nullopt when it can't be
// made.
std::optional<std::string> BookmarkOf(const base::FilePath& path) {
  NSData* bookmark = [base::apple::FilePathToNSURL(path)
             bookmarkDataWithOptions:0
      includingResourceValuesForKeys:nil
                       relativeToURL:nil
                               error:nil];
  return bookmark ? std::make_optional(
                        base::Base64Encode(base::apple::NSDataToSpan(bookmark)))
                  : std::nullopt;
}

// Where a kept file's bookmark leads, or nil.
NSURL* ResolveBookmark(const base::DictValue& kept) {
  const std::string* text = kept.FindString(kFileBookmark);
  std::optional<std::vector<uint8_t>> bookmark =
      text ? base::Base64Decode(*text) : std::nullopt;
  if (!bookmark || bookmark->empty()) {
    return nil;
  }
  return [NSURL
      URLByResolvingBookmarkData:[NSData dataWithBytes:bookmark->data()
                                                length:bookmark->size()]
                         options:NSURLBookmarkResolutionWithoutUI |
                                 NSURLBookmarkResolutionWithoutMounting
                   relativeToURL:nil
             bookmarkDataIsStale:nil
                           error:nil];
}

// The window whose browser has this session ID, if it's still open.
ClairBrowserWindow* WindowWithID(SessionID id) {
  for (ClairBrowserWindow* window : ClairBrowserWindow::All()) {
    if (window->browser()->GetSessionID() == id) {
      return window;
    }
  }
  return nullptr;
}

}  // namespace

// static
ClairDownloads& ClairDownloads::Get() {
  static base::NoDestructor<ClairDownloads> downloads;
  return *downloads;
}

// static
void ClairDownloads::RegisterProfilePrefs(
    user_prefs::PrefRegistrySyncable* registry) {
  registry->RegisterListPref(kFilesPref);
}

ClairDownloads::ClairDownloads() : session_start_(SessionStart()) {
  if (ProfileManager* profile_manager = g_browser_process->profile_manager()) {
    profile_manager_observation_.Observe(profile_manager);
    for (Profile* profile : profile_manager->GetLoadedProfiles()) {
      Watch(profile);
    }
  }
}

ClairDownloads::~ClairDownloads() = default;

void ClairDownloads::Watch(Profile* profile) {
  // Once per profile: an off-the-record profile's own list of
  // off-the-record profiles can include itself.
  if (profile_observations_.IsObservingSource(profile)) {
    return;
  }
  profile_observations_.AddObservation(profile);
  if (content::DownloadManager* manager = profile->GetDownloadManager()) {
    notifiers_[profile] =
        std::make_unique<download::AllDownloadItemNotifier>(manager, this);
  }
  if (!profile->IsOffTheRecord()) {
    for (Profile* off_the_record : profile->GetAllOffTheRecordProfiles()) {
      Watch(off_the_record);
    }
  }
}

void ClairDownloads::OnProfileAdded(Profile* profile) {
  Watch(profile);
}

void ClairDownloads::OnProfileManagerDestroying() {
  profile_manager_observation_.Reset();
}

void ClairDownloads::OnOffTheRecordProfileCreated(Profile* off_the_record) {
  Watch(off_the_record);
}

void ClairDownloads::OnProfileWillBeDestroyed(Profile* profile) {
  notifiers_.erase(profile);
  profile_observations_.RemoveObservation(profile);
  Changed();
}

// static
ClairDownloadProgress ClairDownloads::Progress() {
  ClairDownloadProgress progress = {0, false, 0};
  if (DownloadStatusUpdater* updater =
          g_browser_process->download_status_updater()) {
    float fraction = 0;
    int count = 0;
    bool certain = updater->GetProgress(&fraction, &count);
    progress.count = count;
    progress.isIndeterminate = !certain;
    progress.fraction = fraction;
  }
  return progress;
}

bool ClairDownloads::IsFromThisSession(download::DownloadItem* item) const {
  return IsUserDownload(item) &&
         (session_start_.is_null() || item->GetStartTime() >= session_start_);
}

std::vector<download::DownloadItem*> ClairDownloads::SessionItems() {
  std::vector<download::DownloadItem*> session;
  for (const auto& [profile, notifier] : notifiers_) {
    content::DownloadManager* manager = notifier->GetManager();
    if (!manager) {
      continue;
    }
    content::DownloadManager::DownloadVector items;
    manager->GetAllDownloads(&items);
    for (download::DownloadItem* item : items) {
      if (IsFromThisSession(item)) {
        session.push_back(item);
      }
    }
  }
  return session;
}

NSArray<id<ClairDownload>>* ClairDownloads::Snapshot() {
  std::vector<download::DownloadItem*> session = SessionItems();
  std::ranges::sort(session, [](download::DownloadItem* a,
                                download::DownloadItem* b) {
    return a->GetStartTime() > b->GetStartTime();
  });
  NSMutableArray<id<ClairDownload>>* snapshot = [NSMutableArray array];
  for (download::DownloadItem* item : session) {
    ClairChromiumDownload* download = [[ClairChromiumDownload alloc] init];
    download.downloadID = base::SysUTF8ToNSString(item->GetGuid());
    download.fileName = NameOf(item);
    download.state = StateOf(item);
    if (item->GetState() == download::DownloadItem::CANCELLED &&
        cancelled_by_extension_.contains(item->GetGuid())) {
      download.state = ClairDownloadStateInterrupted;
      download.failure = ClairDownloadFailureCancelledByExtension;
    } else if (const download::DownloadInterruptReason reason = FailureOf(item);
               reason != download::DOWNLOAD_INTERRUPT_REASON_NONE) {
      download.state = ClairDownloadStateInterrupted;
      Explain(download, reason);
    }
    download.receivedBytes = item->GetReceivedBytes();
    download.totalBytes = std::max<int64_t>(item->GetTotalBytes(), 0);
    base::TimeDelta left;
    download.timeLeft = item->TimeRemaining(&left) ? left.InSecondsF() : -1;
    download.finishedAt = item->GetState() == download::DownloadItem::COMPLETE &&
                                  !item->GetEndTime().is_null()
                              ? item->GetEndTime().ToNSDate()
                              : nil;
    download.canResume = item->CanResume();
    download.isSeen = item->GetOpened() || seen_.contains(item->GetGuid());
    [snapshot addObject:download];
  }
  return snapshot;
}

download::DownloadItem* ClairDownloads::Find(const std::string& guid) {
  for (const auto& [profile, notifier] : notifiers_) {
    content::DownloadManager* manager = notifier->GetManager();
    if (download::DownloadItem* item =
            manager ? manager->GetDownloadByGuid(guid) : nullptr) {
      return item;
    }
  }
  return nullptr;
}

void ClairDownloads::KeepFile(content::DownloadManager* manager,
                              download::DownloadItem* item) {
  if (item->GetState() != download::DownloadItem::COMPLETE ||
      item->GetTargetFilePath().empty() ||
      KeptFile(PrefsOf(manager)->GetList(kFilesPref), item->GetGuid())) {
    return;
  }
  const base::FilePath& path = item->GetTargetFilePath();
  std::optional<std::string> bookmark = BookmarkOf(path);
  if (!bookmark) {
    return;
  }
  const std::string identity = IdentityOf(path);
  LeavePath(path, identity);
  ScopedListPrefUpdate files(PrefsOf(manager), kFilesPref);
  files->Append(base::DictValue()
                    .Set(kFileID, item->GetGuid())
                    .Set(kFileBookmark, *std::move(bookmark))
                    .Set(kFileIdentity, identity));
  while (files->size() > kMaxFiles) {
    files->erase(files->begin());
  }
}

void ClairDownloads::LeavePath(const base::FilePath& path,
                               const std::string& identity) {
  if (identity.empty()) {
    return;
  }
  for (const auto& [profile, notifier] : notifiers_) {
    content::DownloadManager* manager = notifier->GetManager();
    if (!manager) {
      continue;
    }
    // By the download's GUID.
    std::map<std::string, std::string> bookmarks;
    for (const base::Value& value : PrefsOf(manager)->GetList(kFilesPref)) {
      const base::DictValue* kept = value.GetIfDict();
      const std::string* guid = kept ? kept->FindString(kFileID) : nullptr;
      const std::string* its = kept ? kept->FindString(kFileIdentity) : nullptr;
      if (!guid || !its || its->empty() || *its == identity) {
        continue;
      }
      NSURL* file = ResolveBookmark(*kept);
      if (!file || IdentityOf(base::apple::NSURLToFilePath(file)) != identity) {
        continue;
      }
      const std::optional<base::FilePath> own = PathOfIdentity(*its, path);
      if (!own) {
        continue;
      }
      // Its file is gone for good: a bookmark that leads nowhere.
      std::optional<std::string> bookmark =
          own->empty() ? std::make_optional<std::string>() : BookmarkOf(*own);
      if (bookmark) {
        bookmarks[*guid] = *std::move(bookmark);
      }
    }
    if (bookmarks.empty()) {
      continue;
    }
    ScopedListPrefUpdate files(PrefsOf(manager), kFilesPref);
    for (base::Value& value : *files) {
      base::DictValue* kept = value.GetIfDict();
      const std::string* guid = kept ? kept->FindString(kFileID) : nullptr;
      if (auto found = guid ? bookmarks.find(*guid) : bookmarks.end();
          found != bookmarks.end()) {
        kept->Set(kFileBookmark, found->second);
      }
    }
  }
}

void ClairDownloads::ForgetFile(content::DownloadManager* manager,
                                download::DownloadItem* item) {
  if (KeptFile(PrefsOf(manager)->GetList(kFilesPref), item->GetGuid())) {
    ScopedListPrefUpdate(PrefsOf(manager), kFilesPref)
        ->EraseIf([item](const base::Value& file) {
          const std::string* id =
              file.is_dict() ? file.GetDict().FindString(kFileID) : nullptr;
          return id && *id == item->GetGuid();
        });
  }
}

bool ClairDownloads::IsFileOfAnother(download::DownloadItem* item,
                                     const std::string& identity) {
  for (const auto& [profile, notifier] : notifiers_) {
    content::DownloadManager* manager = notifier->GetManager();
    if (!manager) {
      continue;
    }
    const base::ListValue& files = PrefsOf(manager)->GetList(kFilesPref);
    content::DownloadManager::DownloadVector others;
    manager->GetAllDownloads(&others);
    for (download::DownloadItem* other : others) {
      if (other == item ||
          other->GetState() != download::DownloadItem::COMPLETE) {
        continue;
      }
      const base::DictValue* kept = KeptFile(files, other->GetGuid());
      const std::string* its = kept ? kept->FindString(kFileIdentity) : nullptr;
      if ((its && *its == identity) ||
          (other->GetEndTime() > item->GetEndTime() &&
           IdentityOf(other->GetTargetFilePath()) == identity)) {
        return true;
      }
    }
  }
  return false;
}

// A finished download's file is where its bookmark leads, or where it was saved
// for one with no bookmark, as from before Clair kept them.
NSURL* ClairDownloads::CurrentFile(content::DownloadManager* manager,
                                   download::DownloadItem* item) {
  if (item->GetState() == download::DownloadItem::IN_PROGRESS &&
      !item->GetFullPath().empty()) {
    NSURL* partial = base::apple::FilePathToNSURL(item->GetFullPath());
    return [partial checkResourceIsReachableAndReturnError:nil] ? partial : nil;
  }
  if (item->GetState() != download::DownloadItem::COMPLETE) {
    return nil;
  }
  NSURL* file = nil;
  if (const base::DictValue* kept = KeptFile(
          PrefsOf(manager)->GetList(kFilesPref), item->GetGuid())) {
    file = ResolveBookmark(*kept);
    // A bookmark leads to whatever is at the file's old path before it looks for
    // the file itself. Another file there is this one all the same when an app
    // saved it, which puts a new file in the old one's place, unless it's another
    // download's: LeavePath wrote the bookmark anew for one that saved there, but
    // not in a profile that wasn't loaded, or for one the user put there.
    const std::string* identity = kept->FindString(kFileIdentity);
    if (file && identity && !identity->empty()) {
      const base::FilePath path = base::apple::NSURLToFilePath(file);
      const std::string found = IdentityOf(path);
      if (!found.empty() && found != *identity && IsFileOfAnother(item, found)) {
        const std::optional<base::FilePath> own = PathOfIdentity(*identity, path);
        file = own && !own->empty() ? base::apple::FilePathToNSURL(*own) : nil;
      }
    }
  } else if (!item->GetTargetFilePath().empty()) {
    file = base::apple::FilePathToNSURL(item->GetTargetFilePath());
  }
  return [file checkResourceIsReachableAndReturnError:nil] && !IsInTrash(file)
             ? file
             : nil;
}

NSURL* ClairDownloads::FileOf(const std::string& guid) {
  for (const auto& [profile, notifier] : notifiers_) {
    content::DownloadManager* manager = notifier->GetManager();
    if (download::DownloadItem* item =
            manager ? manager->GetDownloadByGuid(guid) : nullptr) {
      return CurrentFile(manager, item);
    }
  }
  return nil;
}

NSURL* ClairDownloads::LatestFile() {
  std::vector<std::pair<content::DownloadManager*, download::DownloadItem*>>
      finished;
  for (const auto& [profile, notifier] : notifiers_) {
    content::DownloadManager* manager = notifier->GetManager();
    if (!manager) {
      continue;
    }
    content::DownloadManager::DownloadVector items;
    manager->GetAllDownloads(&items);
    for (download::DownloadItem* item : items) {
      if (item->GetState() == download::DownloadItem::COMPLETE &&
          IsUserDownload(item)) {
        finished.emplace_back(manager, item);
      }
    }
  }
  // From the newest back, looking at the disk only until a file is there. A
  // heap, as a long history needn't be sorted for its first few.
  const auto ended_before = [](const auto& a, const auto& b) {
    return a.second->GetEndTime() < b.second->GetEndTime();
  };
  std::ranges::make_heap(finished, ended_before);
  while (!finished.empty()) {
    std::ranges::pop_heap(finished, ended_before);
    const auto [manager, item] = finished.back();
    finished.pop_back();
    if (NSURL* file = CurrentFile(manager, item)) {
      return file;
    }
  }
  return nil;
}

// Chromium opens and shows a download where it saved it, so it's told where the
// file is first.
download::DownloadItem* ClairDownloads::ItemWithFile(const std::string& guid) {
  download::DownloadItem* item = Find(guid);
  NSURL* file = item ? FileOf(guid) : nil;
  if (!file) {
    return nullptr;
  }
  static_cast<download::DownloadItemImpl*>(item)->OnDownloadedFileMoved(
      base::apple::NSURLToFilePath(file));
  return item;
}

void ClairDownloads::Open(const std::string& guid) {
  // Chromium would open a running one once it finishes.
  if (download::DownloadItem* item = ItemWithFile(guid);
      item && item->GetState() == download::DownloadItem::COMPLETE) {
    seen_.insert(guid);
    item->OpenDownload();
    Changed();
  }
}

void ClairDownloads::ShowInFinder(const std::string& guid) {
  if (download::DownloadItem* item = ItemWithFile(guid)) {
    item->ShowDownloadInShell();
  }
}

void ClairDownloads::Cancel(const std::string& guid) {
  if (download::DownloadItem* item = Find(guid)) {
    item->Cancel(/*user_cancel=*/true);
  }
}

void ClairDownloads::Resume(const std::string& guid) {
  if (download::DownloadItem* item = Find(guid); item && item->CanResume()) {
    item->Resume(/*user_resume=*/true);
  }
}

void ClairDownloads::Discard(const std::string& guid) {
  if (download::DownloadItem* item = Find(guid)) {
    item->Remove();
  }
}

void ClairDownloads::MarkSeen() {
  for (download::DownloadItem* item : SessionItems()) {
    if (item->GetState() != download::DownloadItem::IN_PROGRESS) {
      seen_.insert(item->GetGuid());
    }
  }
  Changed();
}

void ClairDownloads::WillCancelForExtension(const std::string& guid) {
  cancelled_by_extension_.insert(guid);
}

// A download starts once where it's saved is decided, after the save dialog
// when the profile asks; a cancelled dialog leaves the path empty. Only the
// window whose tab, split pane or Peek holds the download's page is told,
// directly rather than through Flush, so the flight starts on this turn, before
// the snapshot that lists it.
void ClairDownloads::ReportIfStarted(download::DownloadItem* item) {
  const std::string& guid = item->GetGuid();
  if (started_.contains(guid)) {
    return;
  }
  content::WebContents* contents =
      content::DownloadItemUtils::GetWebContents(item);
  ClairBrowserWindow* holder =
      contents ? ClairBrowserWindow::FromWebContents(contents) : nullptr;
  if (holder) {
    origins_.insert_or_assign(guid, holder->browser()->GetSessionID());
  }
  download::DownloadItem::DownloadState state = item->GetState();
  if (state == download::DownloadItem::CANCELLED) {
    origins_.erase(guid);
    return;
  }
  if ((state != download::DownloadItem::IN_PROGRESS &&
       state != download::DownloadItem::COMPLETE) ||
      item->GetTargetFilePath().empty()) {
    return;
  }
  // The window holding the page now, or, with the page gone, the one that
  // last held it. A download no page of a window started has neither.
  if (!holder) {
    auto origin = origins_.find(guid);
    holder = origin == origins_.end() ? nullptr : WindowWithID(origin->second);
  }
  if (!holder) {
    return;
  }
  started_.insert(guid);
  origins_.erase(guid);
  if (id<ClairWindow> window = holder->clair_window()) {
    [window downloadDidStart:base::SysUTF8ToNSString(guid)
                    fromPage:IsFromPage(item)];
  }
}

void ClairDownloads::OnDownloadCreated(content::DownloadManager* manager,
                                       download::DownloadItem* item) {
  if (item->GetState() == download::DownloadItem::IN_PROGRESS) {
    // One that failed and goes on ends again, which the user hasn't seen.
    seen_.erase(item->GetGuid());
  }
  if (IsFromThisSession(item)) {
    ReportIfStarted(item);
    KeepFile(manager, item);
  }
  // Also for a download the list leaves out: the progress may count it.
  Changed();
}

void ClairDownloads::OnDownloadUpdated(content::DownloadManager* manager,
                                       download::DownloadItem* item) {
  OnDownloadCreated(manager, item);
}

void ClairDownloads::OnDownloadOpened(content::DownloadManager* manager,
                                      download::DownloadItem* item) {
  seen_.insert(item->GetGuid());
  Changed();
}

void ClairDownloads::OnDownloadRemoved(content::DownloadManager* manager,
                                       download::DownloadItem* item) {
  seen_.erase(item->GetGuid());
  cancelled_by_extension_.erase(item->GetGuid());
  started_.erase(item->GetGuid());
  origins_.erase(item->GetGuid());
  ForgetFile(manager, item);
  Changed();
}

// A running download updates many times a second; the windows hear at most
// once per run-loop turn, and nothing runs while no download changes, such as
// while one is paused.
void ClairDownloads::Changed() {
  if (flush_posted_) {
    return;
  }
  flush_posted_ = true;
  dispatch_async(dispatch_get_main_queue(), ^{
    ClairDownloads::Get().Flush();
  });
}

void ClairDownloads::Flush() {
  flush_posted_ = false;
  NSArray<id<ClairDownload>>* snapshot = Snapshot();
  const ClairDownloadProgress progress = Progress();
  for (ClairBrowserWindow* window : ClairBrowserWindow::All()) {
    [window->clair_window() downloadsDidChange:snapshot progress:progress];
  }
}
