// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#include "components/clair_content_blocking/browser/request_filter.h"

#include <stdint.h>

#include <memory>
#include <optional>
#include <set>
#include <string>
#include <string_view>
#include <tuple>
#include <utility>

#include "base/byte_size.h"
#include "base/containers/span.h"
#include "base/containers/unique_ptr_adapters.h"
#include "base/functional/bind.h"
#include "base/functional/callback.h"
#include "base/logging.h"
#include "base/memory/raw_ref.h"
#include "base/strings/strcat.h"
#include "base/task/sequenced_task_runner.h"
#include "components/clair_content_blocking/browser/content_blocking_service.h"
#include "components/clair_content_blocking/browser/filter_checker.h"
#include "components/clair_content_blocking/browser/filter_engine.h"
#include "components/clair_content_blocking/browser/sites.h"
#include "components/clair_content_blocking/browser/tracking_parameters.h"
#include "content/public/browser/render_frame_host.h"
#include "mojo/public/cpp/bindings/pending_receiver.h"
#include "mojo/public/cpp/bindings/pending_remote.h"
#include "mojo/public/cpp/bindings/receiver.h"
#include "mojo/public/cpp/bindings/receiver_set.h"
#include "mojo/public/cpp/bindings/remote.h"
#include "mojo/public/cpp/system/data_pipe.h"
#include "net/base/data_url.h"
#include "net/base/isolation_info.h"
#include "net/base/net_errors.h"
#include "net/http/http_response_headers.h"
#include "net/http/http_util.h"
#include "net/url_request/redirect_info.h"
#include "services/network/public/cpp/resource_request.h"
#include "services/network/public/cpp/url_loader_completion_status.h"
#include "services/network/public/cpp/url_loader_factory_builder.h"
#include "services/network/public/mojom/early_hints.mojom.h"
#include "services/network/public/mojom/fetch_api.mojom.h"
#include "services/network/public/mojom/url_loader.mojom.h"
#include "services/network/public/mojom/url_loader_factory.mojom.h"
#include "services/network/public/mojom/url_response_head.mojom.h"
#include "third_party/blink/public/mojom/loader/resource_load_info.mojom-shared.h"
#include "url/gurl.h"
#include "url/origin.h"

