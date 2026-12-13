// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_CLAIR_ONBOARDING_H_
#define CHROME_BROWSER_CLAIR_CLAIR_ONBOARDING_H_

#include "chrome/browser/ui/startup/startup_types.h"

class PrefRegistrySimple;
class Profile;

namespace base {
class CommandLine;
class FilePath;
}  // namespace base

namespace clair {

// add-onboarding design D1: whether onboarding is unfinished, a Local State
// boolean, false by default. Set on Chromium's first run of the data folder,
// cleared by Get Started (-[ClairHost finishOnboarding]).
inline constexpr char kOnboardingUnfinishedPref[] = "clair.onboarding_unfinished";

// import-into-first-run-profile design D1: whether the profile and Space
// Chromium's first run made are still unclaimed, so an import in onboarding
// may make them its own. A Local State boolean, false by default, set with
// kOnboardingUnfinishedPref on the first run, and cleared once an import
// uses the default profile or onboarding is finished.
inline constexpr char kFirstRunProfileUnclaimedPref[] =
    "clair.first_run_profile_unclaimed";

// Registers the preferences. clair::RegisterLocalStatePrefs calls it.
void RegisterOnboardingPrefs(PrefRegistrySimple* registry);

// clair::StartNativeLayer, once ClairUI has started: on Chromium's first run,
// marks onboarding unfinished. With no native layer, or a ClairUI without
// +showOnboarding, marks it finished, so nothing is held (D2).
void StartOnboarding();

// Whether onboarding is unfinished, as Local State says.
bool IsOnboardingUnfinished();

// import-into-first-run-profile D1: the import, about to use the default
// profile. Returns whether onboarding is unfinished and the first run's
// profile and Space were still unclaimed, in which case they're the import's
// to take over, and marks them claimed either way, so it returns true once.
bool ClaimFirstRunProfile();

// D2: StartupBrowserCreator::LaunchBrowser, about to open a launch's
// browser window. While onboarding is unfinished, keeps the launch to run
// again when it's finished, shows onboarding and returns true: the launch
// opens no window. Returns false otherwise, and the launch goes on.
bool HoldsStartupLaunch(const base::CommandLine& command_line,
                        Profile* profile,
                        const base::FilePath& cur_dir,
                        chrome::startup::IsProcessStartup process_startup,
                        chrome::startup::IsFirstRun is_first_run);

// D3: whether no browser window may open, because onboarding shows: from the
// first held launch until FinishOnboarding(). GetBrowserWindowCreationStatus-
// ForProfile refuses every browser while it's true.
bool OnboardingHoldsWindows();

// D3: -[AppController applicationShouldHandleReopen:hasVisibleWindows:].
// While onboarding shows, brings its window forward and returns true: the
// click is handled. Returns false otherwise.
bool HandleReopenForOnboarding();

// D2: -[ClairHost finishOnboarding]. Marks onboarding finished, stops holding
// windows back, and runs the launches it held, which open the first window.
// A second call does nothing.
void FinishOnboarding();

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_CLAIR_ONBOARDING_H_
