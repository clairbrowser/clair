// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_LIST_UPDATER_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_LIST_UPDATER_H_

#include <map>
#include <memory>
#include <optional>
#include <string>
#include <vector>

#include "base/functional/callback.h"
#include "base/memory/raw_ref.h"
#include "base/memory/scoped_refptr.h"
#include "base/sequence_checker.h"
#include "components/clair_content_blocking/browser/list_store.h"
#include "components/clair_content_blocking/core/list_schedule.h"
#include "url/gurl.h"

namespace network {
class PendingSharedURLLoaderFactory;
class SharedURLLoaderFactory;
}  // namespace network

namespace clair {

struct BlockList;

// Downloads the lists that are on from their publishers and keeps them current
// (content-blocking spec, "Lists are kept current" and "What a list download
// sends"). It lives on the sequence of its ListStore. When a list is due is
// decided in core/list_schedule.h.
class ListUpdater {
 public:
  // `on_changed` runs after a round of checks that brought a newer copy of any
  // list. `list_server` stands for every publisher, for tests.
  ListUpdater(const ListStore& store,
              std::optional<GURL> list_server,
              base::RepeatingClosure on_changed);
  ListUpdater(const ListUpdater&) = delete;
  ListUpdater& operator=(const ListUpdater&) = delete;
  ~ListUpdater();

  // Checks the lists of `ids`, the ones that are on, one at a time: those that
  // are due or, with `only_missing`, those Clair has no copy of at all. Ends
  // the download of any other list.
  void Check(std::vector<std::string> ids,
             bool only_missing,
             std::unique_ptr<network::PendingSharedURLLoaderFactory> factory);

 private:
  class ListDownload;

  bool ShouldCheck(const BlockList& list, bool only_missing);
  void StartNext();
  // `copy` is null for a check that failed, and `changed` says whether it has
  // anything the stored copy lacks.
  void OnChecked(std::optional<ListStore::Copy> copy, bool changed);

  const raw_ref<const ListStore> store_;
  const std::optional<GURL> list_server_;
  const base::RepeatingClosure on_changed_;

  scoped_refptr<network::SharedURLLoaderFactory> factory_;
  std::vector<std::string> queue_;
  std::string current_;
  std::unique_ptr<ListDownload> download_;
  bool changed_ = false;
  // The checks that failed since the last success, by list ID.
  std::map<std::string, ListChecks, std::less<>> failures_;

  SEQUENCE_CHECKER(sequence_checker_);
};

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_LIST_UPDATER_H_
