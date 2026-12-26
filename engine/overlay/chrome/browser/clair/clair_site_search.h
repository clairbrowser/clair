// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_CLAIR_SITE_SEARCH_H_
#define CHROME_BROWSER_CLAIR_CLAIR_SITE_SEARCH_H_

class Profile;
class TemplateURLService;

namespace user_prefs {
class PrefRegistrySyncable;
}

namespace clair {

// Profile pref: the version of the site search list (clair_site_search_list.h)
// the profile has been given, 0 for none. Clair adds only the sites of later
// versions, so one the user removed never comes back.
inline constexpr char kSiteSearchesVersionPref[] = "clair.site_searches_version";

// Registers the preference. clair::RegisterProfilePrefOverrides calls it.
void RegisterSiteSearchPrefs(user_prefs::PrefRegistrySyncable* registry);

// template_url_service_factory.cc, as a profile's search engines are created:
// adds the sites the profile hasn't been given yet, once the search engines
// have loaded. It doesn't load them, so nothing loads earlier than it would.
void AddSiteSearchesWhenLoaded(Profile* profile, TemplateURLService* service);

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_CLAIR_SITE_SEARCH_H_
