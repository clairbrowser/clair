// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_CLAIR_TAB_AUTO_CLOSE_H_
#define CHROME_BROWSER_CLAIR_CLAIR_TAB_AUTO_CLOSE_H_

#include <optional>

namespace clair {

// The UserDefaults key of Settings' "Automatically close unpinned tabs":
// hours, 0 for Off.
inline constexpr char kCloseUnpinnedTabsAfterHoursKey[] =
    "ClairCloseUnpinnedTabsAfterHours";
// Makes one hour of the setting this many seconds, for the runtime tests.
inline constexpr char kAutoCloseHourSecondsVariable[] =
    "CLAIR_TEST_AUTO_CLOSE_HOUR_SECONDS";

// The hours a stored value means, 72 for a missing or unknown one, or
// nullopt for Off.
std::optional<int> AutoCloseHoursFor(std::optional<int> stored);

// From now on, closes the Today tabs left idle for the chosen time, every five
// minutes and once each profile's session is restored. Called once, in the
// native layer's start-up; later calls do nothing.
void StartTabAutoClose();

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_CLAIR_TAB_AUTO_CLOSE_H_
