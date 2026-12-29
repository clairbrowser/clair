// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#include "components/clair_content_blocking/browser/content_blocking_service.h"

#include <algorithm>
#include <utility>

#include "base/check.h"
#include "base/check_op.h"
#include "base/functional/bind.h"
#include "base/functional/callback_helpers.h"
#include "base/logging.h"
#include "base/strings/string_util.h"
#include "base/task/bind_post_task.h"
#include "base/task/sequenced_task_runner.h"
#include "base/task/task_traits.h"
#include "base/task/thread_pool.h"
#include "base/time/time.h"
#include "base/timer/elapsed_timer.h"
#include "base/values.h"
#include "components/clair_content_blocking/browser/filter_checker.h"
#include "components/clair_content_blocking/browser/filter_engine.h"
#include "components/clair_content_blocking/browser/list_store.h"
#include "components/clair_content_blocking/browser/list_updater.h"
#include "components/clair_content_blocking/browser/tracking_parameters.h"
#include "components/clair_content_blocking/core/block_lists.h"
#include "components/clair_content_blocking/core/list_text.h"
#include "components/prefs/pref_registry_simple.h"
#include "components/prefs/pref_service.h"
#include "services/network/public/cpp/shared_url_loader_factory.h"

namespace clair {

namespace {

// The lists that are on, by catalog ID.
constexpr char kEnabledListsPref[] = "clair.content_blocking.enabled_lists";
// Whether the user ever changed them.
constexpr char kListsChosenPref[] = "clair.content_blocking.lists_chosen";
// Sites, as SiteOf() gives them.
constexpr char kExcludedSitesPref[] = "clair.content_blocking.excluded_sites";

constexpr base::TimeDelta kFirstCheckDelay = base::Minutes(1);
constexpr base::TimeDelta kCheckInterval = base::Hours(1);

base::flat_set<std::string> StringsOf(const base::ListValue& list) {
  std::vector<std::string> strings;
  for (const base::Value& value : list) {
    if (value.is_string() && !value.GetString().empty()) {
      strings.push_back(value.GetString());
    }
  }
  return strings;
}

base::ListValue ListOf(const base::flat_set<std::string>& strings) {
  base::ListValue list;
  for (const std::string& string : strings) {
    list.Append(string);
  }
  return list;
}

}  // namespace

ContentBlockingService::Params::Params() = default;
ContentBlockingService::Params::Params(Params&&) = default;
ContentBlockingService::Params& ContentBlockingService::Params::operator=(
    Params&&) = default;
ContentBlockingService::Params::~Params() = default;

// Each may be null, for none.
struct ContentBlockingService::Engines {
  std::unique_ptr<FilterEngine> all;
  std::unique_ptr<FilterEngine> popups;
  scoped_refptr<const TrackingParameters> tracking_parameters;
};

// static
ContentBlockingService* ContentBlockingService::Get() {
  static base::NoDestructor<ContentBlockingService> service;
  return service.get();
}

// static
void ContentBlockingService::RegisterPrefs(PrefRegistrySimple* registry) {
  registry->RegisterListPref(kEnabledListsPref);
  registry->RegisterBooleanPref(kListsChosenPref, false);
  registry->RegisterListPref(kExcludedSitesPref);
}

ContentBlockingService::ContentBlockingService() = default;
ContentBlockingService::~ContentBlockingService() = default;

void ContentBlockingService::Init(Params params) {
  CHECK(!params_.local_state);
  CHECK(params.local_state);
  params_ = std::move(params);

  // Lists the catalog no longer has are dropped as they're read.
  std::vector<std::string> enabled;
  for (const std::string& id :
       StringsOf(params_.local_state->GetList(kEnabledListsPref))) {
    if (FindBlockList(id)) {
      enabled.push_back(id);
    }
  }
  enabled_ = std::move(enabled);
  excluded_ = StringsOf(params_.local_state->GetList(kExcludedSitesPref));
}

void ContentBlockingService::Start() {
  CHECK(params_.local_state);
  if (started_) {
    return;
  }
  started_ = true;

  build_runner_ = base::ThreadPool::CreateSequencedTaskRunner(
      {base::MayBlock(), base::TaskPriority::USER_VISIBLE,
       base::TaskShutdownBehavior::SKIP_ON_SHUTDOWN});
  check_runner_ = base::ThreadPool::CreateSequencedTaskRunner(
      {base::TaskPriority::USER_BLOCKING,
       base::TaskShutdownBehavior::SKIP_ON_SHUTDOWN});
  checker_ = new FilterChecker();
  store_ = new ListStore(params_.data_dir.AppendASCII("Content Blocking")
                             .AppendASCII("lists"),
                         params_.bundle_dir);
  check_runner_->PostTask(
      FROM_HERE, base::BindOnce(&FilterChecker::SetExcludedSites,
                                base::Unretained(checker_.get()), excluded_));
  Rebuild();

  if (!params_.downloads_lists) {
    return;
  }
  // Unretained, here and below: this and what it made live as long as the
  // process.
  updater_ = new ListUpdater(
      *store_, params_.list_server,
      base::BindPostTaskToCurrentDefault(base::BindRepeating(
          &ContentBlockingService::Rebuild, base::Unretained(this))));
  // The network isn't there yet when ClairUI starts blocking.
  params_.run_after_startup.Run(base::BindOnce(
      &ContentBlockingService::OnStartupFinished, base::Unretained(this)));
}

void ContentBlockingService::OnStartupFinished() {
  startup_finished_ = true;
  CheckLists(/*only_missing=*/true);
  first_check_timer_.Start(
      // A test's server has the lists it wants used.
      FROM_HERE, params_.list_server ? base::Seconds(1) : kFirstCheckDelay,
      base::BindOnce(&ContentBlockingService::OnListTimer,
                     base::Unretained(this)));
  check_timer_.Start(FROM_HERE, kCheckInterval,
                     base::BindRepeating(&ContentBlockingService::OnListTimer,
                                         base::Unretained(this)));
}

std::vector<std::string> ContentBlockingService::EnabledLists() const {
  std::vector<std::string> ids;
  for (const BlockList& list : BlockLists()) {
    if (enabled_.contains(list.id)) {
      ids.emplace_back(list.id);
    }
  }
  return ids;
}

void ContentBlockingService::SetEnabledLists(
    const std::vector<std::string>& ids,
    bool as_defaults) {
  CHECK(params_.local_state);
  std::vector<std::string> known;
  for (const std::string& id : ids) {
    if (FindBlockList(id)) {
      known.push_back(id);
    }
  }
  const base::flat_set<std::string> before =
      std::exchange(enabled_, base::flat_set<std::string>(std::move(known)));
  if (!as_defaults) {
    params_.local_state->SetBoolean(kListsChosenPref, true);
  }
  if (enabled_ == before) {
    return;
  }
  params_.local_state->SetList(kEnabledListsPref, ListOf(enabled_));

  if (started_) {
    const bool turned_off = !std::ranges::includes(enabled_, before);
    if (turned_off) {
      // Nothing the list names is blocked from now on, even by the page the
      // user reloads at once. The other lists are back once they're built.
      discard_build_ = building_;
      UseEngines(nullptr);
    }
    Rebuild();
    CheckLists(/*only_missing=*/true);
  }
  params_.on_changed.Run();
}

bool ContentBlockingService::WereListsChosen() const {
  CHECK(params_.local_state);
  return params_.local_state->GetBoolean(kListsChosenPref);
}

std::vector<std::string> ContentBlockingService::ExcludedSites() const {
  return std::vector<std::string>(excluded_.begin(), excluded_.end());
}

void ContentBlockingService::SetExcluded(const std::string& site,
                                         bool excluded) {
  CHECK(params_.local_state);
  if (site.empty() || excluded == excluded_.contains(site)) {
    return;
  }
  if (excluded) {
    excluded_.insert(site);
  } else {
    excluded_.erase(site);
  }
  params_.local_state->SetList(kExcludedSitesPref, ListOf(excluded_));
  if (started_) {
    check_runner_->PostTask(
        FROM_HERE,
        base::BindOnce(&FilterChecker::SetExcludedSites,
                       base::Unretained(checker_.get()), excluded_));
  }
  params_.on_changed.Run();
}

bool ContentBlockingService::IsExcluded(std::string_view site) const {
  return excluded_.contains(site);
}

bool ContentBlockingService::BlocksPopup(const GURL& url,
                                         const GURL& source) const {
  return popup_engine_ && url.SchemeIsHTTPOrHTTPS() &&
         popup_engine_->Check(url, source, "popup").blocked;
}

void ContentBlockingService::Rebuild() {
  if (building_) {
    build_again_ = true;
    return;
  }
  if (enabled_.empty()) {
    UseEngines(nullptr);
    return;
  }
  building_ = true;
  discard_build_ = false;
  build_runner_->PostTaskAndReplyWithResult(
      FROM_HERE,
      base::BindOnce(&ContentBlockingService::Build,
                     base::Unretained(store_.get()), EnabledLists()),
      base::BindOnce(&ContentBlockingService::OnBuilt,
                     base::Unretained(this)));
}

void ContentBlockingService::OnBuilt(std::unique_ptr<Engines> engines) {
  building_ = false;
  if (!discard_build_) {
    UseEngines(std::move(engines));
  }
  if (std::exchange(build_again_, false)) {
    Rebuild();
  }
}

void ContentBlockingService::UseEngines(std::unique_ptr<Engines> engines) {
  popup_engine_ = engines ? std::move(engines->popups) : nullptr;
  tracking_parameters_ =
      engines ? std::move(engines->tracking_parameters) : nullptr;
  check_runner_->PostTask(
      FROM_HERE, base::BindOnce(&FilterChecker::SetTrackingParameters,
                                base::Unretained(checker_.get()),
                                tracking_parameters_));
  check_runner_->PostTask(
      FROM_HERE,
      base::BindOnce(&FilterChecker::SetEngine,
                     base::Unretained(checker_.get()),
                     engines ? std::move(engines->all) : nullptr));
}

// static
std::unique_ptr<ContentBlockingService::Engines> ContentBlockingService::Build(
    const ListStore* store,
    std::vector<std::string> ids) {
  const base::ElapsedTimer timer;
  // Read once. The app's copy doesn't change while it runs.
  static const base::NoDestructor<std::unique_ptr<FilterEngine::Resources>>
      resources([store] {
        const std::string json = store->ReadResources();
        return FilterEngine::Resources::Load(json.empty() ? "[]" : json);
      }());
  static const base::NoDestructor<scoped_refptr<const TrackingParameters>>
      tracking_parameters(
          TrackingParameters::Parse(store->ReadTrackingParameters()));

  auto engines = std::make_unique<Engines>();

  std::vector<FilterEngine::List> lists;
  std::vector<FilterEngine::List> popup_lists;
  for (const std::string& id : ids) {
    const BlockList& list = *FindBlockList(id);
    if (list.section == BlockListSection::kTrackers) {
      engines->tracking_parameters = *tracking_parameters;
    }
    std::optional<std::string> rules = store->ReadRules(list);
    // One that hasn't been downloaded yet, or can't be read, blocks nothing.
    if (!rules) {
      continue;
    }
    popup_lists.push_back({.text = PopupLines(*rules)});
    lists.push_back({.text = *std::move(rules), .trusted = list.is_trusted});
  }
  if (lists.empty()) {
    return engines;
  }
  const size_t count = lists.size();
  engines->all = FilterEngine::Build(std::move(lists), **resources);
  engines->popups = FilterEngine::Build(std::move(popup_lists), **resources);
  LOG(INFO) << "Clair content blocking: ready with " << count << " of "
            << ids.size() << " lists in " << timer.Elapsed().InMilliseconds()
            << " ms";
  return engines;
}

void ContentBlockingService::CheckLists(bool only_missing) {
  if (!updater_ || !startup_finished_) {
    return;
  }
  build_runner_->PostTask(
      FROM_HERE,
      base::BindOnce(&ListUpdater::Check, base::Unretained(updater_.get()),
                     EnabledLists(), only_missing,
                     params_.url_loader_factory.Run()->Clone()));
}

void ContentBlockingService::OnListTimer() {
  CheckLists(/*only_missing=*/false);
}

}  // namespace clair
