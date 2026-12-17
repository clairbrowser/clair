// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_CLAIR_DATA_RESET_H_
#define CHROME_BROWSER_CLAIR_CLAIR_DATA_RESET_H_

namespace clair {

// -[ClairHost deleteAllDataAndQuit] (add-data-reset design D2): quits without
// asking anything, and has DeleteDataIfRequested() delete Clair's data at the
// end of the quit. Does nothing while Clair is already quitting.
void DeleteAllDataAndQuit();

// browser_shutdown::SetTryingToQuit(false)'s hook (D2): the quit was called
// off, so a later one must delete nothing.
void DropDataReset();

// ChromeBrowserMainParts::PostDestroyThreads' hook (D1), after the last I/O in
// //chrome/browser: deletes Clair's data if a reset asked for it. There is no
// BrowserProcess, Local State or thread pool any more, and it may block.
void DeleteDataIfRequested();

// At launch, before ClairUI starts, with the default data folder only (D6):
// finishes what a reset of it was stopped in (D3). Deletes the preferences,
// web apps and keychain item it hadn't reached, and, in the background once
// start-up is over, the caches it moved aside. DowngradeManager does the same
// for the data folder.
void FinishInterruptedReset();

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_CLAIR_DATA_RESET_H_