namespace clair {

namespace {

using FactoryType = content::ContentBrowserClient::URLLoaderFactoryType;

// What a factory's requests are, as far as blocking goes.
struct FactoryInfo {
  enum class Kind {
    // What a page, a frame or a worker asks for.
    kResources,
    // What a service worker's script imports. Its main script passes.
    kServiceWorkerScript,
    // The page a frame inside a page loads.
    kFrame,
    // The page a tab loads: never blocked, only given its `$csp` policies.
    kPage,
  };
  Kind kind = Kind::kResources;
  // Makes the requests that don't say who does.
  url::Origin initiator;
  // Set when each request is to look up whether this site is excluded. A
  // worker's factory outlives a reload of its page. A page's keeps the answer
  // it was made with.
  std::optional<std::string> top_site;
};

// The name the lists have for a request's type.
std::string_view TypeOf(const network::ResourceRequest& request) {
  // A service worker that passes a page's request on makes it a fetch of its
  // own. This still says what the page asked for.
  using network::mojom::RequestDestination;
  switch (request.original_destination) {
    case RequestDestination::kIframe:
    case RequestDestination::kFrame:
      return "sub_frame";
    case RequestDestination::kStyle:
      return "stylesheet";
    case RequestDestination::kScript:
    case RequestDestination::kWorker:
    case RequestDestination::kSharedWorker:
      return "script";
    case RequestDestination::kImage:
      return "image";
    case RequestDestination::kFont:
      return "font";
    case RequestDestination::kObject:
    case RequestDestination::kEmbed:
      return "object";
    case RequestDestination::kAudio:
    case RequestDestination::kVideo:
    case RequestDestination::kTrack:
      return "media";
    default:
      break;
  }

  using blink::mojom::ResourceType;
  switch (static_cast<ResourceType>(request.resource_type)) {
    case ResourceType::kMainFrame:
      return "main_frame";
    case ResourceType::kSubFrame:
      return "sub_frame";
    case ResourceType::kStylesheet:
      return "stylesheet";
    case ResourceType::kScript:
    case ResourceType::kWorker:
    case ResourceType::kSharedWorker:
    case ResourceType::kServiceWorker:
      return "script";
    case ResourceType::kImage:
    case ResourceType::kFavicon:
      return "image";
    case ResourceType::kFontResource:
      return "font";
    case ResourceType::kObject:
    case ResourceType::kPluginResource:
      return "object";
    case ResourceType::kMedia:
      return "media";
    case ResourceType::kXhr:
      return "xmlhttprequest";
    case ResourceType::kPing:
      return "ping";
    case ResourceType::kCspReport:
      return "csp_report";
    default:
      return "other";
  }
}

// How a page may read a response that stands in for one from `request`'s
// server.
network::mojom::FetchResponseType ResponseTypeFor(
    const network::ResourceRequest& request,
    const GURL& url) {
  using network::mojom::FetchResponseType;
  using network::mojom::RequestMode;
  if (request.mode == RequestMode::kNavigate || !request.request_initiator ||
      request.request_initiator->IsSameOriginWith(url)) {
    return FetchResponseType::kBasic;
  }
  return request.mode == RequestMode::kNoCors ? FetchResponseType::kOpaque
                                              : FetchResponseType::kCors;
}

// Answers a blocked request with `data_url`, one of uBlock Origin's harmless
// stand-ins. False when it can't be read.
bool AnswerWith(const std::string& data_url,
                const network::ResourceRequest& request,
                const GURL& url,
                network::mojom::URLLoaderClient& client) {
  std::string mime_type;
  std::string charset;
  std::string body;
  if (!net::DataURL::Parse(GURL(data_url), &mime_type, &charset, &body)) {
    LOG(ERROR) << "Clair content blocking: can't read a redirect resource";
    return false;
  }
  mojo::ScopedDataPipeProducerHandle producer;
  mojo::ScopedDataPipeConsumerHandle consumer;
  if (mojo::CreateDataPipe(std::max<size_t>(body.size(), 1), producer,
                           consumer) != MOJO_RESULT_OK ||
      producer->WriteAllData(base::as_byte_span(body)) != MOJO_RESULT_OK) {
    return false;
  }
  producer.reset();

  const base::ByteSize size(body.size());
  auto head = network::mojom::URLResponseHead::New();
  head->mime_type = mime_type;
  head->charset = charset;
  head->content_length = body.size();
  head->response_type = ResponseTypeFor(request, url);
  // Any page may read it: it says nothing of the server it stands in for.
  head->headers = net::HttpResponseHeaders::Builder({1, 1}, "200 OK")
                      .AddHeader("Content-Type", mime_type)
                      .AddHeader("Access-Control-Allow-Origin", "*")
                      .Build();
  client.OnReceiveResponse(std::move(head), std::move(consumer), std::nullopt);
  network::URLLoaderCompletionStatus status(net::OK);
  status.encoded_data_length = size;
  status.encoded_body_length = size;
  status.decoded_body_length = size;
  client.OnComplete(status);
  return true;
}

// Sits between a page and the network: checks each request, and each place it
// redirects to, and blocks it or passes it on, without the parameters that only
// track the user. It lives on the check sequence,
// beside the engine, so a check needs no hop of its own. It deletes itself once
// nothing uses it.
class FilteringFactory : public network::mojom::URLLoaderFactory {
 public:
  FilteringFactory(
      const FilterChecker& checker,
      FactoryInfo info,
      mojo::PendingReceiver<network::mojom::URLLoaderFactory> receiver,
      mojo::PendingRemote<network::mojom::URLLoaderFactory> target)
      : checker_(checker), info_(std::move(info)), target_(std::move(target)) {
    // Unretained: this owns both ends.
    target_.set_disconnect_handler(base::BindOnce(
        &FilteringFactory::OnTargetGone, base::Unretained(this)));
    receivers_.set_disconnect_handler(base::BindRepeating(
        &FilteringFactory::DeleteIfUnused, base::Unretained(this)));
    receivers_.Add(this, std::move(receiver));
  }
  FilteringFactory(const FilteringFactory&) = delete;
  FilteringFactory& operator=(const FilteringFactory&) = delete;
  ~FilteringFactory() override = default;

