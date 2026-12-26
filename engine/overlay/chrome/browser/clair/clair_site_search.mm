// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/clair_site_search.h"

#import <Foundation/Foundation.h>

#include <algorithm>
#include <memory>
#include <string>
#include <vector>

#include "base/callback_list.h"
#include "base/check_op.h"
#include "base/functional/bind.h"
#include "base/memory/raw_ptr.h"
#include "base/memory/scoped_refptr.h"
#include "base/strings/sys_string_conversions.h"
#include "base/strings/utf_string_conversions.h"
#include "base/supports_user_data.h"
#include "chrome/browser/clair/clair_site_search_list.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/webdata_services/web_data_service_factory.h"
#include "components/keyed_service/core/service_access_type.h"
#include "components/pref_registry/pref_registry_syncable.h"
#include "components/prefs/pref_service.h"
#include "components/search_engines/keyword_table.h"
#include "components/search_engines/keyword_web_data_service.h"
#include "components/search_engines/template_url.h"
#include "components/search_engines/template_url_data.h"
#include "components/search_engines/template_url_service.h"
#include "components/search_engines/template_url_starter_pack_data.h"
#include "components/webdata/common/web_data_results.h"
#include "components/webdata/common/web_data_service_consumer.h"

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

// Adds the sites a profile hasn't been given once its search engines have
// loaded, and records the list's version once the database has them. The
// profile owns it.
class SiteSearchAdder : public base::SupportsUserData::Data,
                        public WebDataServiceConsumer {
 public:
  SiteSearchAdder(Profile* profile, TemplateURLService* service)
      : profile_(profile) {
    // Unretained: the subscription ends with this, and only `service` runs the
    // callback.
    loaded_ = service->RegisterOnLoadedCallback(
        base::BindOnce(&SiteSearchAdder::Add, base::Unretained(this),
                       base::Unretained(service)));
  }

  // WebDataServiceConsumer: what the database has, after Add().
  void OnWebDataServiceRequestDone(
      WebDataServiceBase::Handle handle,
      std::unique_ptr<WDTypedResult> result) override {
    // Null when the database couldn't be opened.
    if (!result) {
      return;
    }
    CHECK_EQ(result->GetType(), KEYWORDS_RESULT);
    const KeywordTable::Keywords stored =
        static_cast<const WDResult<WDKeywordsResult>*>(result.get())
            ->GetValue()
            .keywords;
    for (const std::u16string& keyword : added_) {
      if (!std::ranges::contains(stored, keyword, &TemplateURLData::keyword)) {
        return;
      }
    }
    profile_->GetPrefs()->SetInteger(kSiteSearchesVersionPref,
                                     kSiteSearchListVersion);
  }

 private:
  void Add(TemplateURLService* service) {
    const int given =
        profile_->GetPrefs()->GetInteger(kSiteSearchesVersionPref);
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
      // As an entry added in settings: Chromium neither replaces it nor
      // collects the site again. Add() removes the collected one it takes the
      // place of.
      data.safe_for_autoreplace = false;
      data.is_active = TemplateURLData::ActiveStatus::kTrue;
      service->Add(std::make_unique<TemplateURL>(data));
      added_.push_back(keyword);
    }
    // The search engines count as loaded even when their database couldn't be
    // opened, and then the sites are only in memory. A version recorded before
    // they're stored would keep them from the profile for good, so read them
    // back first: GetKeywords() commits what's waiting to be written. Until
    // it's recorded, the next launch adds what's missing.
    if (scoped_refptr<KeywordWebDataService> database =
            WebDataServiceFactory::GetKeywordWebDataForProfile(
                profile_, ServiceAccessType::EXPLICIT_ACCESS)) {
      database->GetKeywords(this);
    }
  }

  const raw_ptr<Profile> profile_;
  // The keywords Add() added.
  std::vector<std::u16string> added_;
  base::CallbackListSubscription loaded_;
};

constexpr char kSiteSearchAdderKey[] = "clair_site_search_adder";

}  // namespace

void RegisterSiteSearchPrefs(user_prefs::PrefRegistrySyncable* registry) {
  registry->RegisterIntegerPref(kSiteSearchesVersionPref, 0);
}

void AddSiteSearchesWhenLoaded(Profile* profile, TemplateURLService* service) {
  profile->SetUserData(kSiteSearchAdderKey,
                       std::make_unique<SiteSearchAdder>(profile, service));
}

}  // namespace clair
