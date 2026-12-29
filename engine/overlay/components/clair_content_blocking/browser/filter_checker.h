// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_FILTER_CHECKER_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_FILTER_CHECKER_H_

#include <memory>
#include <string>
#include <string_view>

#include "base/containers/flat_set.h"
#include "base/memory/scoped_refptr.h"
#include "base/sequence_checker.h"

namespace clair {

class FilterEngine;
class TrackingParameters;

// What answers requests and pages: the engine there is, the tracking
// parameters and the excluded sites. It lives on the check sequence, for the life of the process, with
// everything that asks it.
class FilterChecker {
 public:
  FilterChecker();
  FilterChecker(const FilterChecker&) = delete;
  FilterChecker& operator=(const FilterChecker&) = delete;
  ~FilterChecker();

  // Takes over from the engine there was. Null for none, and nothing is
  // blocked.
  void SetEngine(std::unique_ptr<FilterEngine> engine);
  // Null for none, and addresses keep theirs.
  void SetTrackingParameters(
      scoped_refptr<const TrackingParameters> parameters);
  void SetExcludedSites(base::flat_set<std::string> sites);

  // Null while there is none.
  const FilterEngine* engine() const;
  const TrackingParameters* tracking_parameters() const;
  bool IsExcluded(std::string_view site) const;

 private:
  std::unique_ptr<FilterEngine> engine_;
  scoped_refptr<const TrackingParameters> tracking_parameters_;
  base::flat_set<std::string> excluded_sites_;

  SEQUENCE_CHECKER(sequence_checker_);
};

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_FILTER_CHECKER_H_
