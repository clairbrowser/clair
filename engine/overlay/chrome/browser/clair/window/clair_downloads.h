// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_WINDOW_CLAIR_DOWNLOADS_H_
#define CHROME_BROWSER_CLAIR_WINDOW_CLAIR_DOWNLOADS_H_

#import <Foundation/Foundation.h>

#include <map>
#include <memory>
#include <set>
#include <string>
#include <vector>

#include "base/no_destructor.h"
#include "base/scoped_multi_source_observation.h"
#include "base/scoped_observation.h"
#include "base/time/time.h"
#import "chrome/browser/clair/ClairHost.h"
#include "chrome/browser/profiles/profile_manager_observer.h"
#include "chrome/browser/profiles/profile_observer.h"
#include "components/download/content/public/all_download_item_notifier.h"
#include "components/sessions/core/session_id.h"

class Profile;
class ProfileManager;

namespace user_prefs {
class PrefRegistrySyncable;
}  // namespace user_prefs

namespace download {
class DownloadItem;
}  // namespace download

// The sidebar's downloads, the same in every window: this session's downloads
// of every loaded profile, incognito and guest ones included, as snapshots, and
// the list's actions on them. One for the app. A profile's downloads go when
// Chromium unloads it.
//
// It keeps a bookmark of each finished download's file in the profile's prefs,
// so that a file moved or renamed on its volume is still found, after a
// relaunch too:
//
//   clair.downloads.files  [ { "id": "<GUID>", "bookmark": "<Base64>",
//                              "file": "<the file's ID on its volume>" }, … ]
//
// The file's ID tells it from a later download that took its old path, which is
// where the bookmark leads first; the bookmark is then made anew, empty when the
// file is gone. One kept before there was an ID has none.
//
// The oldest first, at most kMaxFiles of them. A download Chromium forgets, as
// when the user clears the browsing data, takes its bookmark with it, and an
// off-the-record profile's prefs are never written to disk.
class ClairDownloads : public ProfileManagerObserver,
                       public ProfileObserver,
                       public download::AllDownloadItemNotifier::Observer {
 public:
  static ClairDownloads& Get();

  // browser_prefs.cc, through clair::RegisterProfilePrefOverrides.
  static void RegisterProfilePrefs(user_prefs::PrefRegistrySyncable* registry);

  ClairDownloads(const ClairDownloads&) = delete;
  ClairDownloads& operator=(const ClairDownloads&) = delete;

  // Follows the downloads of `profile` and of its off-the-record profiles.
  // Guest and incognito profiles don't reach OnProfileAdded, so each window
  // also adds its own.
  void Watch(Profile* profile);

  // Newest first.
  NSArray<id<ClairDownload>>* Snapshot();

  // The whole app's download progress, from the DownloadStatusUpdater that
  // drives the Dock icon.
  static ClairDownloadProgress Progress();

  // Where a finished download's file is now, or nil when it's gone. A running
  // one's is the file it's being written to, once that's there.
  NSURL* FileOf(const std::string& guid);
  // Where the file of the download that finished last is now, of those whose
  // file is still there, of any session and of every profile followed, or nil.
  NSURL* LatestFile();

  void Open(const std::string& guid);
  void ShowInFinder(const std::string& guid);
  void Cancel(const std::string& guid);
  void Resume(const std::string& guid);
  void Discard(const std::string& guid);
  void MarkSeen();

  // downloads_api.cc, through clair::WillCancelDownloadForExtension.
  void WillCancelForExtension(const std::string& guid);

  // ProfileManagerObserver:
  void OnProfileAdded(Profile* profile) override;
  void OnProfileManagerDestroying() override;

  // ProfileObserver:
  void OnOffTheRecordProfileCreated(Profile* off_the_record) override;
  void OnProfileWillBeDestroyed(Profile* profile) override;

  // download::AllDownloadItemNotifier::Observer:
  void OnDownloadCreated(content::DownloadManager* manager,
                         download::DownloadItem* item) override;
  void OnDownloadUpdated(content::DownloadManager* manager,
                         download::DownloadItem* item) override;
  void OnDownloadOpened(content::DownloadManager* manager,
                        download::DownloadItem* item) override;
  void OnDownloadRemoved(content::DownloadManager* manager,
                         download::DownloadItem* item) override;

 private:
  friend class base::NoDestructor<ClairDownloads>;

  ClairDownloads();
  ~ClairDownloads() override;

  // This session's downloads, of every profile, in no order.
  std::vector<download::DownloadItem*> SessionItems();
  // GUIDs are unique across profiles.
  download::DownloadItem* Find(const std::string& guid);
  // A download whose file is there, once it knows where; else null.
  download::DownloadItem* ItemWithFile(const std::string& guid);
  bool IsFromThisSession(download::DownloadItem* item) const;
  // Where a finished download's file is now, or nil for one that's deleted or in
  // the Trash. A running one's is the file it's being written to, once that's
  // there.
  NSURL* CurrentFile(content::DownloadManager* manager,
                     download::DownloadItem* item);
  // Whether the file with this identity is that of a download other than `item`:
  // one that's known to have saved it, or that saved to its path later.
  bool IsFileOfAnother(download::DownloadItem* item,
                       const std::string& identity);
  // A download saved the file with this identity to `path`: the bookmarks that
  // would lead there are made anew where their own files are, so that they still
  // do once that download is forgotten.
  void LeavePath(const base::FilePath& path, const std::string& identity);
  // Keeps a bookmark of a finished download's file, unless it has one.
  void KeepFile(content::DownloadManager* manager,
                download::DownloadItem* item);
  void ForgetFile(content::DownloadManager* manager,
                  download::DownloadItem* item);
  // Tells the window whose page started a download that it started, once.
  void ReportIfStarted(download::DownloadItem* item);
  void Changed();
  void Flush();

  const base::Time session_start_;
  std::map<Profile*, std::unique_ptr<download::AllDownloadItemNotifier>>
      notifiers_;
  base::ScopedObservation<ProfileManager, ProfileManagerObserver>
      profile_manager_observation_{this};
  base::ScopedMultiSourceObservation<Profile, ProfileObserver>
      profile_observations_{this};
  // The downloads the user has seen since they ended, in whichever window.
  std::set<std::string> seen_;
  // Those an extension cancelled, which Chromium records as the user's doing.
  std::set<std::string> cancelled_by_extension_;
  // The downloads a window was told of starting, so one is reported once,
  // whichever window holds its tab then or later.
  std::set<std::string> started_;
  // The window whose page each download not yet reported was last seen in, by
  // its browser's session ID. A link with target="_blank" to a file opens a
  // tab that Chromium closes once the download starts, which can be before
  // where it's saved is decided; the download is then reported to the window
  // that held its page.
  std::map<std::string, SessionID> origins_;
  bool flush_posted_ = false;
};

#endif  // CHROME_BROWSER_CLAIR_WINDOW_CLAIR_DOWNLOADS_H_
