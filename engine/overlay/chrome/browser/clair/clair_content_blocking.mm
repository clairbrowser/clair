// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#include "chrome/browser/clair/clair_content_blocking.h"

#include <string>
#include <utility>

#include "base/apple/bundle_locations.h"
#include "base/check.h"
#include "base/command_line.h"
#include "base/functional/bind.h"
#include "base/functional/callback.h"
#include "base/location.h"
#include "base/logging.h"
#include "base/path_service.h"
#include "base/strings/string_split.h"
#include "base/task/sequenced_task_runner.h"
#include "chrome/browser/after_startup_task_utils.h"
#include "chrome/browser/browser_process.h"
#import "chrome/browser/clair/clair_space_tabs.h"
#include "chrome/browser/net/system_network_context_manager.h"
#include "chrome/common/chrome_paths.h"
#include "components/clair_content_blocking/browser/content_blocking_service.h"
#include "services/network/public/cpp/shared_url_loader_factory.h"
#include "url/gurl.h"

namespace clair {

namespace {

// Tests' switches (docs/content-blocking.md, "Testing").
//
// Turns on the lists with these IDs, separated by commas, and starts blocking.
constexpr char kListsSwitch[] = "clair-content-blocking-lists";
// A URL that stands for every publisher's "https://": the list at
// https://a.test/b.txt is downloaded from <url>/a.test/b.txt.
constexpr char kListServerSwitch[] = "clair-content-blocking-list-server";
// Downloads no list.
constexpr char kNoListUpdatesSwitch[] = "clair-content-blocking-no-list-updates";

// Tells ClairUI of changes, once per run-loop turn.
void NotifyChanged() {
  static bool posted = false;
  if (std::exchange(posted, true)) {
    return;
  }
  base::SequencedTaskRunner::GetCurrentDefault()->PostTask(
      FROM_HERE, base::BindOnce([] {
        posted = false;
        NotifyContentBlocking();
      }));
}

}  // namespace

void InitContentBlocking() {
  ContentBlockingService::Params params;
  params.local_state = g_browser_process->local_state();
  CHECK(base::PathService::Get(chrome::DIR_USER_DATA, &params.data_dir));
  params.bundle_dir = base::apple::OuterBundlePath()
                          .Append("Contents")
                          .Append("Resources")
                          .Append("ContentBlocking");
  params.url_loader_factory = base::BindRepeating([] {
    return g_browser_process->system_network_context_manager()
        ->GetSharedURLLoaderFactory();
  });
  params.run_after_startup = base::BindRepeating([](base::OnceClosure task) {
    AfterStartupTaskUtils::PostTask(
        FROM_HERE, base::SequencedTaskRunner::GetCurrentDefault(),
        std::move(task));
  });
  params.on_changed = base::BindRepeating(&NotifyChanged);

  const base::CommandLine& command_line =
      *base::CommandLine::ForCurrentProcess();
  params.downloads_lists = !command_line.HasSwitch(kNoListUpdatesSwitch);
  if (command_line.HasSwitch(kListServerSwitch)) {
    GURL server(command_line.GetSwitchValueASCII(kListServerSwitch));
    if (server.is_valid()) {
      params.list_server = std::move(server);
    } else {
      // Rather than asking the publishers in a test.
      LOG(ERROR) << "Clair content blocking: the list server isn't a URL";
      params.downloads_lists = false;
    }
  }

  ContentBlockingService* service = ContentBlockingService::Get();
  service->Init(std::move(params));
  if (command_line.HasSwitch(kListsSwitch)) {
    // As if the user chose them, so that ClairUI doesn't set the defaults.
    service->SetEnabledLists(
        base::SplitString(command_line.GetSwitchValueASCII(kListsSwitch), ",",
                          base::TRIM_WHITESPACE, base::SPLIT_WANT_NONEMPTY),
        /*as_defaults=*/false);
    service->Start();
  }
}

}  // namespace clair
