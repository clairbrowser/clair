// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#include "components/clair_content_blocking/renderer/page_filter_agent.h"

#include <array>
#include <tuple>
#include <utility>

#include "base/functional/bind.h"
#include "base/strings/strcat.h"
#include "base/strings/string_util.h"
#include "components/clair_content_blocking/renderer/page_filter_script.h"
#include "content/public/renderer/render_frame.h"
#include "gin/converter.h"
#include "gin/function_template.h"
#include "third_party/blink/public/platform/browser_interface_broker_proxy.h"
#include "third_party/blink/public/platform/scheduler/web_agent_group_scheduler.h"
#include "third_party/blink/public/platform/web_isolated_world_info.h"
#include "third_party/blink/public/platform/web_security_origin.h"
#include "third_party/blink/public/platform/web_string.h"
#include "third_party/blink/public/platform/web_url.h"
#include "third_party/blink/public/web/web_css_origin.h"
#include "third_party/blink/public/web/web_document.h"
#include "third_party/blink/public/web/web_document_loader.h"
#include "third_party/blink/public/web/web_local_frame.h"
#include "third_party/blink/public/web/web_script_source.h"
#include "url/gurl.h"
#include "url/origin.h"
#include "v8/include/v8-context.h"
#include "v8/include/v8-function.h"
#include "v8/include/v8-json.h"
#include "v8/include/v8-microtask-queue.h"
#include "v8/include/v8-primitive.h"