  // network::mojom::URLLoaderFactory:
  void CreateLoaderAndStart(
      mojo::PendingReceiver<network::mojom::URLLoader> loader,
      int32_t request_id,
      uint32_t options,
      const network::ResourceRequest& request,
      mojo::PendingRemote<network::mojom::URLLoaderClient> client,
      const net::MutableNetworkTrafficAnnotationTag& traffic_annotation)
      override {
    if (!IsFiltered(request)) {
      target_->CreateLoaderAndStart(std::move(loader), request_id, options,
                                    request, std::move(client),
                                    traffic_annotation);
      return;
    }
    const FilterEngine::Match match = Check(request, request.url);
    if (match.blocked) {
      mojo::Remote<network::mojom::URLLoaderClient> remote(std::move(client));
      Block(match, request, request.url, *remote);
      return;
    }
    network::ResourceRequest changed = request;
    if (std::optional<GURL> url = AddressFor(request)) {
      // The page isn't told, so a request that may not be redirected goes too.
      changed.url = *std::move(url);
    }
    auto proxy = std::make_unique<Request>(*this, changed, std::move(loader),
                                           std::move(client));
    target_->CreateLoaderAndStart(proxy->BindLoader(), request_id, options,
                                  changed, proxy->BindClient(),
                                  traffic_annotation);
    requests_.insert(std::move(proxy));
  }

  void Clone(mojo::PendingReceiver<network::mojom::URLLoaderFactory> receiver)
      override {
    receivers_.Add(this, std::move(receiver));
  }

