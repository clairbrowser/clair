// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_CORE_BLOCK_LISTS_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_CORE_BLOCK_LISTS_H_

#include <span>
#include <string_view>

namespace clair {

// The filter lists Clair offers (content-blocking spec, "Categories and their
// lists"). Plain C++, so scripts/engine/content-blocking.test.sh can test it
// without Chromium.

enum class BlockListSection {
  kAds,
  kTrackers,
  kCookieBanners,
  kRegional,
};

struct BlockList {
  // Stored in the preferences and names the list's folder, so it never changes.
  std::string_view id;
  // The publisher's name for it, shown untranslated.
  std::string_view name;
  BlockListSection section;
  // The publisher's page about it.
  std::string_view home_page;
  // Where the publisher serves it. A list that includes other files
  // (`!#include`) finds them beside this one.
  std::string_view url;
  // Whether it's on until the user chooses.
  bool is_default = false;
  // Whether its rules may name the scriptlets uBlock Origin keeps for its own
  // lists, such as those that set a cookie or click a button.
  bool is_trusted = false;
};

// Every list, in the order they're shown: by section, EasyList first.
std::span<const BlockList> BlockLists();

// Null for an ID the catalog doesn't have.
const BlockList* FindBlockList(std::string_view id);

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_CORE_BLOCK_LISTS_H_
