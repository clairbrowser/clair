// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#include "components/clair_content_blocking/browser/filter_engine.h"

#include <stdint.h>

#include <utility>

#include "base/containers/span.h"
#include "base/containers/span_rust.h"
#include "base/logging.h"
#include "components/clair_content_blocking/rust/lib.rs.h"
#include "url/gurl.h"

namespace clair {

namespace {

std::vector<std::string> ToStrings(const rust::Vec<rust::String>& values) {
  std::vector<std::string> strings;
  strings.reserve(values.size());
  for (const rust::String& value : values) {
    strings.emplace_back(value);
  }
  return strings;
}

class ResourcesImpl : public FilterEngine::Resources {
 public:
  explicit ResourcesImpl(rust::Box<adblock::Resources> resources)
      : resources_(std::move(resources)) {}

  const adblock::Resources& get() const { return *resources_; }

 private:
  const rust::Box<adblock::Resources> resources_;
};

class FilterEngineImpl : public FilterEngine {
 public:
  explicit FilterEngineImpl(rust::Box<adblock::Engine> engine)
      : engine_(std::move(engine)) {}

  Match Check(const GURL& url,
              const GURL& source,
              std::string_view type) const override {
    adblock::RequestMatch match =
        engine_->check_request(url.spec(), source.spec(), std::string(type));
    return {match.blocked, std::string(match.redirect)};
  }

  std::string CspDirectives(const GURL& url,
                            const GURL& source,
                            std::string_view type) const override {
    return std::string(
        engine_->csp_directives(url.spec(), source.spec(), std::string(type)));
  }

  PageResources ResourcesFor(const GURL& url) const override {
    const adblock::PageResources resources =
        engine_->page_resources(url.spec());
    PageResources result;
    result.hide_selectors = ToStrings(resources.hide_selectors);
    for (const adblock::StyleRule& rule : resources.style_rules) {
      result.style_rules.push_back(
          {std::string(rule.selector), std::string(rule.style)});
    }
    result.procedural_actions = ToStrings(resources.procedural_actions);
    result.exceptions = ToStrings(resources.exceptions);
    result.injected_script = std::string(resources.injected_script);
    result.generic_hide_disabled = resources.generic_hide_disabled;
    return result;
  }

  std::vector<std::string> GenericSelectors(
      const std::vector<std::string>& classes,
      const std::vector<std::string>& ids,
      const std::vector<std::string>& exceptions) const override {
    return ToStrings(engine_->generic_selectors(classes, ids, exceptions));
  }

 private:
  const rust::Box<adblock::Engine> engine_;
};

}  // namespace

// static
std::unique_ptr<FilterEngine::Resources> FilterEngine::Resources::Load(
    std::string_view json) {
  rust::String error;
  rust::Box<adblock::Resources> resources = adblock::load_resources(
      base::SpanToRustSlice(base::as_byte_span(json)), error);
  if (!error.empty()) {
    LOG(ERROR) << "Clair content blocking: can't read some resources: "
               << std::string(error);
  }
  return std::make_unique<ResourcesImpl>(std::move(resources));
}

// static
std::unique_ptr<FilterEngine> FilterEngine::Build(
    std::vector<List> lists,
    const Resources& resources) {
  rust::Box<adblock::EngineBuilder> builder = adblock::new_engine_builder();
  for (List& list : lists) {
    builder->add_list(base::SpanToRustSlice(base::as_byte_span(list.text)),
                      list.trusted);
    // The builder has its own copy.
    std::string().swap(list.text);
  }
  return std::make_unique<FilterEngineImpl>(adblock::build_engine(
      std::move(builder),
      static_cast<const ResourcesImpl&>(resources).get()));
}

}  // namespace clair
