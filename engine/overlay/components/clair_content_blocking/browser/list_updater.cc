// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#include "components/clair_content_blocking/browser/list_updater.h"

#include <stddef.h>

#include <algorithm>
#include <string_view>
#include <utility>

#include "base/functional/bind.h"
#include "base/logging.h"
#include "base/memory/raw_ptr.h"
#include "base/notreached.h"
#include "base/strings/strcat.h"
#include "base/time/time.h"
#include "components/clair_content_blocking/core/block_lists.h"
#include "components/clair_content_blocking/core/list_text.h"
#include "net/base/load_flags.h"
#include "net/base/net_errors.h"
#include "net/base/url_util.h"
#include "net/http/http_request_headers.h"
#include "net/http/http_response_headers.h"
#include "net/http/http_status_code.h"
#include "net/traffic_annotation/network_traffic_annotation.h"
#include "net/url_request/redirect_info.h"
#include "services/network/public/cpp/resource_request.h"
#include "services/network/public/cpp/shared_url_loader_factory.h"
#include "services/network/public/cpp/simple_url_loader.h"
#include "services/network/public/cpp/simple_url_loader_stream_consumer.h"
#include "services/network/public/mojom/url_response_head.mojom.h"

namespace clair {

namespace {

// For a whole list, and for each of its files.
constexpr size_t kMaxListSize = 50 * 1024 * 1024;
constexpr base::TimeDelta kFileTimeout = base::Minutes(1);

constexpr net::NetworkTrafficAnnotationTag kTrafficAnnotation =
    net::DefineNetworkTrafficAnnotation("clair_content_blocking_list", R"(
      semantics {
        sender: "Clair content blocking"
        description:
          "Downloads the filter lists that are on from their publishers, to "
          "block ads, trackers and cookie banners."
        trigger:
          "A filter list is turned on, or the copy Clair has expires."
        data:
          "The list's address, and the validator its server gave with the "
          "copy Clair has. No cookies, credentials or referrer."
        destination: WEBSITE
      }
      policy {
        cookies_allowed: NO
        setting:
          "Settings > Privacy turns every list on or off."
        policy_exception_justification: "Not implemented."
      })");

int64_t Seconds(base::Time time) {
  return time.ToDeltaSinceWindowsEpoch().InSeconds();
}

// The list server's address for `url`: the publisher's host and path, under the
// server's own path.
GURL OnListServer(const GURL& server, const GURL& url) {
  std::string_view base = server.path();
  if (base.ends_with('/')) {
    base.remove_suffix(1);
  }
  const std::string path = base::StrCat({base, "/", url.host(), url.path()});
  GURL::Replacements replacements;
  replacements.SetPathStr(path);
  return server.ReplaceComponents(replacements);
}

}  // namespace

// Downloads one list whole: its own file, then every file it includes.
class ListUpdater::ListDownload
    : public network::SimpleURLLoaderStreamConsumer {
 public:
  using DoneCallback =
      base::OnceCallback<void(std::optional<ListStore::Copy> copy,
                              bool changed)>;

  ListDownload(const BlockList& list,
               std::optional<ListStore::Copy> stored,
               const std::optional<GURL>& list_server,
               scoped_refptr<network::SharedURLLoaderFactory> factory,
               DoneCallback done)
      : id_(list.id),
        url_(list.url),
        stored_(std::move(stored)),
        list_server_(list_server),
        factory_(std::move(factory)),
        done_(std::move(done)) {}

  // Apart from the constructor, since it may end at once.
  void Start() { Fetch(std::string()); }

  // network::SimpleURLLoaderStreamConsumer:
  void OnDataReceived(std::string_view data,
                      base::OnceClosure resume) override {
    size_ += data.size();
    if (size_ > kMaxListSize) {
      Fail("it's too large");
      return;
    }
    file_.text += data;
    std::move(resume).Run();
  }

  void OnComplete(bool success) override {
    const network::mojom::URLResponseHead* head = loader_->ResponseInfo();
    const int code =
        head && head->headers ? head->headers->response_code() : 0;
    if (success && code == net::HTTP_NOT_MODIFIED && stored_file_) {
      size_ += stored_file_->text.size();
      if (size_ > kMaxListSize) {
        Fail("it's too large");
        return;
      }
      file_ = *stored_file_;
    } else if (success && code == net::HTTP_OK) {
      file_.etag = head->headers->GetNormalizedHeader("ETag").value_or("");
      file_.last_modified =
          head->headers->GetNormalizedHeader("Last-Modified").value_or("");
      if (!(file_.name.empty() ? LooksLikeFilterList(file_.text)
                               : LooksLikeIncludedFile(file_.text))) {
        Fail("it isn't a filter list");
        return;
      }
      changed_ = changed_ || !stored_file_ || stored_file_->text != file_.text;
    } else {
      Fail(success ? base::StrCat({"HTTP ", base::ToString(code)})
                   : net::ErrorToString(loader_->NetError()));
      return;
    }
    copy_.files.push_back(std::move(file_));
    FetchNext();
  }

  void OnRetry(base::OnceClosure start_retry) override { NOTREACHED(); }

 private:
  void Fetch(const std::string& name) {
    file_ = ListStore::File{.name = name};
    stored_file_ = nullptr;
    if (stored_) {
      const auto found =
          std::ranges::find(stored_->files, name, &ListStore::File::name);
      stored_file_ = found == stored_->files.end() ? nullptr : &*found;
    }

    // An include's name stays in the list's folder (ResolveInclude).
    GURL url = name.empty() ? url_ : url_.Resolve(name);
    if (list_server_) {
      url = OnListServer(*list_server_, url);
    }
    auto request = std::make_unique<network::ResourceRequest>();
    request->url = std::move(url);
    request->credentials_mode = network::mojom::CredentialsMode::kOmit;
    request->load_flags = net::LOAD_DISABLE_CACHE;
    if (stored_file_ && !stored_file_->etag.empty()) {
      request->headers.SetHeader(net::HttpRequestHeaders::kIfNoneMatch,
                                 stored_file_->etag);
    } else if (stored_file_ && !stored_file_->last_modified.empty()) {
      request->headers.SetHeader(net::HttpRequestHeaders::kIfModifiedSince,
                                 stored_file_->last_modified);
    }
    if (!IsAllowed(request->url)) {
      Fail("its address isn't https");
      return;
    }
    loader_ = network::SimpleURLLoader::Create(std::move(request),
                                               kTrafficAnnotation);
    loader_->SetTimeoutDuration(kFileTimeout);
    // For a 304.
    loader_->SetAllowHttpErrorResults(true);
    // Unretained: this owns the loader.
    loader_->SetOnRedirectCallback(base::BindRepeating(
        &ListDownload::OnRedirect, base::Unretained(this)));
    loader_->DownloadAsStream(factory_.get(), this);
  }

  // Finds what the files so far include and fetches the first one missing, or
  // ends once the list is whole.
  void FetchNext() {
    const AssembledList list = AssembleList(
        copy_.files.front().text,
        [this](const std::string& name) -> const std::string* {
          const auto found =
              std::ranges::find(copy_.files, name, &ListStore::File::name);
          return found == copy_.files.end() ? nullptr : &found->text;
        });
    if (!list.missing.empty()) {
      Fetch(list.missing.front());
      return;
    }
    copy_.checked = base::Time::Now();
    copy_.lifetime = base::Seconds(ListLifetime(copy_.files.front().text));
    // A list that no longer includes a file has changed, too.
    changed_ =
        changed_ || !stored_ || stored_->files.size() != copy_.files.size();
    std::move(done_).Run(std::move(copy_), changed_);
    // `this` may be gone.
  }

  bool IsAllowed(const GURL& url) const {
    return url.SchemeIs(url::kHttpsScheme) ||
           (list_server_ && net::IsLocalhost(url));
  }

  void OnRedirect(const GURL& url_before_redirect,
                  const net::RedirectInfo& redirect_info,
                  const network::mojom::URLResponseHead& response_head,
                  std::vector<std::string>* removed_headers) {
    if (!IsAllowed(redirect_info.new_url)) {
      Fail("it redirects to an address that isn't https");
      // `this` may be gone.
    }
  }

  void Fail(std::string_view reason) {
    LOG(WARNING) << "Clair content blocking: can't download " << id_
                 << (file_.name.empty() ? "" : "'s ") << file_.name << ": "
                 << reason;
    loader_.reset();
    std::move(done_).Run(std::nullopt, false);
    // `this` may be gone.
  }

  const std::string id_;
  const GURL url_;
  const std::optional<ListStore::Copy> stored_;
  const std::optional<GURL> list_server_;
  const scoped_refptr<network::SharedURLLoaderFactory> factory_;
  DoneCallback done_;

  // The file being fetched, and the stored copy's, or null.
  ListStore::File file_;
  raw_ptr<const ListStore::File> stored_file_ = nullptr;
  std::unique_ptr<network::SimpleURLLoader> loader_;

  ListStore::Copy copy_;
  size_t size_ = 0;
  bool changed_ = false;
};

ListUpdater::ListUpdater(const ListStore& store,
                         std::optional<GURL> list_server,
                         base::RepeatingClosure on_changed)
    : store_(store),
      list_server_(std::move(list_server)),
      on_changed_(std::move(on_changed)) {
  // Made on the UI thread and used on the build sequence.
  DETACH_FROM_SEQUENCE(sequence_checker_);
}

ListUpdater::~ListUpdater() {
  DCHECK_CALLED_ON_VALID_SEQUENCE(sequence_checker_);
}

void ListUpdater::Check(
    std::vector<std::string> ids,
    bool only_missing,
    std::unique_ptr<network::PendingSharedURLLoaderFactory> factory) {
  DCHECK_CALLED_ON_VALID_SEQUENCE(sequence_checker_);
  factory_ = network::SharedURLLoaderFactory::Create(std::move(factory));

  // A list turned off since isn't downloaded.
  std::erase_if(queue_, [&ids](const std::string& id) {
    return !std::ranges::contains(ids, id);
  });
  if (download_ && !std::ranges::contains(ids, current_)) {
    download_.reset();
  }

  for (std::string& id : ids) {
    const BlockList* list = FindBlockList(id);
    if (list && !std::ranges::contains(queue_, id) &&
        !(download_ && current_ == id) && ShouldCheck(*list, only_missing)) {
      queue_.push_back(std::move(id));
    }
  }
  if (!download_) {
    StartNext();
  }
}

bool ListUpdater::ShouldCheck(const BlockList& list, bool only_missing) {
  const std::optional<ListStore::Copy> copy = store_->Read(list.id);
  if (only_missing && (copy || store_->IsBundled(list.id))) {
    return false;
  }
  ListChecks checks;
  if (const auto found = failures_.find(list.id); found != failures_.end()) {
    checks = found->second;
  }
  if (copy) {
    checks.last_success = Seconds(copy->checked);
    checks.lifetime = copy->lifetime.InSeconds();
  }
  return IsCheckDue(checks, Seconds(base::Time::Now()));
}

void ListUpdater::StartNext() {
  if (queue_.empty()) {
    // One build for the whole round.
    if (std::exchange(changed_, false)) {
      on_changed_.Run();
    }
    return;
  }
  current_ = std::move(queue_.front());
  queue_.erase(queue_.begin());
  // Unretained: this owns the download.
  download_ = std::make_unique<ListDownload>(
      *FindBlockList(current_), store_->Read(current_), list_server_, factory_,
      base::BindOnce(&ListUpdater::OnChecked, base::Unretained(this)));
  download_->Start();
}

void ListUpdater::OnChecked(std::optional<ListStore::Copy> copy, bool changed) {
  DCHECK_CALLED_ON_VALID_SEQUENCE(sequence_checker_);
  if (copy && store_->Write(current_, *copy)) {
    failures_.erase(current_);
    changed_ = changed_ || changed;
  } else {
    ListChecks& checks = failures_[current_];
    ++checks.failures;
    checks.last_failure = Seconds(base::Time::Now());
  }
  download_.reset();
  StartNext();
}

}  // namespace clair
