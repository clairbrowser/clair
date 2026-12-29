// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#include "components/clair_content_blocking/browser/filter_checker.h"

#include <utility>

#include "components/clair_content_blocking/browser/filter_engine.h"

namespace clair {

FilterChecker::FilterChecker() {
  // Made on the UI thread and used on the check sequence.
  DETACH_FROM_SEQUENCE(sequence_checker_);
}

FilterChecker::~FilterChecker() = default;

void FilterChecker::SetEngine(std::unique_ptr<FilterEngine> engine) {
  DCHECK_CALLED_ON_VALID_SEQUENCE(sequence_checker_);
  engine_ = std::move(engine);
}

void FilterChecker::SetExcludedSites(base::flat_set<std::string> sites) {
  DCHECK_CALLED_ON_VALID_SEQUENCE(sequence_checker_);
  excluded_sites_ = std::move(sites);
}

const FilterEngine* FilterChecker::engine() const {
  DCHECK_CALLED_ON_VALID_SEQUENCE(sequence_checker_);
  return engine_.get();
}

bool FilterChecker::IsExcluded(std::string_view site) const {
  DCHECK_CALLED_ON_VALID_SEQUENCE(sequence_checker_);
  return excluded_sites_.contains(site);
}

}  // namespace clair
