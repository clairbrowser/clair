// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_CONTENT_BLOCKING_SERVICE_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_CONTENT_BLOCKING_SERVICE_H_

#include <memory>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include "base/containers/flat_set.h"
#include "base/files/file_path.h"
#include "base/functional/callback.h"
#include "base/memory/raw_ptr.h"
#include "base/memory/scoped_refptr.h"
#include "base/no_destructor.h"
#include "base/timer/timer.h"
#include "url/gurl.h"

class PrefRegistrySimple;
class PrefService;

namespace base {
class SequencedTaskRunner;
}  // namespace base

namespace network {
class SharedURLLoaderFactory;
}  // namespace network

namespace clair {

class FilterChecker;
class FilterEngine;
class ListStore;
class ListUpdater;
class TrackingParameters;

// Clair's blocking of ads, trackers and cookie banners (content-blocking
// spec): which lists are on, which sites are excluded, and the engines built
// from the lists. One for the browser process, on the UI thread.
//
// The work is on two sequences. The build sequence reads and downloads lists
// and builds engines from them. The check sequence holds the finished engine
// and answers requests and pages (FilterChecker), so nothing a page does waits
// for a list. A second, small engine for pop-ups stays on the UI thread, where
// Chromium wants its answer at once.
//
// It applies nothing until Start(), whatever the preferences hold: ClairUI
// calls it when it has the switches that turn blocking off.
class ContentBlockingService {
 public:
  struct Params {
    Params();
    Params(Params&&);
    Params& operator=(Params&&);
    ~Params();

    raw_ptr<PrefService> local_state = nullptr;
    // Clair's data folder, and the app's folder of lists and resources.
    base::FilePath data_dir;
    base::FilePath bundle_dir;
    // Requests with no profile's state. Called on the UI thread.
    base::RepeatingCallback<scoped_refptr<network::SharedURLLoaderFactory>()>
        url_loader_factory;
    // Runs a task once the browser has started.
    base::RepeatingCallback<void(base::OnceClosure)> run_after_startup;
    // Runs when the lists that are on or the excluded sites change.
    base::RepeatingClosure on_changed;
    // For tests: no downloads, or downloads from this server.
    bool downloads_lists = true;
    std::optional<GURL> list_server;
  };

  static ContentBlockingService* Get();
  static void RegisterPrefs(PrefRegistrySimple* registry);

  ContentBlockingService(const ContentBlockingService&) = delete;
  ContentBlockingService& operator=(const ContentBlockingService&) = delete;

  // Called once, before anything else.
  void Init(Params params);

  // Starts blocking with the lists that are on. Later calls do nothing.
  void Start();

  // The lists that are on, in the catalog's order.
  std::vector<std::string> EnabledLists() const;
  // `as_defaults` leaves WereListsChosen() as it is.
  void SetEnabledLists(const std::vector<std::string>& ids, bool as_defaults);
  // Whether the lists that are on are ones the user chose.
  bool WereListsChosen() const;

  std::vector<std::string> ExcludedSites() const;
  void SetExcluded(const std::string& site, bool excluded);
  bool IsExcluded(std::string_view site) const;

  // Whether blocking has started and any list is on. Requests and pages needn't
  // be looked at otherwise.
  bool IsOn() const { return started_ && !enabled_.empty(); }
  bool has_started() const { return started_; }

  // Whether a list blocks `url` as a pop-up of a page at `source`.
  bool BlocksPopup(const GURL& url, const GURL& source) const;

  // What takes the tracking parameters off addresses. Null while no list of
  // trackers is on.
  const TrackingParameters* tracking_parameters() const {
    return tracking_parameters_.get();
  }

  // Lives on `check_runner()`, as long as the process.
  FilterChecker* checker() const { return checker_; }
  const scoped_refptr<base::SequencedTaskRunner>& check_runner() const {
    return check_runner_;
  }

 private:
  friend class base::NoDestructor<ContentBlockingService>;
  struct Engines;

  ContentBlockingService();
  ~ContentBlockingService();

  // Builds engines from the lists that are on. While a build runs, one more
  // follows it, however many changes come.
  void Rebuild();
  void OnBuilt(std::unique_ptr<Engines> engines);
  // Hands the engines over. Null for none.
  void UseEngines(std::unique_ptr<Engines> engines);
  static std::unique_ptr<Engines> Build(const ListStore* store,
                                        std::vector<std::string> ids);

  void OnStartupFinished();
  void CheckLists(bool only_missing);
  void OnListTimer();

  Params params_;
  bool started_ = false;
  bool startup_finished_ = false;
  base::flat_set<std::string> enabled_;
  base::flat_set<std::string> excluded_;

  bool building_ = false;
  bool build_again_ = false;
  // Whether the running build has a list that was turned off since.
  bool discard_build_ = false;

  std::unique_ptr<FilterEngine> popup_engine_;
  // The check sequence has it too.
  scoped_refptr<const TrackingParameters> tracking_parameters_;

  scoped_refptr<base::SequencedTaskRunner> build_runner_;
  scoped_refptr<base::SequencedTaskRunner> check_runner_;
  // On their sequences, for the life of the process, as this is.
  raw_ptr<FilterChecker> checker_ = nullptr;
  raw_ptr<ListStore> store_ = nullptr;
  raw_ptr<ListUpdater> updater_ = nullptr;

  base::OneShotTimer first_check_timer_;
  base::RepeatingTimer check_timer_;
};

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_CONTENT_BLOCKING_SERVICE_H_
