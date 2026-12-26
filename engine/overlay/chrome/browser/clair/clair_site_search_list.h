// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_CLAIR_SITE_SEARCH_LIST_H_
#define CHROME_BROWSER_CLAIR_CLAIR_SITE_SEARCH_LIST_H_

#include <string>
#include <string_view>
#include <vector>

namespace clair {

// The sites every profile can search from the command bar (search-engine spec,
// "Site searches in every profile"). Plain C++, so
// scripts/engine/site-search-list.test.sh can test it without Chromium.
//
// To add a site, append it to the list with the next version and raise
// kSiteSearchListVersion to it. A profile that has the earlier versions then
// gets that site alone.

// The version of the list: the highest a site in it has.
inline constexpr int kSiteSearchListVersion = 1;

struct SiteSearch {
  // The version of the list that added it.
  int version = 0;
  // As the command bar shows it, "Search <name>".
  std::string name;
  std::string keyword;
  // The search address, with Chromium's {searchTerms}.
  std::string url;
};

// The sites, in the order they're added, which decides which one the command
// bar offers when the text starts several keywords. `region` is the Mac's
// region code ("DE"), which picks Amazon's store. `language` is its first
// preferred language ("pt-BR"), which picks Wikipedia's edition.
std::vector<SiteSearch> SiteSearches(std::string_view region,
                                     std::string_view language);

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_CLAIR_SITE_SEARCH_LIST_H_
