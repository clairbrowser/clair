// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_CLAIR_EXPORTER_H_
#define CHROME_BROWSER_CLAIR_CLAIR_EXPORTER_H_

#include <optional>
#include <string>
#include <vector>

#include "base/files/file_path.h"
#include "base/functional/callback.h"

namespace clair {

// Why an export failed.
struct ExportFailure {
  // What couldn't be read: "profile", "bookmarks" or "history"; "disk" when a
  // file couldn't be written; or empty.
  std::string problem;
  // The profile it's about, or empty.
  std::string profile;
};

// Reads what an export holds of `profiles`, by ClairProfiles' IDs, for ClairUI
// to write to the user's file: their Spaces, favorites, pinned and Today tabs,
// bookmarks, store extensions and link rules, as the JSON `done` gets, whose
// shape -[ClairHost makeExportSnapshotOfProfiles:…] describes. Page icons, and
// history with `include_history`, can be large, so they're files it writes in
// `folder`, which the JSON names.
//
// A profile's Today tabs may not have come back yet since the launch, so each
// profile gets a member in the most recently active window first, which brings
// them back. Nothing else changes.
//
// `progress` gets the fraction done and the phase. `done` runs once, at the
// end, with a failure in place of the snapshot when anything but an icon
// couldn't be read, so that no export looks complete when it isn't. An export
// that gets no further for a minute, as when a profile's tabs never come back,
// fails too. One export runs at a time: another asked for meanwhile fails at
// once.
void MakeExportSnapshot(
    std::vector<std::string> profiles,
    bool include_history,
    const base::FilePath& folder,
    base::RepeatingCallback<void(double, const std::string&)> progress,
    base::OnceCallback<void(std::optional<std::string>, ExportFailure)> done);

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_CLAIR_EXPORTER_H_
