// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/clair_onboarding.h"

#import <Foundation/Foundation.h>

#include <utility>
#include <vector>

#include "base/check.h"
#include "base/command_line.h"
#include "base/files/file_path.h"
#include "base/functional/bind.h"
#include "base/logging.h"
#include "base/memory/weak_ptr.h"
#include "base/no_destructor.h"
#include "base/task/sequenced_task_runner.h"
#include "chrome/browser/browser_process.h"
#include "chrome/browser/clair/clair_native_layer.h"
#include "chrome/browser/first_run/first_run.h"
#include "chrome/browser/lifetime/browser_shutdown.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/profiles/profile_manager.h"
#include "chrome/browser/ui/startup/startup_browser_creator.h"
#include "components/prefs/pref_registry_simple.h"
#include "components/prefs/pref_service.h"

namespace clair {

namespace {

// D2: a launch held back, with what StartupBrowserCreator::LaunchBrowser was
// given, to run again when onboarding is finished.
struct HeldLaunch {
  base::CommandLine command_line;
  base::WeakPtr<Profile> profile;
  base::FilePath cur_dir;
  chrome::startup::IsProcessStartup process_startup;
  chrome::startup::IsFirstRun is_first_run;
};

std::vector<HeldLaunch>& HeldLaunches() {
  static base::NoDestructor<std::vector<HeldLaunch>> launches;
  return *launches;
}

// D3: true from the first held launch until FinishOnboarding().
bool g_holds_windows = false;

PrefService* LocalState() {
  return g_browser_process ? g_browser_process->local_state() : nullptr;
}

void SetUnfinished(bool unfinished) {
  if (PrefService* state = LocalState()) {
    state->SetBoolean(kOnboardingUnfinishedPref, unfinished);
  }
}

// import-into-first-run-profile D1.
void SetFirstRunProfileUnclaimed(bool unclaimed) {
  if (PrefService* state = LocalState()) {
    state->SetBoolean(kFirstRunProfileUnclaimedPref, unclaimed);
  }
}

// Runs the held launches, as Chromium's OpenNewWindowForFirstRun does after
// its own first run flow: a new StartupBrowserCreator each, with the
// arguments kept, "process startup" included, so session restore and the
// startup settings apply as on any launch.
void RunHeldLaunches() {
  if (browser_shutdown::IsTryingToQuit()) {
    return;
  }
  std::vector<HeldLaunch> launches = std::move(HeldLaunches());
  HeldLaunches().clear();
  bool launched = false;
  for (HeldLaunch& launch : launches) {
    // A profile that has gone since, as one deleted meanwhile, is dropped.
    if (!launch.profile) {
      continue;
    }
    StartupBrowserCreator creator;
    creator.LaunchBrowser(launch.command_line, launch.profile.get(),
                          launch.cur_dir, launch.process_startup,
                          launch.is_first_run,
                          /*restore_tabbed_browser=*/true);
    launched = true;
  }
  if (launched) {
    return;
  }
  // None left: a window for the last used profile, as a launch would open.
  Profile* profile = ProfileManager::GetLastUsedProfile();
  if (!profile) {
    LOG(ERROR) << "Onboarding: no profile to open the first window in";
    return;
  }
  StartupBrowserCreator creator;
  creator.LaunchBrowser(*base::CommandLine::ForCurrentProcess(), profile,
                        base::FilePath(),
                        chrome::startup::IsProcessStartup::kNo,
                        chrome::startup::IsFirstRun::kNo,
                        /*restore_tabbed_browser=*/true);
}

}  // namespace

void RegisterOnboardingPrefs(PrefRegistrySimple* registry) {
  registry->RegisterBooleanPref(kOnboardingUnfinishedPref, false);
  registry->RegisterBooleanPref(kFirstRunProfileUnclaimedPref, false);
}

void StartOnboarding() {
  CHECK(LocalState());
  if (!CanShowOnboarding()) {
    // D2: a ClairUI without onboarding, or none: nothing is held, and the
    // next ClairUI with it won't show it for this data folder.
    if (IsOnboardingUnfinished()) {
      LOG(WARNING) << "Onboarding: ClairUI can't show it; marking it finished";
    }
    SetUnfinished(false);
    SetFirstRunProfileUnclaimed(false);
    return;
  }
  // D1: only Chromium's first run of the data folder makes it unfinished;
  // --force-first-run counts as one, --no-first-run never does.
  if (first_run::IsChromeFirstRun()) {
    SetUnfinished(true);
    // import-into-first-run-profile D1: the profile and Space this run makes
    // are placeholders until an import or Get Started claims them.
    SetFirstRunProfileUnclaimed(true);
  }
}

bool IsOnboardingUnfinished() {
  PrefService* state = LocalState();
  return state && state->GetBoolean(kOnboardingUnfinishedPref);
}

bool ClaimFirstRunProfile() {
  PrefService* state = LocalState();
  if (!state || !state->GetBoolean(kFirstRunProfileUnclaimedPref)) {
    return false;
  }
  SetFirstRunProfileUnclaimed(false);
  return IsOnboardingUnfinished();
}

bool HoldsStartupLaunch(const base::CommandLine& command_line,
                        Profile* profile,
                        const base::FilePath& cur_dir,
                        chrome::startup::IsProcessStartup process_startup,
                        chrome::startup::IsFirstRun is_first_run) {
  if (!profile || !IsOnboardingUnfinished() || !CanShowOnboarding()) {
    return false;
  }
  HeldLaunches().push_back({command_line, profile->GetWeakPtr(), cur_dir,
                            process_startup, is_first_run});
  if (!g_holds_windows) {
    g_holds_windows = true;
    // After the launch has returned, so ClairUI shows its window outside
    // Chromium's start-up code.
    base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
        FROM_HERE, base::BindOnce([] {
          if (g_holds_windows) {
            ShowOnboarding();
          }
        }));
  }
  return true;
}

bool OnboardingHoldsWindows() {
  return g_holds_windows;
}

bool HandleReopenForOnboarding() {
  if (!g_holds_windows) {
    return false;
  }
  ShowOnboarding();
  return true;
}

void FinishOnboarding() {
  CHECK([NSThread isMainThread]);
  if (!g_holds_windows && !IsOnboardingUnfinished()) {
    return;
  }
  SetUnfinished(false);
  // import-into-first-run-profile D1: without an import that took them over,
  // the first run's profile and Space are the user's.
  SetFirstRunProfileUnclaimed(false);
  // Written now, so a crash right after Get Started doesn't bring onboarding
  // back.
  LocalState()->CommitPendingWrite();
  g_holds_windows = false;
  // After ClairUI's call has returned, as a launch would run.
  base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE, base::BindOnce(&RunHeldLaunches));
}

}  // namespace clair
