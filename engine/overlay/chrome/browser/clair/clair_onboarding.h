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

// Registers the preference. clair::RegisterLocalStatePrefs calls it.
void RegisterOnboardingPrefs(PrefRegistrySimple* registry);

// clair::StartNativeLayer, once ClairUI has started: on Chromium's first run,
// marks onboarding unfinished. With no native layer, or a ClairUI without
// +showOnboarding, marks it finished, so nothing is held (D2).
void StartOnboarding();

// Whether onboarding is unfinished, as Local State says.
bool IsOnboardingUnfinished();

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
