// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#include "components/clair_content_blocking/browser/list_store.h"

#include <algorithm>
#include <utility>

#include "base/files/file_util.h"
#include "base/json/json_reader.h"
#include "base/json/json_writer.h"
#include "base/json/values_util.h"
#include "base/logging.h"
#include "base/strings/strcat.h"
#include "base/strings/string_number_conversions.h"
#include "base/values.h"
#include "components/clair_content_blocking/core/block_lists.h"
#include "components/clair_content_blocking/core/list_schedule.h"
#include "components/clair_content_blocking/core/list_text.h"
#include "net/http/http_util.h"

namespace clair {

namespace {

constexpr char kMetadataFile[] = "metadata.json";
constexpr char kResourcesFile[] = "resources.json";
constexpr char kTrackingParametersFile[] = "query-filter.json";

// metadata.json's keys.
constexpr char kChecked[] = "checked";
constexpr char kLifetime[] = "lifetime";
constexpr char kFiles[] = "files";
constexpr char kName[] = "name";
constexpr char kSize[] = "size";
constexpr char kEtag[] = "etag";
constexpr char kLastModified[] = "last_modified";

// A file's name in the list's folder: its place, since its own name may have
// folders in it.
base::FilePath FileAt(const base::FilePath& folder, size_t index) {
  return folder.AppendASCII(
      base::StrCat({base::NumberToString(index), ".txt"}));
}

std::string StringOf(const base::DictValue& dict, const char* key) {
  const std::string* value = dict.FindString(key);
  return value ? *value : std::string();
}

// A validator goes back to the server in a header. Empty for one that can't,
// as in a file someone else changed.
std::string ValidatorOf(const base::DictValue& dict, const char* key) {
  std::string value = StringOf(dict, key);
  return net::HttpUtil::IsValidHeaderValue(value) ? value : std::string();
}

}  // namespace

ListStore::ListStore(base::FilePath lists_dir, base::FilePath bundle_dir)
    : lists_dir_(std::move(lists_dir)), bundle_dir_(std::move(bundle_dir)) {}

ListStore::~ListStore() = default;

std::optional<ListStore::Copy> ListStore::Read(std::string_view id) const {
  const base::FilePath folder = FolderOf(id);
  std::string json;
  if (!base::ReadFileToString(folder.AppendASCII(kMetadataFile), &json)) {
    return std::nullopt;
  }
  const std::optional<base::DictValue> metadata =
      base::JSONReader::ReadDict(json, base::JSON_PARSE_RFC);
  const base::ListValue* files = metadata ? metadata->FindList(kFiles) : nullptr;
  const std::optional<base::Time> checked =
      metadata ? base::ValueToTime(metadata->Find(kChecked)) : std::nullopt;
  const std::optional<int> lifetime =
      metadata ? metadata->FindInt(kLifetime) : std::nullopt;
  if (!files || files->empty() || files->size() > kMaxListFiles || !checked ||
      !lifetime) {
    LOG(WARNING) << "Clair content blocking: can't read " << id
                 << "'s metadata";
    return std::nullopt;
  }

  Copy copy;
  copy.checked = *checked;
  copy.lifetime = base::Seconds(
      std::clamp<int64_t>(*lifetime, kShortestLifetime, kLongestLifetime));
  for (size_t i = 0; i < files->size(); ++i) {
    const base::DictValue* entry = (*files)[i].GetIfDict();
    File file;
    if (!entry || !base::ReadFileToString(FileAt(folder, i), &file.text) ||
        entry->FindInt(kSize) != static_cast<int>(file.text.size())) {
      LOG(WARNING) << "Clair content blocking: can't read " << id;
      return std::nullopt;
    }
    file.name = StringOf(*entry, kName);
    file.etag = ValidatorOf(*entry, kEtag);
    file.last_modified = ValidatorOf(*entry, kLastModified);
    copy.files.push_back(std::move(file));
  }
  return copy;
}

bool ListStore::Write(std::string_view id, const Copy& copy) const {
  // Written beside the copy there is, which is set aside until this one is in
  // its place. A crash in between leaves no copy, and the next check downloads
  // the list again.
  const base::FilePath folder = FolderOf(id);
  const base::FilePath next = folder.AddExtensionASCII("new");
  const base::FilePath previous = folder.AddExtensionASCII("old");
  base::DeletePathRecursively(next);
  bool written = base::CreateDirectory(next);

  base::ListValue files;
  for (size_t i = 0; written && i < copy.files.size(); ++i) {
    const File& file = copy.files[i];
    written = base::WriteFile(FileAt(next, i), file.text);
    files.Append(base::DictValue()
                     .Set(kName, file.name)
                     .Set(kSize, static_cast<int>(file.text.size()))
                     .Set(kEtag, file.etag)
                     .Set(kLastModified, file.last_modified));
  }
  const std::optional<std::string> json = base::WriteJson(
      base::DictValue()
          .Set(kChecked, base::TimeToValue(copy.checked))
          .Set(kLifetime, static_cast<int>(copy.lifetime.InSeconds()))
          .Set(kFiles, std::move(files)));
  written = written && json &&
            base::WriteFile(next.AppendASCII(kMetadataFile), *json) &&
            base::DeletePathRecursively(previous) &&
            (!base::PathExists(folder) || base::Move(folder, previous));
  if (written && !base::Move(next, folder)) {
    base::Move(previous, folder);
    written = false;
  }
  if (!written) {
    PLOG(ERROR) << "Clair content blocking: can't save " << id;
    base::DeletePathRecursively(next);
    return false;
  }
  base::DeletePathRecursively(previous);
  return true;
}

bool ListStore::IsBundled(std::string_view id) const {
  return base::PathExists(
      bundle_dir_.AppendASCII(base::StrCat({id, ".txt"})));
}

std::optional<std::string> ListStore::ReadRules(const BlockList& list) const {
  std::optional<Copy> downloaded = Read(list.id);
  std::optional<std::string> bundled = ReadBundled(list.id);
  if (bundled && (!downloaded || IsBundledCopyNewer(
                                     *bundled, downloaded->files.front().text))) {
    return AssembleList(*bundled, [](const std::string&) -> const std::string* {
             return nullptr;
           }).text;
  }
  if (!downloaded) {
    return std::nullopt;
  }
  const std::vector<File>& files = downloaded->files;
  return AssembleList(files.front().text,
                      [&files](const std::string& name) -> const std::string* {
                        const auto found =
                            std::ranges::find(files, name, &File::name);
                        return found == files.end() ? nullptr : &found->text;
                      })
      .text;
}

std::string ListStore::ReadResources() const {
  return ReadBundledFile(kResourcesFile);
}

std::string ListStore::ReadTrackingParameters() const {
  return ReadBundledFile(kTrackingParametersFile);
}

base::FilePath ListStore::FolderOf(std::string_view id) const {
  return lists_dir_.AppendASCII(id);
}

std::optional<std::string> ListStore::ReadBundled(std::string_view id) const {
  std::string text;
  const base::FilePath path =
      bundle_dir_.AppendASCII(base::StrCat({id, ".txt"}));
  if (!base::PathExists(path) || !base::ReadFileToString(path, &text)) {
    return std::nullopt;
  }
  return text;
}

std::string ListStore::ReadBundledFile(std::string_view name) const {
  std::string text;
  const base::FilePath path = bundle_dir_.AppendASCII(name);
  if (base::PathExists(path) && !base::ReadFileToString(path, &text)) {
    LOG(ERROR) << "Clair content blocking: can't read " << path;
  }
  return text;
}

}  // namespace clair
