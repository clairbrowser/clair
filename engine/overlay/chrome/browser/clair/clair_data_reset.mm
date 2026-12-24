// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/clair_data_reset.h"

#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <unistd.h>

#include <algorithm>
#include <initializer_list>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include "base/apple/bridging.h"
#include "base/apple/foundation_util.h"
#include "base/apple/scoped_cftyperef.h"
#include "base/command_line.h"
#include "base/files/file.h"
#include "base/files/file_enumerator.h"
#include "base/files/file_path.h"
#include "base/files/file_util.h"
#include "base/functional/bind.h"
#include "base/location.h"
#include "base/logging.h"
#include "base/path_service.h"
#include "base/process/launch.h"
#include "base/process/process.h"
#include "base/strings/strcat.h"
#include "base/strings/sys_string_conversions.h"
#include "base/task/single_thread_task_runner.h"
#include "base/task/thread_pool.h"
#include "chrome/browser/browser_process.h"
#include "chrome/browser/downgrade/downgrade_utils.h"
#include "chrome/browser/downgrade/user_data_downgrade.h"
#include "chrome/browser/download/download_core_service.h"
#include "chrome/browser/download/download_core_service_factory.h"
#include "chrome/browser/lifetime/application_lifetime_desktop.h"
#include "chrome/browser/lifetime/browser_shutdown.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/profiles/profile_manager.h"
#include "chrome/browser/web_applications/os_integration/mac/apps_folder_support.h"
#include "chrome/browser/web_applications/os_integration/mac/bundle_info_plist.h"
#include "chrome/browser/web_applications/os_integration/mac/web_app_auto_login_util.h"
#include "chrome/common/chrome_constants.h"
#include "chrome/common/chrome_paths.h"
#include "chrome/common/chrome_paths_internal.h"
#import "chrome/common/mac/app_mode_common.h"
#include "chrome/common/pref_names.h"
#include "components/os_crypt/common/keychain_password_mac.h"
#include "components/os_crypt/common/os_crypt_switches.h"
#include "components/prefs/pref_service.h"
#include "content/public/browser/browser_thread.h"
#include "crypto/apple/keychain_v2.h"
#include "crypto/apple/scoped_keychain_user_interaction_allowed.h"