 private:
  // A request that was let through, watched for redirects and, when it loads a
  // page, for its response. Its four pipes mirror each other: when one side
  // lets go of a pipe, so does this of the matching one.
  class Request : public network::mojom::URLLoader,
                  public network::mojom::URLLoaderClient {
   public:
    Request(FilteringFactory& factory,
            const network::ResourceRequest& request,
            mojo::PendingReceiver<network::mojom::URLLoader> loader,
            mojo::PendingRemote<network::mojom::URLLoaderClient> client)
        : factory_(factory),
          request_(request),
          url_(request.url),
          loader_receiver_(this, std::move(loader)),
          client_(std::move(client)) {
      loader_receiver_.set_disconnect_with_reason_handler(
          base::BindOnce(&Request::OnLoaderDropped, base::Unretained(this)));
      client_.set_disconnect_handler(
          base::BindOnce(&Request::OnClientGone, base::Unretained(this)));
    }
    Request(const Request&) = delete;
    Request& operator=(const Request&) = delete;
    ~Request() override = default;

    mojo::PendingReceiver<network::mojom::URLLoader> BindLoader() {
      auto receiver = target_loader_.BindNewPipeAndPassReceiver();
      target_loader_.set_disconnect_handler(
          base::BindOnce(&Request::OnLoaderGone, base::Unretained(this)));
      return receiver;
    }

    mojo::PendingRemote<network::mojom::URLLoaderClient> BindClient() {
      auto remote = client_receiver_.BindNewPipeAndPassRemote();
      client_receiver_.set_disconnect_handler(
          base::BindOnce(&Request::OnClientGone, base::Unretained(this)));
      return remote;
    }

    // network::mojom::URLLoader:
    void FollowRedirect(
        network::HttpRequestHeadersUpdateParams headers_update_params,
        const std::optional<GURL>& new_url) override {
      // Whether it's a redirect that may be followed, and to there, is for the
      // loader it's passed on to.
      if (target_loader_) {
        target_loader_->FollowRedirect(std::move(headers_update_params),
                                       new_url ? new_url : redirect_url_);
      }
      redirect_url_.reset();
    }
    void SetPriority(net::RequestPriority priority,
                     int32_t intra_priority_value) override {
      if (target_loader_) {
        target_loader_->SetPriority(priority, intra_priority_value);
      }
    }

    // network::mojom::URLLoaderClient:
    void OnReceiveEarlyHints(
        network::mojom::EarlyHintsPtr early_hints) override {
      client_->OnReceiveEarlyHints(std::move(early_hints));
    }
    void OnReceiveResponse(
        network::mojom::URLResponseHeadPtr head,
        mojo::ScopedDataPipeConsumerHandle body,
        std::optional<mojo_base::BigBuffer> cached_metadata) override {
      factory_->AddPolicies(request_, url_, *head);
      client_->OnReceiveResponse(std::move(head), std::move(body),
                                 std::move(cached_metadata));
    }
    void OnReceiveRedirect(const net::RedirectInfo& redirect_info,
                           network::mojom::URLResponseHeadPtr head) override {
      const GURL source = std::exchange(url_, redirect_info.new_url);
      const FilterEngine::Match match = factory_->Check(request_, url_);
      if (match.blocked) {
        Block(match, request_, url_, *client_);
        factory_->Remove(this);
        return;
      }
      redirect_url_ = factory_->AddressForRedirect(redirect_info, source);
      if (!redirect_url_) {
        client_->OnReceiveRedirect(redirect_info, std::move(head));
        return;
      }
      // As if the server had sent it there.
      url_ = *redirect_url_;
      net::RedirectInfo changed = redirect_info;
      changed.new_url = *redirect_url_;
      client_->OnReceiveRedirect(changed, std::move(head));
    }
    void OnUploadProgress(int64_t current_position,
                          int64_t total_size,
                          OnUploadProgressCallback callback) override {
      client_->OnUploadProgress(current_position, total_size,
                                std::move(callback));
    }
    void OnTransferSizeUpdated(int32_t transfer_size_diff) override {
      client_->OnTransferSizeUpdated(transfer_size_diff);
    }
    void OnComplete(const network::URLLoaderCompletionStatus& status) override {
      client_->OnComplete(status);
    }

   private:
    // The page let go of the loader. A reason tells a restart from a cancel,
    // for the factories beneath.
    void OnLoaderDropped(uint32_t reason, const std::string& description) {
      target_loader_.ResetWithReason(reason, description);
      OnLoaderGone();
    }
    void OnLoaderGone() {
      loader_receiver_.reset();
      target_loader_.reset();
      if (!client_) {
        factory_->Remove(this);
      }
    }
    void OnClientGone() {
      client_.reset();
      client_receiver_.reset();
      if (!target_loader_) {
        factory_->Remove(this);
      }
    }

    const raw_ref<FilteringFactory> factory_;
    const network::ResourceRequest request_;
    // Where it is now, after any redirects.
    GURL url_;
    // Where it goes in place of where its last redirect said, until it's
    // followed.
    std::optional<GURL> redirect_url_;
    mojo::Receiver<network::mojom::URLLoader> loader_receiver_;
    mojo::Remote<network::mojom::URLLoaderClient> client_;
    mojo::Remote<network::mojom::URLLoader> target_loader_;
    mojo::Receiver<network::mojom::URLLoaderClient> client_receiver_{this};
  };

  // Blocks a request for good: a blocked image or frame takes no room.
  static void Block(const FilterEngine::Match& match,
                    const network::ResourceRequest& request,
                    const GURL& url,
                    network::mojom::URLLoaderClient& client) {
    if (!match.redirect.empty() &&
        AnswerWith(match.redirect, request, url, client)) {
      return;
    }
    network::URLLoaderCompletionStatus status(net::ERR_BLOCKED_BY_CLIENT);
    status.should_collapse_initiator = true;
    client.OnComplete(status);
  }

  bool IsFiltered(const network::ResourceRequest& request) const {
    if (!request.url.SchemeIsHTTPOrHTTPS()) {
      return false;
    }
    // A content script's own request is its extension's.
    if (request.isolated_world_origin &&
        IsBrowserOrigin(*request.isolated_world_origin)) {
      return false;
    }
    // The page a tab goes to only gets its policies, whoever sends it there.
    if (info_.kind == FactoryInfo::Kind::kPage) {
      return true;
    }
    if (IsBrowserOrigin(InitiatorOf(request))) {
      return false;
    }
    // That page, passed on by its site's service worker.
    if (request.original_destination ==
        network::mojom::RequestDestination::kDocument) {
      return false;
    }
    if (info_.kind == FactoryInfo::Kind::kServiceWorkerScript &&
        request.destination ==
            network::mojom::RequestDestination::kServiceWorker) {
      return false;
    }
    return !info_.top_site || !checker_->IsExcluded(*info_.top_site);
  }