namespace clair {

namespace {

// What uBlock Origin's scriptlets expect around them. They keep what they share
// in `scriptletGlobals`, which a page mustn't see.
constexpr char kScriptletsStart[] =
    "(function(){const scriptletGlobals={};\n";
constexpr char kScriptletsEnd[] = "\n})();";

// The address filter lists know the frame's document by: its own, or for one
// without any, as about:blank and srcdoc, that of the page it belongs to.
// Empty for a document that isn't a website's.
GURL AddressOfDocument(const blink::WebLocalFrame& frame, const GURL& url) {
  if (url.SchemeIsHTTPOrHTTPS()) {
    return url;
  }
  if (!url.IsAboutBlank() && !url.IsAboutSrcdoc() && !url.SchemeIsBlob() &&
      !url.SchemeIs(url::kDataScheme) && !url.is_empty()) {
    return GURL();
  }
  const GURL address = url::Origin(frame.GetSecurityOrigin())
                           .GetTupleOrPrecursorTupleIfOpaque()
                           .GetURL();
  return address.SchemeIsHTTPOrHTTPS() ? address : GURL();
}

}  // namespace

// static
void PageFilterAgent::Create(content::RenderFrame* frame, int32_t world_id) {
  // Deletes itself in OnDestruct().
  new PageFilterAgent(frame, world_id);
}

// static
bool PageFilterAgent::RunAtDocumentStart(content::RenderFrame* frame) {
  PageFilterAgent* agent = Get(frame);
  if (!agent) {
    return true;
  }
  const base::WeakPtr<PageFilterAgent> alive =
      agent->weak_factory_.GetWeakPtr();
  agent->RunScripts();
  return !!alive;
}

PageFilterAgent::PageFilterAgent(content::RenderFrame* frame, int32_t world_id)
    : content::RenderFrameObserver(frame),
      content::RenderFrameObserverTracker<PageFilterAgent>(frame),
      world_id_(world_id) {}

PageFilterAgent::~PageFilterAgent() = default;

void PageFilterAgent::ReadyToCommitNavigation(
    blink::WebDocumentLoader* document_loader) {
  prepared_ = false;
  scripts_ran_ = false;
  Prepare(document_loader->GetUrl());
}

void PageFilterAgent::OnDestruct() {
  delete this;
}

void PageFilterAgent::Prepare(const GURL& url) {
  prepared_ = true;
  filter_ = nullptr;
  document_weak_factory_.InvalidateWeakPtrs();

  const GURL address =
      AddressOfDocument(*render_frame()->GetWebFrame(), url);
  if (address.is_empty()) {
    return;
  }
  if (!host_) {
    render_frame()->GetBrowserInterfaceBroker().GetInterface(
        host_.BindNewPipeAndPassReceiver());
  }
  if (!host_->GetPageFilter(address, &filter_)) {
    // Nothing is on, or the browser is going away. The next document asks
    // again.
    host_.reset();
    filter_ = nullptr;
  }
  if (!filter_) {
    return;
  }

  // A stylesheet each, since a declaration left open would take the rules after
  // it along. A page has a few at most.
  for (const mojom::StyleRulePtr& rule : filter_->style_rules) {
    AddStyle(base::StrCat({rule->selector, "{", rule->style, "}"}));
  }
  HideSelectors(filter_->hide_selectors);
}

void PageFilterAgent::RunScripts() {
  // A frame that isn't shown yet, while the one it replaces still is.
  if (render_frame()->GetWebFrame()->IsProvisional()) {
    return;
  }
  // The empty document a frame starts with never commits. A page may still
  // write into it.
  if (!prepared_) {
    Prepare(GURL(render_frame()->GetWebFrame()->GetDocument().Url()));
  }
  // document.open() starts the same document over, with what it had.
  if (!filter_ || std::exchange(scripts_ran_, true)) {
    return;
  }
  const base::WeakPtr<PageFilterAgent> alive =
      document_weak_factory_.GetWeakPtr();
  if (!filter_->script.empty()) {
    // In the page's own world, as if from the browser: neither the page's
    // content security policy nor Trusted Types applies.
    render_frame()->GetWebFrame()->ExecuteScript(
        blink::WebScriptSource(blink::WebString::FromUtf8(base::StrCat(
            {kScriptletsStart, filter_->script, kScriptletsEnd}))));
  }
  if (alive) {
    RunPageScript();
  }
}

void PageFilterAgent::RunPageScript() {
  if (filter_->generic_hide_disabled && filter_->procedural_rules.empty()) {
    return;
  }
  [[maybe_unused]] static const bool world_is_set = [this] {
    blink::WebIsolatedWorldInfo info;
    info.human_readable_name = "Clair content blocking";
    blink::SetIsolatedWorldInfo(world_id_, info);
    return true;
  }();

  blink::WebLocalFrame* frame = render_frame()->GetWebFrame();
  v8::Isolate* isolate = frame->GetAgentGroupScheduler()->Isolate();
  v8::HandleScope handle_scope(isolate);
  const v8::Local<v8::Value> function =
      frame->ExecuteScriptInIsolatedWorldAndReturnValue(
          world_id_,
          blink::WebScriptSource(blink::WebString::FromUtf8(kPageFilterScript)),
          blink::BackForwardCacheAware::kAllow);
  const v8::Local<v8::Context> context =
      frame->GetScriptContextFromWorldId(isolate, world_id_);
  if (function.IsEmpty() || !function->IsFunction() || context.IsEmpty()) {
    return;
  }
  v8::Context::Scope context_scope(context);
  v8::MicrotasksScope microtasks(isolate, context->GetMicrotaskQueue(),
                                 v8::MicrotasksScope::kDoNotRunMicrotasks);
  v8::Local<v8::Value> rules;
  v8::Local<v8::Function> ask;
  v8::Local<v8::Function> add_style;
  const base::WeakPtr<PageFilterAgent> weak =
      document_weak_factory_.GetWeakPtr();
  if (!v8::JSON::Parse(
           context,
           gin::StringToV8(
               isolate,
               base::StrCat(
                   {"[", base::JoinString(filter_->procedural_rules, ","),
                    "]"})))
           .ToLocal(&rules) ||
      !gin::CreateFunctionTemplate(
           isolate,
           base::BindRepeating(&PageFilterAgent::AskForSelectors, weak))
           ->GetFunction(context)
           .ToLocal(&ask) ||
      !gin::CreateFunctionTemplate(
           isolate, base::BindRepeating(&PageFilterAgent::AddStyle, weak))
           ->GetFunction(context)
           .ToLocal(&add_style)) {
    return;
  }
  std::array<v8::Local<v8::Value>, 4> arguments = {
      rules, v8::Boolean::New(isolate, !filter_->generic_hide_disabled), ask,
      add_style};
  std::ignore = frame->CallFunctionEvenIfScriptDisabled(
      function.As<v8::Function>(), v8::Undefined(isolate), arguments.size(),
      arguments.data());
}

void PageFilterAgent::AddStyle(const std::string& css) {
  if (!css.empty()) {
    render_frame()->GetWebFrame()->GetDocument().InsertStyleSheet(
        blink::WebString::FromUtf8(css), nullptr, blink::WebCssOrigin::kUser);
  }
}

void PageFilterAgent::HideSelectors(const std::vector<std::string>& selectors) {
  // A rule each: one that Blink can't read loses only itself.
  std::string css;
  for (const std::string& selector : selectors) {
    base::StrAppend(&css, {selector, "{display:none!important}\n"});
  }
  AddStyle(css);
}

void PageFilterAgent::AskForSelectors(const std::vector<std::string>& classes,
                                      const std::vector<std::string>& ids) {
  if (host_) {
    host_->GetGenericSelectors(
        classes, ids, filter_->exceptions,
        base::BindOnce(&PageFilterAgent::HideSelectors,
                       document_weak_factory_.GetWeakPtr()));
  }
}

}  // namespace clair
