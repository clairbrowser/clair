// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_CLAIR_CONTENT_BLOCKING_H_
#define CHROME_BROWSER_CLAIR_CLAIR_CONTENT_BLOCKING_H_

namespace clair {

// Gives ContentBlockingService what it needs of Chromium: Local State, the data
// folder, the app's lists and the network. Called once, before ClairUI starts.
// Nothing is blocked until ClairUI starts blocking, or a test's switch does.
void InitContentBlocking();

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_CLAIR_CONTENT_BLOCKING_H_
