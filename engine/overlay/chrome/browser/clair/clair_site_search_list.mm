// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/clair_site_search_list.h"

#include <algorithm>
#include <iterator>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

namespace clair {

namespace {

// Amazon's stores by region, but for amazon.com, which every other region
// gets. Austria's address leads to Germany's store.
constexpr std::pair<std::string_view, std::string_view> kAmazonStores[] = {
    {"AE", "amazon.ae"},     {"AT", "amazon.de"},     {"AU", "amazon.com.au"},
    {"BE", "amazon.com.be"}, {"BR", "amazon.com.br"}, {"CA", "amazon.ca"},
    {"DE", "amazon.de"},     {"EG", "amazon.eg"},     {"ES", "amazon.es"},
    {"FR", "amazon.fr"},     {"GB", "amazon.co.uk"},  {"IE", "amazon.ie"},
    {"IN", "amazon.in"},     {"IT", "amazon.it"},     {"JP", "amazon.co.jp"},
    {"MX", "amazon.com.mx"}, {"NL", "amazon.nl"},     {"PL", "amazon.pl"},
    {"SA", "amazon.sa"},     {"SE", "amazon.se"},     {"SG", "amazon.sg"},
    {"TR", "amazon.com.tr"}, {"ZA", "amazon.co.za"},
};

// The languages whose Wikipedia edition has the same code. Any other gets the
// English one.
constexpr std::string_view kWikipediaEditions[] = {
    "ar", "bg", "ca", "cs", "da", "de", "el", "en", "es", "et", "eu",
    "fa", "fi", "fr", "he", "hi", "hr", "hu", "id", "it", "ja", "ka",
    "ko", "lt", "lv", "ms", "nl", "nn", "no", "pl", "pt", "ro", "ru",
    "sk", "sl", "sr", "sv", "ta", "th", "tr", "uk", "ur", "vi", "zh",
};

std::string AmazonStore(std::string_view region) {
  for (const auto& [code, store] : kAmazonStores) {
    if (code == region) {
      return std::string(store);
    }
  }
  return "amazon.com";
}

std::string WikipediaEdition(std::string_view language) {
  // Without a script or a region: "zh-Hant-TW" is "zh".
  const std::string_view code = language.substr(0, language.find_first_of("-_"));
  // macOS says Bokmål where Wikipedia says Norwegian.
  if (code == "nb") {
    return "no";
  }
  return std::ranges::find(kWikipediaEditions, code) !=
                 std::end(kWikipediaEditions)
             ? std::string(code)
             : "en";
}

}  // namespace

std::vector<SiteSearch> SiteSearches(std::string_view region,
                                     std::string_view language) {
  const std::string amazon = AmazonStore(region);
  // The Google and YouTube addresses survive ungoogled-chromium's domain
  // substitution because it rewrites only the files on its list, which
  // overlay files aren't on.
  return {
      {1, "Google Drive", "drive.google.com",
       "https://drive.google.com/drive/search?q={searchTerms}"},
      {1, "Gmail", "mail.google.com",
       "https://mail.google.com/mail/u/0/#search/{searchTerms}"},
      {1, "Google Maps", "maps.google.com",
       "https://www.google.com/maps/search/{searchTerms}"},
      {1, "Google Calendar", "calendar.google.com",
       "https://calendar.google.com/calendar/u/0/r/search?q={searchTerms}"},
      {1, "Google Docs", "docs.google.com",
       "https://docs.google.com/document/u/0/?q={searchTerms}"},
      {1, "Dropbox", "dropbox.com",
       "https://www.dropbox.com/search/personal?query={searchTerms}"},
      {1, "Amazon", amazon, "https://www." + amazon + "/s?k={searchTerms}"},
      {1, "GitHub", "github.com", "https://github.com/search?q={searchTerms}"},
      {1, "Figma", "figma.com",
       "https://www.figma.com/files/search?q={searchTerms}"},
      {1, "X", "x.com", "https://x.com/search?q={searchTerms}"},
      {1, "YouTube", "youtube.com",
       "https://www.youtube.com/results?search_query={searchTerms}"},
      {1, "Wikipedia", "wikipedia.org",
       "https://" + WikipediaEdition(language) +
           ".wikipedia.org/w/index.php?search={searchTerms}"},
      {1, "Reddit", "reddit.com",
       "https://www.reddit.com/search/?q={searchTerms}"},
      {1, "SoundCloud", "soundcloud.com",
       "https://soundcloud.com/search?q={searchTerms}"},
      {1, "LinkedIn", "linkedin.com",
       "https://www.linkedin.com/search/results/all/?keywords={searchTerms}"},
      {1, "Apple Music", "music.apple.com",
       "https://music.apple.com/search?term={searchTerms}"},
      {1, "Spotify", "spotify.com",
       "https://open.spotify.com/search/{searchTerms}"},
  };
}

}  // namespace clair