  const url::Origin& InitiatorOf(
      const network::ResourceRequest& request) const {
    return request.request_initiator ? *request.request_initiator
                                     : info_.initiator;
  }

  FilterEngine::Match Check(const network::ResourceRequest& request,
                            const GURL& url) const {
    if (info_.kind == FactoryInfo::Kind::kPage || !checker_->engine() ||
        !url.SchemeIsHTTPOrHTTPS()) {
      return {};
    }
    return checker_->engine()->Check(
        url, AddressOf(InitiatorOf(request)),
        info_.kind == FactoryInfo::Kind::kFrame ? "sub_frame"
                                                : TypeOf(request));
  }

  // Where a request goes without its tracking parameters. Nullopt when it has
  // none, or keeps them. For what a tab or a frame loads, FilterNavigation()
  // has seen to it.
  std::optional<GURL> AddressFor(
      const network::ResourceRequest& request) const {
    if (!checker_->tracking_parameters() ||
        info_.kind == FactoryInfo::Kind::kPage ||
        info_.kind == FactoryInfo::Kind::kFrame) {
      return std::nullopt;
    }
    return checker_->tracking_parameters()->ForRequest(
        request.url, request.method, InitiatorOf(request));
  }

  // The same for a redirect from `source`.
  std::optional<GURL> AddressForRedirect(const net::RedirectInfo& redirect,
                                         const GURL& source) const {
    if (!checker_->tracking_parameters() ||
        // Only now is it known which site a tab goes to.
        (info_.kind == FactoryInfo::Kind::kPage &&
         checker_->IsExcluded(SiteOf(redirect.new_url)))) {
      return std::nullopt;
    }
    return checker_->tracking_parameters()->ForRedirect(
        redirect.new_url, redirect.new_method, source);
  }

  // Adds the policies `$csp` rules have for a page or a frame. One more header
  // can only make the page's own policy stricter.
  void AddPolicies(const network::ResourceRequest& request,
                   const GURL& url,
                   network::mojom::URLResponseHead& head) const {
    const bool page = info_.kind == FactoryInfo::Kind::kPage;
    if ((!page && info_.kind != FactoryInfo::Kind::kFrame) ||
        !checker_->engine() || !head.headers || !url.SchemeIsHTTPOrHTTPS() ||
        // Only now is it known which site a tab goes to.
        (page && checker_->IsExcluded(SiteOf(url)))) {
      return;
    }
    const std::string policies = checker_->engine()->CspDirectives(
        url, page ? url : AddressOf(InitiatorOf(request)),
        page ? "main_frame" : "sub_frame");
    if (policies.empty() || !net::HttpUtil::IsValidHeaderValue(policies)) {
      return;
    }
    // Not to change the headers in anyone else's hands.
    head.headers = base::MakeRefCounted<net::HttpResponseHeaders>(
        head.headers->raw_headers());
    head.headers->AddHeader("Content-Security-Policy", policies);
    // Chromium takes the policy from here, and parses the headers again when
    // it's missing (NavigationURLLoaderImpl::ParseHeaders).
    head.parsed_headers.reset();
  }

  void Remove(Request* request) {
    const auto found = requests_.find(request);
    CHECK(found != requests_.end());
    requests_.erase(found);
    DeleteIfUnused();
  }

  void OnTargetGone() {
    // No new request can be made. Those there are go on.
    receivers_.Clear();
    DeleteIfUnused();
  }

  void DeleteIfUnused() {
    if (receivers_.empty() && requests_.empty()) {
      delete this;
    }
  }

