// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_LIST_STORE_H_
#define COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_LIST_STORE_H_

#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include "base/files/file_path.h"
#include "base/time/time.h"

namespace clair {

struct BlockList;

// The filter lists' files: those Clair downloaded, in its data folder, and the
// copies of EasyList and EasyPrivacy in the app. It reads and writes files, so
// it's used on one sequence that may block.
//
// A downloaded list is a folder named by the list's ID, with its files and
// metadata.json. It's replaced whole, so it never mixes two versions, and a
// folder that can't be read counts as none.
class ListStore {
 public:
  struct File {
    // An included file's name, relative to the list's own folder on its
    // server. Empty for the list's own file.
    std::string name;
    std::string text;
    // What the server gave to ask it later whether the file has changed.
    std::string etag;
    std::string last_modified;
  };

  struct Copy {
    // The list's own file first.
    std::vector<File> files;
    // The last check that succeeded, and how long until the next one.
    base::Time checked;
    base::TimeDelta lifetime;
  };

  // `lists_dir` needn't exist. `bundle_dir` is the app's folder of copies and
  // resources, which a bare engine lacks.
  ListStore(base::FilePath lists_dir, base::FilePath bundle_dir);
  ListStore(const ListStore&) = delete;
  ListStore& operator=(const ListStore&) = delete;
  ~ListStore();

  // The downloaded copy, or nullopt.
  std::optional<Copy> Read(std::string_view id) const;
  // Replaces the downloaded copy. False when it couldn't.
  bool Write(std::string_view id, const Copy& copy) const;

  // Whether the app has a copy of the list.
  bool IsBundled(std::string_view id) const;

  // The list's rules, from every file, with its directives resolved: the
  // downloaded copy's, or the app's when that's newer or the only one. Nullopt
  // when there is neither.
  std::optional<std::string> ReadRules(const BlockList& list) const;

  // The app's scriptlets and redirect resources. Empty when it has none.
  std::string ReadResources() const;
  // The app's list of tracking parameters. Empty when it has none.
  std::string ReadTrackingParameters() const;

 private:
  base::FilePath FolderOf(std::string_view id) const;
  std::optional<std::string> ReadBundled(std::string_view id) const;
  std::string ReadBundledFile(std::string_view name) const;

  const base::FilePath lists_dir_;
  const base::FilePath bundle_dir_;
};

}  // namespace clair

#endif  // COMPONENTS_CLAIR_CONTENT_BLOCKING_BROWSER_LIST_STORE_H_
