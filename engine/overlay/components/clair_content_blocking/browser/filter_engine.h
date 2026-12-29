// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_FILTER_ENGINE_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_FILTER_ENGINE_H_

#include <memory>
#include <string>
#include <string_view>
#include <vector>

class GURL;

namespace clair {

// The engine that answers from the filter lists: adblock-rust, through the
// clair_adblock crate. It never changes once it's built, and may be built on
// one sequence and used on another.
class FilterEngine {
 public:
  // uBlock Origin's scriptlets and redirect resources, which engines share.
  class Resources {
   public:
    virtual ~Resources() = default;
    // Reads the text of resources.json. Never null: what can't be read is
    // logged and gives an empty set, so the lists' other rules still apply.
    static std::unique_ptr<Resources> Load(std::string_view json);
  };

  // A list's text, its directives resolved.
  struct List {
    std::string text;
    // Whether its rules may name the scriptlets uBlock Origin keeps for its
    // own lists.
    bool trusted = false;
  };

  struct Match {
    bool blocked = false;
    // For a blocked request, the data: URL to answer it with. Empty for none.
    std::string redirect;
  };

  // A selector, and declarations for what it finds.
  struct StyleRule {
    std::string selector;
    std::string style;
  };

  struct PageResources {
    std::vector<std::string> hide_selectors;
    std::vector<StyleRule> style_rules;
    std::vector<std::string> procedural_actions;
    std::vector<std::string> exceptions;
    std::string injected_script;
    bool generic_hide_disabled = false;
  };

  // Takes the lists' text, so that two copies of it aren't kept.
  static std::unique_ptr<FilterEngine> Build(std::vector<List> lists,
                                             const Resources& resources);

  virtual ~FilterEngine() = default;

  // Whether to block a request for `url` that a page or frame at `source`
  // makes. An empty `source` counts as another site. `type` is one of the
  // lists' names for a kind of request, such as "script" or "sub_frame".
  virtual Match Check(const GURL& url,
                      const GURL& source,
                      std::string_view type) const = 0;

  // What `$csp` rules add to a response's Content-Security-Policy. Empty for
  // nothing. `type` is "main_frame" or "sub_frame".
  virtual std::string CspDirectives(const GURL& url,
                                    const GURL& source,
                                    std::string_view type) const = 0;

  // What to hide and run in a document at `url`.
  virtual PageResources ResourcesFor(const GURL& url) const = 0;

  // The generic selectors that hide elements with one of `classes` or `ids`,
  // but for `exceptions`, which ResourcesFor() gave.
  virtual std::vector<std::string> GenericSelectors(
      const std::vector<std::string>& classes,
      const std::vector<std::string>& ids,
      const std::vector<std::string>& exceptions) const = 0;
};

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_FILTER_ENGINE_H_
