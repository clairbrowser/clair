#!/bin/bash
# Tests for the sites Clair adds to a profile's search engines, in
# engine/overlay/chrome/browser/clair/clair_site_search_list.mm. Run directly:
# ./scripts/engine/site-search-list.test.sh
#
# The list is plain C++, so this compiles it with the system's clang rather
# than in a Chromium build, and checks the list's rules (versions, unique
# keywords, addresses that take a search) and which Amazon store and Wikipedia
# edition each region and language gets.

set -uo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
overlay="$script_dir/../../engine/overlay"

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

cat >"$workdir/test.cc" <<'EOF'
#include <algorithm>
#include <cstdio>
#include <set>
#include <string>

#include "chrome/browser/clair/clair_site_search_list.h"

using clair::kSiteSearchListVersion;
using clair::SiteSearch;
using clair::SiteSearches;

static int failures = 0;

static void check(const std::string& description, bool passed) {
  std::printf("%s %s\n", passed ? "ok      " : "FAIL    ", description.c_str());
  if (!passed) {
    ++failures;
  }
}

static SiteSearch Named(const char* name, const char* region, const char* language) {
  for (const SiteSearch& site : SiteSearches(region, language)) {
    if (site.name == name) {
      return site;
    }
  }
  return {};
}

static void CheckAmazon(const char* region, const std::string& store) {
  const SiteSearch site = Named("Amazon", region, "en");
  check("Amazon in \"" + std::string(region) + "\" is " + store,
        site.keyword == store && site.url == "https://www." + store + "/s?k={searchTerms}");
}

static void CheckWikipedia(const char* language, const std::string& edition) {
  const SiteSearch site = Named("Wikipedia", "US", language);
  check("Wikipedia in \"" + std::string(language) + "\" is " + edition,
        site.keyword == "wikipedia.org" &&
            site.url == "https://" + edition + ".wikipedia.org/w/index.php?search={searchTerms}");
}

int main() {
  const auto sites = SiteSearches("US", "en-US");
  std::set<std::string> keywords;
  int version = 1;
  bool ascending = true;
  bool usable = true;
  for (const SiteSearch& site : sites) {
    keywords.insert(site.keyword);
    ascending = ascending && site.version >= version;
    version = site.version;
    usable = usable && !site.name.empty() && site.url.starts_with("https://") &&
             site.url.find("{searchTerms}") != std::string::npos;
  }
  check("version 1 has 17 sites",
        std::ranges::count_if(sites, [](const SiteSearch& site) { return site.version == 1; }) == 17);
  check("no two sites share a keyword", keywords.size() == sites.size());
  check("new sites are appended, with a later version", ascending);
  check("the list's version is its newest site's", version == kSiteSearchListVersion);
  check("every site has a name and an https address that takes a search", usable);

  CheckAmazon("US", "amazon.com");
  CheckAmazon("DE", "amazon.de");
  CheckAmazon("AT", "amazon.de");
  CheckAmazon("GB", "amazon.co.uk");
  CheckAmazon("AU", "amazon.com.au");
  CheckAmazon("NO", "amazon.com");
  CheckAmazon("", "amazon.com");

  CheckWikipedia("en-US", "en");
  CheckWikipedia("de", "de");
  CheckWikipedia("pt-BR", "pt");
  CheckWikipedia("zh-Hant-TW", "zh");
  CheckWikipedia("nb-NO", "no");
  CheckWikipedia("tlh", "en");
  CheckWikipedia("", "en");

  if (failures > 0) {
    std::printf("%d failed\n", failures);
    return 1;
  }
  std::printf("All passed\n");
  return 0;
}
EOF

if ! clang++ -std=c++20 -O1 -I "$overlay" -x c++ "$overlay/chrome/browser/clair/clair_site_search_list.mm" \
  -x c++ "$workdir/test.cc" -o "$workdir/test"; then
  echo "FAIL     the list doesn't compile"
  exit 1
fi
"$workdir/test"
