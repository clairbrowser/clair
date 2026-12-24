// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_CLAIR_DATA_RESET_H_
#define CHROME_BROWSER_CLAIR_CLAIR_DATA_RESET_H_

namespace clair {

// -[ClairHost deleteAllDataAndQuit]: quits without asking anything, and has
// DeleteDataIfRequested() delete Clair's data at the end of the quit. Does
// nothing while Clair is already quitting.
void DeleteAllDataAndQuit();

// browser_shutdown::SetTryingToQuit(false)'s hook: the quit was called off, so
// a later one must delete nothing.
void DropDataReset();

// ChromeBrowserMainParts::PostDestroyThreads' hook, after the last I/O in
// //chrome/browser: deletes Clair's data if a reset asked for it. There is no
// BrowserProcess, Local State or thread pool any more, and it may block.
void DeleteDataIfRequested();

// At launch, before ClairUI starts, with the default data folder only:
// finishes what a reset of it was stopped in. Deletes the preferences, web apps
// and keychain item it hadn't reached, and, in the background once start-up is
// over, the caches it moved aside. DowngradeManager does the same for the data
// folder.
void FinishInterruptedReset();

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_CLAIR_DATA_RESET_H_
