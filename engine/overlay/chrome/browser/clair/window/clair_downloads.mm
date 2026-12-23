// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/window/clair_downloads.h"

#include <algorithm>

#include "base/process/process.h"
#include "base/strings/sys_string_conversions.h"
#include "chrome/browser/browser_process.h"
#include "chrome/browser/clair/window/clair_browser_window.h"
#include "chrome/browser/download/download_status_updater.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/profiles/profile_manager.h"
#include "chrome/browser/ui/browser.h"
#include "components/download/public/common/download_item.h"
#include "content/public/browser/download_item_utils.h"
#include "content/public/browser/download_manager.h"

@interface ClairChromiumDownload : NSObject <ClairDownload>
@property(nonatomic, copy) NSString* downloadID;
@property(nonatomic, copy) NSString* fileName;
@property(nonatomic) ClairDownloadState state;
@property(nonatomic) int64_t receivedBytes;
@property(nonatomic) int64_t totalBytes;
@property(nonatomic) BOOL needsDecision;
@property(nonatomic, copy, nullable) NSString* warningText;
@property(nonatomic) BOOL canResume;
@property(nonatomic) BOOL isSeen;
@end

@implementation ClairChromiumDownload
@end

namespace {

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
  // A store install's download isn't one the user asked for (D8 of
  // arc-extension-experience).
  return !item->IsTransient() &&
         item->GetDownloadSource() !=
             download::DownloadSource::EXTENSION_INSTALLER &&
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
    download.fileName = base::SysUTF8ToNSString(
        item->GetFileNameToReportUser().BaseName().AsUTF8Unsafe());
    download.state = StateOf(item);
    download.receivedBytes = item->GetReceivedBytes();
    download.totalBytes = std::max<int64_t>(item->GetTotalBytes(), 0);
    download.needsDecision = item->IsDangerous() || item->IsInsecure();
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

void ClairDownloads::Open(const std::string& guid) {
  if (download::DownloadItem* item = Find(guid);
      item && item->GetState() == download::DownloadItem::COMPLETE) {
    seen_.insert(guid);
    item->OpenDownload();
    Changed();
  }
}

void ClairDownloads::ShowInFinder(const std::string& guid) {
  if (download::DownloadItem* item = Find(guid)) {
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

void ClairDownloads::Keep(const std::string& guid) {
  if (download::DownloadItem* item = Find(guid)) {
    item->ValidateDangerousDownload();
  }
}

void ClairDownloads::Discard(const std::string& guid) {
  if (download::DownloadItem* item = Find(guid)) {
    item->Remove();
  }
}

void ClairDownloads::MarkSeen() {
  for (download::DownloadItem* item : SessionItems()) {
    if (item->GetState() == download::DownloadItem::COMPLETE) {
      seen_.insert(item->GetGuid());
    }
  }
  Changed();
}

// add-download-animation D1 and D2: a download starts once where it's
// saved is decided, after the save dialog when the profile asks; a cancelled
// dialog leaves the path empty. Only the window whose tab, split pane or Peek
// holds the download's page is told, directly rather than through Flush, so
// the flight starts on this turn, before the snapshot that lists it.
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
    [window downloadDidStart:base::SysUTF8ToNSString(guid)];
  }
}

void ClairDownloads::OnDownloadCreated(content::DownloadManager* manager,
                                       download::DownloadItem* item) {
  if (IsFromThisSession(item)) {
    ReportIfStarted(item);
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
  started_.erase(item->GetGuid());
  origins_.erase(item->GetGuid());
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
