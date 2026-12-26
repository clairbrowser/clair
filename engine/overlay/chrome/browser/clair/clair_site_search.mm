// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/clair_site_search.h"

#import <Foundation/Foundation.h>

#include <memory>
#include <string>
#include <utility>

#include "base/callback_list.h"
#include "base/functional/bind.h"
#include "base/strings/sys_string_conversions.h"
#include "base/strings/utf_string_conversions.h"
#include "base/supports_user_data.h"
#include "chrome/browser/clair/clair_site_search_list.h"
#include "chrome/browser/profiles/profile.h"
#include "components/pref_registry/pref_registry_syncable.h"
#include "components/prefs/pref_service.h"
#include "components/search_engines/template_url.h"
#include "components/search_engines/template_url_data.h"
#include "components/search_engines/template_url_service.h"
#include "components/search_engines/template_url_starter_pack_data.h"

namespace clair {

namespace {

// Whether Chromium collected `engine` by itself as the user searched the site,
// and the user has never activated, edited or deactivated it.
bool IsUntouchedCollected(const TemplateURL& engine) {
  return engine.type() == TemplateURL::NORMAL &&
         engine.safe_for_autoreplace() &&
         engine.is_active() == TemplateURLData::ActiveStatus::kUnspecified &&
         engine.prepopulate_id() == 0 &&
         engine.starter_pack_id() ==
             template_url_starter_pack_data::StarterPackId::kNone;
}

void AddSiteSearches(Profile* profile, TemplateURLService* service) {
  PrefService* prefs = profile->GetPrefs();
  const int given = prefs->GetInteger(kSiteSearchesVersionPref);
  if (given >= kSiteSearchListVersion) {
    return;
  }
  // The user's settings, including a language set for Clair alone.
  const std::string region =
      base::SysNSStringToUTF8(NSLocale.currentLocale.regionCode);
  const std::string language =
      base::SysNSStringToUTF8(NSLocale.preferredLanguages.firstObject);
  for (const SiteSearch& site : SiteSearches(region, language)) {
    if (site.version <= given) {
      continue;
    }
    const std::u16string keyword = base::UTF8ToUTF16(site.keyword);
    if (const TemplateURL* existing =
            service->GetTemplateURLForKeyword(keyword);
        existing && !IsUntouchedCollected(*existing)) {
      continue;
    }
    TemplateURLData data;
    data.SetShortName(base::UTF8ToUTF16(site.name));
    data.SetKeyword(keyword);
    data.SetURL(site.url);
    // As an entry added in settings: Chromium neither replaces it nor collects
    // the site again. Add() removes the collected one it takes the place of.
    data.safe_for_autoreplace = false;
    data.is_active = TemplateURLData::ActiveStatus::kTrue;
    service->Add(std::make_unique<TemplateURL>(data));
  }
  prefs->SetInteger(kSiteSearchesVersionPref, kSiteSearchListVersion);
}

// Keeps the wait for a profile's search engines to load, as long as the
// profile.
class LoadWait : public base::SupportsUserData::Data {
 public:
  explicit LoadWait(base::CallbackListSubscription subscription)
      : subscription_(std::move(subscription)) {}

 private:
  base::CallbackListSubscription subscription_;
};

constexpr char kLoadWaitKey[] = "clair_site_search_load_wait";

}  // namespace

void RegisterSiteSearchPrefs(user_prefs::PrefRegistrySyncable* registry) {
  registry->RegisterIntegerPref(kSiteSearchesVersionPref, 0);
}

void AddSiteSearchesWhenLoaded(Profile* profile, TemplateURLService* service) {
  // Unretained: only `service` runs the callback, and it's a service of
  // `profile`'s, which outlives it.
  profile->SetUserData(
      kLoadWaitKey,
      std::make_unique<LoadWait>(service->RegisterOnLoadedCallback(
          base::BindOnce(&AddSiteSearches, base::Unretained(profile),
                         base::Unretained(service)))));
}

}  // namespace clair