  const raw_ref<const FilterChecker> checker_;
  const FactoryInfo info_;
  mojo::ReceiverSet<network::mojom::URLLoaderFactory> receivers_;
  mojo::Remote<network::mojom::URLLoaderFactory> target_;
  std::set<std::unique_ptr<Request>, base::UniquePtrComparator> requests_;
};

// Whether the requests of a page whose top frame is `top` are filtered now.
bool IsPageFiltered(const url::Origin& top) {
  return !IsBrowserOrigin(top) &&
         !ContentBlockingService::Get()->IsExcluded(SiteOf(top));
}

}  // namespace

void FilterRequests(
    content::RenderFrameHost* frame,
    content::ContentBrowserClient::URLLoaderFactoryType type,
    const url::Origin& request_initiator,
    const net::IsolationInfo& isolation_info,
    network::URLLoaderFactoryBuilder& factory_builder) {
  ContentBlockingService* service = ContentBlockingService::Get();
  // A shared or service worker goes on through a reload of its page, with the
  // factory it was made with. So it gets one that filters even while no list is
  // on, for those turned on later.
  const bool outlives_page =
      !frame && (type == FactoryType::kWorkerSubResource ||
                 type == FactoryType::kServiceWorkerSubResource ||
                 type == FactoryType::kServiceWorkerScript);
  if (outlives_page ? !service->has_started() : !service->IsOn()) {
    return;
  }

  FactoryInfo info;
  info.initiator = request_initiator;
  // The page's origin. A document's factory is made before it commits, so not
  // the frame's. An empty isolation info, as Background Fetch has, leaves only
  // who asks.
  url::Origin top =
      isolation_info.top_frame_origin().value_or(request_initiator);
  // Whether the page the requests are for keeps the answer it loads with.
  bool per_page = frame != nullptr;
  switch (type) {
    case FactoryType::kDocumentSubResource:
    case FactoryType::kWorkerSubResource:
    case FactoryType::kServiceWorkerSubResource:
      break;
    case FactoryType::kWorkerMainResource:
    case FactoryType::kPrefetch:
      // The isolation info is empty.
      if (frame) {
        top = frame->GetOutermostMainFrame()->GetLastCommittedOrigin();
      }
      break;
    case FactoryType::kServiceWorkerScript:
      if (isolation_info.IsEmpty()) {
        // Chromium's own check for a newer script.
        return;
      }
      info.kind = FactoryInfo::Kind::kServiceWorkerScript;
      break;
    case FactoryType::kNavigation:
      if (!frame) {
        return;
      }
      if (content::RenderFrameHost* parent =
              frame->GetParentOrOuterDocument()) {
        info.kind = FactoryInfo::Kind::kFrame;
        info.initiator = parent->GetLastCommittedOrigin();
        top = parent->GetOutermostMainFrame()->GetLastCommittedOrigin();
      } else {
        // Where it goes, and so whether that's excluded, isn't known yet.
        info.kind = FactoryInfo::Kind::kPage;
      }
      break;
    case FactoryType::kDownload:
    case FactoryType::kDevTools:
    case FactoryType::kEarlyHints:
      return;
  }

  if (info.kind != FactoryInfo::Kind::kPage) {
    if (IsBrowserOrigin(top) || IsBrowserOrigin(info.initiator)) {
      return;
    }
    if (!per_page) {
      info.top_site = SiteOf(top);
    } else if (!IsPageFiltered(top)) {
      return;
    }
  }

  auto [receiver, target] = factory_builder.Append();
  service->check_runner()->PostTask(
      FROM_HERE,
      base::BindOnce(
          [](const FilterChecker* checker, FactoryInfo info,
             mojo::PendingReceiver<network::mojom::URLLoaderFactory> receiver,
             mojo::PendingRemote<network::mojom::URLLoaderFactory> target) {
            // Deletes itself.
            new FilteringFactory(*checker, std::move(info),
                                 std::move(receiver), std::move(target));
          },
          base::Unretained(service->checker()), std::move(info),
          std::move(receiver), std::move(target)));
}

void FilterWebSocket(const GURL& url,
                     const url::Origin& origin,
                     const net::IsolationInfo& isolation_info,
                     base::OnceCallback<void(bool allowed)> callback) {
  ContentBlockingService* service = ContentBlockingService::Get();
  if (!service->IsOn() || IsBrowserOrigin(origin) ||
      !IsPageFiltered(isolation_info.top_frame_origin().value_or(origin))) {
    std::move(callback).Run(true);
    return;
  }
  service->check_runner()->PostTaskAndReplyWithResult(
      FROM_HERE,
      base::BindOnce(
          [](const FilterChecker* checker, const GURL& url,
             const GURL& source) {
            return !checker->engine() ||
                   !checker->engine()->Check(url, source, "websocket").blocked;
          },
          base::Unretained(service->checker()), url, AddressOf(origin)),
      std::move(callback));
}

}  // namespace clair