namespace clair {

namespace {

using base::apple::CFToNSPtrCast;
using base::apple::NSToCFPtrCast;

// Whether the quit under way deletes Clair's data at its end. Only ever in
// memory, so a crash or a forced quit drops it.
bool g_reset_requested = false;

// --- The quit ---

// Cancels the downloads of `profile`, which may be off the record.
void CancelDownloadsOf(Profile* profile) {
  // Some profiles, like the System Profile, have no such service.
  if (DownloadCoreService* service =
          DownloadCoreServiceFactory::GetForBrowserContext(profile)) {
    service->CancelDownloads(
        DownloadCoreService::CancelDownloadsTrigger::kShutdown);
  }
}

// DownloadCoreService::CancelAllDownloads leaves out the downloads of
// off-the-record profiles.
void CancelEveryDownload() {
  for (Profile* profile :
       g_browser_process->profile_manager()->GetLoadedProfiles()) {
    CancelDownloadsOf(profile);
    for (Profile* off_the_record : profile->GetAllOffTheRecordProfiles()) {
      CancelDownloadsOf(off_the_record);
    }
  }
}

void QuitForReset() {
  if (browser_shutdown::IsTryingToQuit()) {
    return;
  }
  // An earlier relaunch that was called off mustn't reopen Clair.
  g_browser_process->local_state()->ClearPref(
      prefs::kRestartLastSessionOnShutdown);
  CancelEveryDownload();

  g_reset_requested = true;
  // What -[AppController tryToTerminateApplication] ends with, after its
  // questions, and as a silent exit, which skips the pages' own. Not
  // chrome::ExitIgnoreUnloadHandlers(), which goes through those questions: a
  // download moving to its final name can't be cancelled and still counts.
  chrome::MarkAsCleanShutdown();
  browser_shutdown::OnShutdownStarting(
      browser_shutdown::ShutdownType::kSilentExit);
  chrome::OnClosingAllBrowsers(true);
  chrome::CloseAllBrowsersAndQuit();
  if (!browser_shutdown::IsTryingToQuit()) {
    DropDataReset();
  }
}

// --- The folders ---

// The folder being reset, worked out before anything moves.
struct DataFolder {
  // As chrome::DIR_USER_DATA gives it.
  base::FilePath path;
  // Whether it's the default one, whose preferences and keychain item go too.
  bool is_default = false;
  // Whether `path` has to stay a folder: it, or the default path that leads to
  // it, is a symbolic link.
  bool is_linked = false;
  // Every name a web app made from the folder may know it by.
  std::vector<base::FilePath> names;
};

// Whether `path` is the default data folder, however either is named. False
// when that can't be told, which keeps what the default one uses too.
bool IsDefaultDataFolder(const base::FilePath& path) {
  base::FilePath default_path;
  if (!chrome::GetDefaultUserDataDirectory(&default_path)) {
    return false;
  }
  const base::FilePath resolved = base::MakeAbsoluteFilePath(path);
  return !resolved.empty() &&
         resolved == base::MakeAbsoluteFilePath(default_path);
}

DataFolder DataFolderAt(const base::FilePath& path) {
  DataFolder folder;
  folder.path = path;
  folder.is_default = IsDefaultDataFolder(path);
  folder.is_linked = base::IsLink(path);
  folder.names.push_back(path);
  const base::FilePath resolved = base::MakeAbsoluteFilePath(path);
  if (!resolved.empty()) {
    folder.names.push_back(resolved);
  }
  base::FilePath default_path;
  if (folder.is_default && chrome::GetDefaultUserDataDirectory(&default_path)) {
    folder.is_linked = folder.is_linked || base::IsLink(default_path);
    folder.names.push_back(default_path);
  }
  return folder;
}

// Whether nothing but Clair's own data is expected in `path`: it's neither the
// root, the home folder, nor the folders there that every app shares, nor does
// it hold one of them. --user-data-dir takes any of these.
bool IsSafeToDelete(const base::FilePath& path) {
  const base::FilePath resolved = base::MakeAbsoluteFilePath(path);
  if (resolved.empty() || resolved.DirName() == resolved) {
    return false;
  }
  std::vector<base::FilePath> shared = {
      base::apple::NSStringToFilePath(NSHomeDirectory())};
  for (const int key : std::initializer_list<int>{base::DIR_APP_DATA,
                                                  base::DIR_CACHE}) {
    if (!base::PathService::Get(key, &shared.emplace_back())) {
      return false;
    }
  }
  return std::ranges::none_of(shared, [&](const base::FilePath& folder) {
    const base::FilePath resolved_folder = base::MakeAbsoluteFilePath(folder);
    return path == folder || path.IsParent(folder) ||
           resolved == resolved_folder || resolved.IsParent(resolved_folder);
  });
}

// Beside the default data folder at `path` while a reset has moved it but not
// yet deleted everything else.
base::FilePath PendingMarker(const base::FilePath& path) {
  return path.DirName().Append(
      base::StrCat({path.BaseName().value(), ".RESET_PENDING"}));
}

// Moves `dir` out of the way, to a name a launch sweeps, in one quick step
// whatever its size. Not DowngradeManager::ProcessDowngrade, which leaves
// `First Run` behind and CHECKs that a downgrade was found. With `keep_dir`, or
// when it can't be renamed, moves what's in it into such a folder inside it.
// Returns the folder to delete, or an empty path when something is still in
// place.
base::FilePath MoveAside(const base::FilePath& dir, bool keep_dir) {
  if (!keep_dir) {
    const base::FilePath target =
        downgrade::GetTempDirNameForDelete(dir.DirName(), dir.BaseName());
    if (!target.empty() && downgrade::MoveWithoutFallback(dir, target)) {
      return target;
    }
  }
  const base::FilePath target =
      downgrade::GetTempDirNameForDelete(dir, dir.BaseName());
  // Leaving out the target itself: MoveContents would move it into itself,
  // over and over.
  if (!target.empty() &&
      downgrade::MoveContents(
          dir, target, base::BindRepeating([](const base::FilePath& name) {
            return name.FinalExtension() == downgrade::kDowngradeDeleteSuffix;
          }))) {
    return target;
  }
  return base::FilePath();
}

// Deletes `folders` in a process that outlives Clair, so the shutdown watchdog
// has nothing to cut off.
void DeleteInAnotherProcess(const std::vector<base::FilePath>& folders) {
  std::vector<std::string> command = {"/bin/rm", "-rf", "--"};
  for (const base::FilePath& folder : folders) {
    command.push_back(folder.value());
  }
  base::LaunchOptions options;
  // A signal to Clair's process group mustn't stop it.
  options.new_process_group = true;
  // Nor may it hold on to Clair's output, which a script may be reading to its
  // end. LaunchProcess opens standard input from /dev/null by itself.
  base::File null(base::FilePath("/dev/null"),
                  base::File::FLAG_OPEN | base::File::FLAG_WRITE);
  if (null.IsValid()) {
    options.fds_to_remap.emplace_back(null.GetPlatformFile(), STDOUT_FILENO);
    options.fds_to_remap.emplace_back(null.GetPlatformFile(), STDERR_FILENO);
  }
  if (!base::LaunchProcess(command, options).IsValid()) {
    LOG(ERROR) << "Clair: couldn't start deleting the data; the next launch "
                  "deletes it";
  }
}

// Deletes the folders in `dir` a reset renamed from `name`.
void DeleteMovedFolders(const base::FilePath& dir, const base::FilePath& name) {
  base::FileEnumerator folders(
      dir, /*recursive=*/false, base::FileEnumerator::DIRECTORIES,
      base::StrCat({name.value(), "*", downgrade::kDowngradeDeleteSuffix}));
  for (base::FilePath folder = folders.Next(); !folder.empty();
       folder = folders.Next()) {
    base::DeletePathRecursively(folder);
  }
}

void DeleteLeftoverCaches(const base::FilePath& cache) {
  // Beside the cache folder, and inside it where it couldn't be renamed.
  DeleteMovedFolders(cache.DirName(), cache.BaseName());
  DeleteMovedFolders(cache, cache.BaseName());
}

// --- Preferences ---

void DeletePreferences() {
  NSString* domain = NSBundle.mainBundle.bundleIdentifier;
  if (domain.length == 0) {
    LOG(ERROR) << "Clair: no bundle identifier; keeping the preferences";
    return;
  }
  [NSUserDefaults.standardUserDefaults removePersistentDomainForName:domain];
  if (!CFPreferencesAppSynchronize(NSToCFPtrCast(domain))) {
    LOG(ERROR) << "Clair: couldn't delete the preferences";
  }
}

// --- Web apps ---

// Whether the app at `bundle` was made from the data folder `names` name. Its
// Info.plist has a folder inside the data folder, or the data folder itself.
// Whole path components are compared, so "Clair" doesn't match "Clair Test".
bool IsWebAppOf(const base::FilePath& bundle,
                const std::vector<base::FilePath>& names) {
  NSDictionary* info = [NSDictionary
      dictionaryWithContentsOfURL:web_app::BundleInfoPlist::GetPlistURL(bundle)
                            error:nil];
  NSString* made_in = base::apple::ObjCCast<NSString>(
      info[app_mode::kCrAppModeUserDataDirKey]);
  if (made_in.length == 0) {
    return false;
  }
  const base::FilePath path = base::apple::NSStringToFilePath(made_in);
  return std::ranges::any_of(names, [&path](const base::FilePath& name) {
    return name == path || name.IsParent(path);
  });
}

// Whether `folder` holds nothing but what Chromium puts in the web apps'
// folder itself, its name's translations and its icon, or the Finder does.
bool HasNoWebApps(const base::FilePath& folder) {
  base::FileEnumerator items(
      folder, /*recursive=*/false,
      base::FileEnumerator::FILES | base::FileEnumerator::DIRECTORIES);
  for (base::FilePath item = items.Next(); !item.empty(); item = items.Next()) {
    const std::string name = item.BaseName().value();
    if (name != ".localized" && name != "Icon\r" && name != ".DS_Store") {
      return false;
    }
  }
  return items.GetError() == base::File::FILE_OK;
}

// Not DeleteAllShortcutsForProfile: Clair's web apps name no profile, so it
// finds nearly none, and it matches the data folder by the start of its path.
void DeleteWebApps(const std::vector<base::FilePath>& data_folder_names) {
  const base::FilePath folder = web_app::GetChromeAppsFolder();
  if (folder.empty()) {
    return;
  }
  for (const web_app::BundleInfoPlist& app :
       web_app::BundleInfoPlist::GetAllInPath(folder, /*recursive=*/true)) {
    if (!IsWebAppOf(app.bundle_path(), data_folder_names)) {
      continue;
    }
    web_app::WebAppAutoLoginUtil::GetInstance()->RemoveFromLoginItems(
        app.bundle_path());
    if (!base::DeletePathRecursively(app.bundle_path())) {
      LOG(ERROR) << "Clair: couldn't delete " << app.bundle_path();
    }
  }
  // Asking for the folder creates it.
  if (HasNoWebApps(folder)) {
    base::DeletePathRecursively(folder);
  }
}

// --- The keychain item ---
// "Clair Safe Storage" is the only one: Clair has no keychain-access-groups
// entitlement, so nothing else of Chromium's keeps an item.

// Deletes the items `query` matches by their references, which works where
// SecItemDelete refuses, with errSecInvalidOwnerEdit: an item Clair made while
// it was at another path. SecKeychainItemDelete is deprecated, and KeychainV2
// doesn't wrap it.
OSStatus DeleteKeychainItemsByReference(NSDictionary* query) {
  NSMutableDictionary* search = [query mutableCopy];
  // Only references. Asking for the password is what macOS may ask the user
  // about.
  search[CFToNSPtrCast(kSecReturnRef)] = @YES;
  search[CFToNSPtrCast(kSecMatchLimit)] = CFToNSPtrCast(kSecMatchLimitAll);
  base::apple::ScopedCFTypeRef<CFTypeRef> found;
  OSStatus status = crypto::apple::KeychainV2::GetInstance().ItemCopyMatching(
      NSToCFPtrCast(search), found.InitializeInto());
  if (status != errSecSuccess) {
    return status;
  }
  CFArrayRef items = base::apple::CFCast<CFArrayRef>(found.get());
  if (!items) {
    return errSecInternalError;
  }
  OSStatus result = errSecSuccess;
  for (CFIndex i = 0; i < CFArrayGetCount(items); ++i) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    status = SecKeychainItemDelete(
        (SecKeychainItemRef)CFArrayGetValueAtIndex(items, i));
#pragma clang diagnostic pop
    if (status != errSecSuccess && status != errSecItemNotFound) {
      result = status;
    }
  }
  return result;
}

void DeleteKeychainItem() {
  if (base::CommandLine::ForCurrentProcess()->HasSwitch(
          os_crypt::switches::kUseMockKeychain)) {
    return;
  }
  // A call that would need the user fails instead. The shutdown watchdog would
  // end Clair while macOS waited for an answer.
  OSStatus status = errSecSuccess;
  crypto::apple::ScopedKeychainUserInteractionAllowed no_prompts(
      /*allowed=*/false, &status);
  if (status != errSecSuccess) {
    LOG(ERROR) << "Clair: couldn't turn off keychain prompts (" << status
               << "); keeping the keychain item";
    return;
  }
  NSDictionary* query = @{
    CFToNSPtrCast(kSecClass) : CFToNSPtrCast(kSecClassGenericPassword),
    CFToNSPtrCast(kSecAttrService) :
        base::SysUTF8ToNSString(KeychainPassword::GetServiceName()),
    CFToNSPtrCast(kSecAttrAccount) :
        base::SysUTF8ToNSString(KeychainPassword::GetAccountName()),
  };
  status =
      crypto::apple::KeychainV2::GetInstance().ItemDelete(NSToCFPtrCast(query));
  if (status == errSecInvalidOwnerEdit) {
    status = DeleteKeychainItemsByReference(query);
  }
  if (status != errSecSuccess && status != errSecItemNotFound) {
    LOG(ERROR) << "Clair: couldn't delete the keychain item (" << status << ")";
  }
}

// What a reset of `data` deletes besides its folders, in order. Sparkle's
// cache in ~/Library/Caches stays, since the installer works from it as Clair
// quits, and ~/Library/HTTPStorages with it: only update checks use it.
void DeleteTheRest(const DataFolder& data) {
  if (data.is_default) {
    DeletePreferences();
  }
  DeleteWebApps(data.names);
  if (data.is_default) {
    DeleteKeychainItem();
  }
}

}  // namespace

void DeleteAllDataAndQuit() {
  if (browser_shutdown::IsTryingToQuit()) {
    return;
  }
  // In a task of its own, so no window closes under its own callback.
  base::SingleThreadTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE, base::BindOnce(&QuitForReset));
}

void DropDataReset() {
  g_reset_requested = false;
}

void DeleteDataIfRequested() {
  if (!std::exchange(g_reset_requested, false)) {
    return;
  }
  // Read once, and before anything moves: looking it up can create the folder.
  base::FilePath path;
  if (!base::PathService::Get(chrome::DIR_USER_DATA, &path) ||
      !IsSafeToDelete(path)) {
    LOG(ERROR) << "Clair: not deleting the data folder " << path;
    return;
  }
  const DataFolder data = DataFolderAt(path);
  base::FilePath cache;
  chrome::GetUserCacheDirectory(data.path, &cache);

  // What matters most goes first: the shutdown watchdog may end Clair at any
  // step. Now, not at the next launch, which may never come; and not through
  // DeleteProfileHelper, which makes a new profile when the last one goes and
  // leaves Local State, the preferences and the keychain item.
  const base::FilePath moved_data = MoveAside(data.path, data.is_linked);
  if (moved_data.empty()) {
    // Data that stays has to stay readable.
    LOG(ERROR) << "Clair: couldn't move the data folder; keeping the rest";
    return;
  }
  // From here, the next launch finishes the reset if this one is stopped.
  const base::FilePath marker = PendingMarker(data.path);
  if (data.is_default) {
    base::WriteFile(marker, "");
  }
  std::vector<base::FilePath> moved = {moved_data};
  // It's the data folder itself when that's outside Application Support.
  if (cache != data.path && base::DirectoryExists(cache) &&
      IsSafeToDelete(cache)) {
    const base::FilePath moved_cache = MoveAside(cache, base::IsLink(cache));
    if (moved_cache.empty()) {
      LOG(ERROR) << "Clair: couldn't move the caches";
    } else {
      moved.push_back(moved_cache);
    }
  }
  DeleteInAnotherProcess(moved);
  DeleteTheRest(data);
  if (data.is_default) {
    base::DeleteFile(marker);
  }
}

void FinishInterruptedReset() {
  base::FilePath path;
  if (!base::PathService::Get(chrome::DIR_USER_DATA, &path) ||
      !IsDefaultDataFolder(path)) {
    return;
  }
  // The marker goes first, so this never runs twice and reaches what the user
  // has made since. A data folder that's been in use, such as one put back
  // from a backup, isn't what the reset left, and keeps everything.
  const base::FilePath marker = PendingMarker(path);
  if (base::PathExists(marker) && base::DeleteFile(marker) &&
      !base::PathExists(path.Append(chrome::kFirstRunSentinel))) {
    DeleteTheRest(DataFolderAt(path));
  }

  base::FilePath cache;
  chrome::GetUserCacheDirectory(path, &cache);
  if (cache == path) {
    return;
  }
  // As DowngradeManager::DeleteMovedUserDataSoon does for the data folder.
  content::BrowserThread::PostBestEffortTask(
      FROM_HERE,
      base::ThreadPool::CreateTaskRunner(
          {base::MayBlock(), base::TaskPriority::BEST_EFFORT,
           base::TaskShutdownBehavior::CONTINUE_ON_SHUTDOWN}),
      base::BindOnce(&DeleteLeftoverCaches, cache));
}

}  // namespace clair
