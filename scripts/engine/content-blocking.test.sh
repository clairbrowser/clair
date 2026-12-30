#!/bin/bash
# Tests for the parts of Clair's content blocking that are plain C++, in
# engine/overlay/components/clair_content_blocking/core/: the catalog of lists,
# their directives, the lines the engine for pop-ups gets, when the updater
# checks a list, the tracking parameters of an address, and that ClairUI knows each
# regional list's languages. Run directly: ./scripts/engine/content-blocking.test.sh
#
# It compiles them with the system's clang rather than in a Chromium build. What
# the engine does with the lists is tested by ContentBlockingTests, in the
# runtime suite.

set -uo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
overlay="$script_dir/../../engine/overlay"
core="$overlay/components/clair_content_blocking/core"

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

cat >"$workdir/test.cc" <<'EOC'
#include <algorithm>
#include <cstdio>
#include <map>
#include <optional>
#include <set>
#include <string>
#include <string_view>
#include <vector>

#include "components/clair_content_blocking/core/block_lists.h"
#include "components/clair_content_blocking/core/list_schedule.h"
#include "components/clair_content_blocking/core/list_text.h"
#include "components/clair_content_blocking/core/tracking_rules.h"

using namespace clair;
using std::string;
using std::string_view;

static int failures = 0;

static void check(const string& description, bool passed) {
  std::printf("%s %s\n", passed ? "ok      " : "FAIL    ", description.c_str());
  if (!passed) {
    ++failures;
  }
}

static void CheckText(const string& description, string_view text, string_view expected) {
  const string result = PreprocessList(text).text;
  check(description, result == expected);
  if (result != expected) {
    std::printf("         got: %s\n", result.c_str());
  }
}

static bool Applies(const string& condition) {
  return PreprocessList("!#if " + condition + "\nrule\n!#endif\n").text == "rule\n";
}

static void CheckCatalog() {
  const auto lists = BlockLists();
  std::set<string_view> ids;
  std::set<string_view> urls;
  std::set<string_view> defaults;
  std::set<string_view> trusted;
  std::map<BlockListSection, int> count;
  bool usable = true;
  bool own = true;
  bool in_order = std::ranges::is_sorted(lists, {}, &BlockList::section);
  for (const BlockList& list : lists) {
    ids.insert(list.id);
    urls.insert(list.url);
    ++count[list.section];
    if (list.is_default) {
      defaults.insert(list.id);
    }
    if (list.is_trusted) {
      trusted.insert(list.id);
    }
    // An ID names a folder.
    usable = usable && !list.id.empty() && !list.name.empty() &&
             list.id.find_first_not_of("abcdefghijklmnopqrstuvwxyz-") == string_view::npos &&
             list.url.starts_with("https://") && list.home_page.starts_with("https://");
    own = own && !list.url.contains("arc.net") && !list.url.contains("thebrowser");
  }
  check("no two lists share an ID or an address",
        ids.size() == lists.size() && urls.size() == lists.size());
  check("every list has a name, an ID that can name a folder and https addresses", usable);
  check("no address is Arc's mirror", own);
  check("the sections are in order, with 4, 2, 2 and 35 lists",
        in_order && count[BlockListSection::kAds] == 4 && count[BlockListSection::kTrackers] == 2 &&
            count[BlockListSection::kCookieBanners] == 2 && count[BlockListSection::kRegional] == 35);
  check("EasyList is first, and Polska lista the first regional list",
        lists.front().name == "EasyList" && lists[8].name == "Polska lista");
  std::set<string_view> ads_and_trackers;
  std::set<string_view> ublock;
  for (const BlockList& list : lists) {
    if (list.section == BlockListSection::kAds || list.section == BlockListSection::kTrackers) {
      ads_and_trackers.insert(list.id);
    }
    if (list.name.starts_with("uBlock")) {
      ublock.insert(list.id);
    }
  }
  check("the defaults are the Ad Blockers and Trackers lists", defaults == ads_and_trackers);
  check("the trusted lists are uBlock's five", trusted == ublock && ublock.size() == 5);
  check("a list is found by its ID, and an unknown ID isn't",
        FindBlockList("easyprivacy") && FindBlockList("easyprivacy")->name == "EasyPrivacy" &&
            !FindBlockList("nothing"));
}

static void CheckConditions() {
  check("Clair is uBlock Origin in Chromium with user stylesheets",
        Applies("ext_ublock") && Applies("env_chromium") && Applies("cap_user_stylesheet"));
  check("it's no other browser or blocker",
        !Applies("env_safari") && !Applies("env_firefox") && !Applies("env_mobile") &&
            !Applies("ext_ubol") && !Applies("adguard") && !Applies("cap_html_filtering"));
  check("an unknown name is false", !Applies("env_unheard_of") && Applies("!env_unheard_of"));
  check("! negates", Applies("!env_safari") && !Applies("!env_chromium"));
  check("&& wants both", Applies("env_chromium && ext_ublock") && !Applies("env_chromium && env_mobile"));
  check("|| wants either", Applies("env_safari || env_chromium") && !Applies("env_safari || env_firefox"));
  check("&& binds tighter than ||", Applies("env_chromium || env_safari && env_firefox"));
  check("parentheses group", !Applies("(env_chromium || env_safari) && env_firefox") &&
                                 Applies("!(env_safari || env_firefox)"));
  check("a condition needs no spaces", Applies("env_chromium&&!env_mobile"));
  check("a condition that can't be read fails",
        !Applies("env_chromium &&") && !Applies("(env_chromium") && !Applies("env_chromium)") &&
            !Applies("") && !Applies("env_chromium env_chromium") && !Applies(string(1000, '(')));

  CheckText("the directives themselves go", "a\n!#if env_chromium\nb\n!#endif\nc\n", "a\nb\nc\n");
  CheckText("!#else is the other branch",
            "!#if env_safari\na\n!#else\nb\n!#endif\n!#if env_chromium\nc\n!#else\nd\n!#endif\n", "b\nc\n");
  CheckText("a block inside one that fails fails",
            "!#if env_safari\n!#if env_chromium\na\n!#else\nb\n!#endif\nc\n!#endif\nd\n", "d\n");
  CheckText("a block inside one that applies is judged by itself",
            "!#if env_chromium\n!#if env_safari\na\n!#endif\nb\n!#endif\n", "b\n");
  CheckText("a second !#else changes nothing", "!#if env_safari\na\n!#else\nb\n!#else\nc\n!#endif\nd\n", "b\nc\nd\n");
  CheckText("a block that is never closed ends with the text", "a\n!#if env_safari\nb\nc\n", "a\n");
  CheckText("an !#endif or !#else alone changes nothing", "a\n!#endif\nb\n!#else\nc\n", "a\nb\nc\n");
  CheckText("Windows line ends are read", "!#if env_safari\r\na\r\n!#endif\r\nb\r\n", "b\n");
  CheckText("other comments stay", "! Title: x\n!#safari_cb_affinity\na", "! Title: x\n!#safari_cb_affinity\na\n");
}

// Assembles `main` with the files of `files`.
static AssembledList Assemble(const string& main, const std::map<string, string>& files) {
  return AssembleList(main, [&](const string& name) -> const string* {
    const auto found = files.find(name);
    return found == files.end() ? nullptr : &found->second;
  });
}

static void CheckIncludes() {
  AssembledList list = Assemble("a\n!#include b.txt\nc\n", {{"b.txt", "b\n"}});
  check("an included file's rules apply",
        list.text == "a\nc\nb\n" && list.files == std::vector<string>{"b.txt"} && list.missing.empty());
  list = Assemble("!#if env_safari\n!#include b.txt\n!#endif\na\n", {{"b.txt", "b\n"}});
  check("an include in a block that fails isn't used", list.text == "a\n" && list.files.empty());
  list = Assemble("!#include sub/b.txt\n", {{"sub/b.txt", "!#include c.txt\n"}, {"sub/c.txt", "c\n"}});
  check("an included file's own includes are beside it",
        list.text == "c\n" && list.files == std::vector<string>{"sub/b.txt", "sub/c.txt"});
  list = Assemble("!#include sub/b.txt\n", {{"sub/b.txt", "!#if env_safari\nb\n"}, {"c.txt", "c\n"}});
  check("a block left open in an included file ends with it", list.text.empty());
  list = Assemble("a\n!#include b.txt\n", {{"b.txt", "b\n!#include c.txt\n"}, {"c.txt", "c\n!#include b.txt\n"}});
  check("a circle of includes ends", list.text == "a\nb\nc\n" && list.files.size() == 2);
  list = Assemble("a\n!#include b.txt\n!#include c.txt\n", {{"c.txt", "c\n"}});
  check("a missing file is named", list.missing == std::vector<string>{"b.txt"} && list.files.size() == 2);

  bool stays = true;
  for (const char* include : {"../b.txt", "/b.txt", "https://other.test/b.txt", "//other.test/b.txt", "sub/../../b.txt",
                              "sub//b.txt", "./b.txt", "%2e%2e/b.txt", "b.txt?x=/../", "sub/", "sub\\..\\b.txt"}) {
    stays = stays && !ResolveInclude("", include);
  }
  check("an include that leaves the list's folder is left out", stays);
  check("a name may have a space's %20", ResolveInclude("", "alternate%20versions/a.txt") == "alternate%20versions/a.txt");

  string many;
  std::map<string, string> files;
  for (int i = 0; i < 100; ++i) {
    many += "!#include " + std::to_string(i) + ".txt\n";
    files[std::to_string(i) + ".txt"] = "x\n";
  }
  check("a list is made of 50 files at most", Assemble(many, files).files.size() == kMaxListFiles - 1);
  files.clear();
  for (int i = 0; i < 20; ++i) {
    files[std::to_string(i) + ".txt"] = "x\n!#include " + std::to_string(i + 1) + ".txt\n";
  }
  check("includes go 5 levels deep", Assemble("!#include 0.txt\n", files).files.size() == kMaxIncludeDepth);
}

static void CheckPopupLines() {
  const auto takes = [](const string& line) { return PopupLines(line + "\n") == line + "\n"; };
  check("a rule for pop-ups is taken", takes("||ads.test^$popup") && takes("||ads.test^$third-party,popup,domain=a.test"));
  check("a rule for everything is taken", takes("||ads.test^$all"));
  check("an exception for pop-ups is taken", takes("@@||ads.test^$popup"));
  check("a regular expression with a $ is taken", takes("/^https:\\/\\/ads\\.test$/$popup"));
  check("an address with the word isn't",
        !takes("||ads.test/popup.js") && !takes("||ads.test/$popup/all.js$script") && !takes("||ads.test^$script"));
  check("an option that only has the word in it isn't", !takes("||ads.test^$domain=popup.test") && !takes("||a.test^$popunder"));
  check("a comment isn't", !takes("! Pop-ups are $popup"));
  check("Windows line ends are read", PopupLines("||ads.test^$popup\r\n") == "||ads.test^$popup\n");
}

static void CheckSchedule() {
  check("Expires is read in days", ListLifetime("[Adblock Plus 2.0]\n! Expires: 5 days (update frequency)\n") == 5 * kSecondsPerDay);
  check("Expires is read in hours", ListLifetime("! Title: x\n! Expires: 12 hours\n") == 12 * kSecondsPerHour);
  check("a day is a day", ListLifetime("! Expires: 1 day\n") == kSecondsPerDay);
  check("it's 6 hours at least", ListLifetime("! Expires: 1 hour\n") == 6 * kSecondsPerHour && ListLifetime("! Expires: 0 days\n") == 6 * kSecondsPerHour);
  check("it's 14 days at most", ListLifetime("! Expires: 99999999999999 days\n") == 14 * kSecondsPerDay &&
                                    ListLifetime("! Expires: 60 days\n") == 14 * kSecondsPerDay);
  check("it's 4 days without a line that can be read",
        ListLifetime("! Title: x\n||a^\n") == 4 * kSecondsPerDay && ListLifetime("! Expires: soon\n") == 4 * kSecondsPerDay &&
            ListLifetime("") == 4 * kSecondsPerDay);
  check("a unit may be short, or missing for days",
        ListLifetime("! Expires: 5d\n") == 5 * kSecondsPerDay && ListLifetime("! Expires: 12h\n") == 12 * kSecondsPerHour &&
            ListLifetime("! Expires: 3\n") == 3 * kSecondsPerDay && ListLifetime("! Expires: 2 days (updates)\n") == 2 * kSecondsPerDay);
  check("it's 4 days with a unit that can't be read",
        ListLifetime("! Expires: 12 bananas\n") == 4 * kSecondsPerDay && ListLifetime("! Expires: 12huh\n") == 4 * kSecondsPerDay);
  check("Version is read", ListVersion("! Version: 202612281423\n") == 202612281423);
  check("a list may have no version", !ListVersion("! Title: x\n"));

  const string old_copy = "! Version: 202612010000\n";
  const string new_copy = "! Version: 202612280000\n";
  check("the app's copy is used when it's newer", IsBundledCopyNewer(new_copy, old_copy));
  check("the downloaded one is otherwise",
        !IsBundledCopyNewer(old_copy, new_copy) && !IsBundledCopyNewer(new_copy, new_copy) && !IsBundledCopyNewer(new_copy, "||a^\n"));

  check("a list with a header is one", LooksLikeFilterList("[Adblock Plus 2.0]\n! Title: x\n"));
  check("a list with only rules is one", LooksLikeFilterList("\n||ads.test^\n") && LooksLikeFilterList("example.com##.ad\n"));
  check("a list that starts with a byte order mark is one", LooksLikeFilterList("\xEF\xBB\xBF! Title: x\n"));
  check("a page isn't", !LooksLikeFilterList("<!DOCTYPE html>\n<html>\n! x\n") && !LooksLikeFilterList("\n  <html>"));
  check("nothing, or plain text, isn't", !LooksLikeFilterList("") && !LooksLikeFilterList("Not found\n") && !LooksLikeFilterList("{\"a\": 1}\n"));
  check("an included file may start with any rule, or be empty",
        LooksLikeIncludedFile(".ads.test^\n|ws*//*.ads.test^\n") && LooksLikeIncludedFile("&banner=\n") && LooksLikeIncludedFile(""));
  check("a page isn't one either", !LooksLikeIncludedFile("\n <!DOCTYPE html>\n") && !LooksLikeIncludedFile("{}"));

  const int64_t now = 1'000 * kSecondsPerDay;
  check("a list with no copy is due", IsCheckDue({}, now));
  ListChecks checks{.last_success = now, .lifetime = kSecondsPerDay};
  check("a success, or a 304, puts the next check off for the list's lifetime",
        !IsCheckDue(checks, now + kSecondsPerDay - 1) && IsCheckDue(checks, now + kSecondsPerDay));
  check("a clock set back doesn't put it off for longer", IsCheckDue(checks, now - 1));
  checks.failures = 1;
  checks.last_failure = now + kSecondsPerDay;
  check("one failure is tried again the next hour", IsCheckDue(checks, checks.last_failure + kSecondsPerHour));
  checks.failures = 3;
  check("three are tried again a day later", !IsCheckDue(checks, checks.last_failure + kSecondsPerHour) &&
                                                 IsCheckDue(checks, checks.last_failure + kSecondsPerDay));
  check("a list never downloaded backs off too",
        !IsCheckDue({.failures = 3, .last_failure = now}, now + kSecondsPerHour));
}

// What is left of `query` on https://<host><path>, "same" when it stays as it is.
static string Left(const string& host, const string& path, const string& query, const std::vector<TrackingRule>& rules) {
  const string spec = "https://" + host + path + "?" + query;
  return WithoutTracking({.spec = spec, .scheme = "https", .host = host, .path = path, .query = query}, rules)
      .value_or("same");
}

static void CheckTracking() {
  const std::vector<TrackingRule> rules = {
      {.include = {"*://*/*"}, .exclude = {}, .parameters = {"gclid", "fbclid"}},
      {.include = {"*://*.x.test/*", "*://y.test/*"}, .exclude = {"*://*.x.test/keep*"}, .parameters = {"s"}},
      {.include = {"http://plain.test/*", "*://*.z.test", "nonsense", ""}, .exclude = {}, .parameters = {"z"}},
      {.include = {"*://path.test/a/*/c?*q=1*"}, .exclude = {}, .parameters = {"p"}},
  };
  const auto left = [&](const string& query) { return Left("a.test", "/", query, rules); };
  check("a tracking parameter goes, and the others stay in order",
        left("b=2&gclid=1&a=1") == "b=2&a=1" && left("fbclid=x&b=%20+&gclid=1") == "b=%20+");
  check("nothing is left of a query with no other", left("gclid=1") == "" && left("gclid=1&fbclid=2") == "");
  check("an address with none stays as it is", left("a=1&b=2") == "same" && left("") == "same" && left("&&a") == "same");
  check("one with no value stays", left("gclid") == "same" && left("gclid=") == "same" && left("gclid&fbclid=1") == "gclid");
  check("a value may have an equals sign", left("gclid=a=b&c=d=e") == "c=d=e");
  check("only a whole name counts", left("xgclid=1&gclidx=1&GCLID=1&a=gclid=1") == "same");
  check("empty parameters stay", left("&gclid=1&&a=1") == "&&a=1");

  check("a site's parameter goes on the site and its subdomains",
        Left("x.test", "/", "s=1&a=1", rules) == "a=1" && Left("www.x.test", "/p", "s=1", rules) == "" &&
            Left("y.test", "/", "s=1", rules) == "");
  check("and on no other", Left("ax.test", "/", "s=1", rules) == "same" && Left("www.y.test", "/", "s=1", rules) == "same" &&
                               Left("x.test.a.test", "/", "s=1", rules) == "same");
  check("nor on one with the site's address in its own",
        Left("a.test", "/", "u=https://www.x.test/&s=1", rules) == "same");
  check("an address its rule leaves out keeps it",
        Left("x.test", "/keep/this", "s=1", rules) == "same" && Left("x.test", "/keep", "s=1&gclid=1", rules) == "s=1");
  check("a pattern for http isn't for https, and one that can't be read is for none",
        Left("plain.test", "/", "z=1", rules) == "same" && Left("a.z.test", "/", "z=1", rules) == "same");
  check("a path may have * anywhere", Left("path.test", "/a/b/b/c", "p=1&q=1", rules) == "q=1" &&
                                          Left("path.test", "/a/c", "p=1&q=1", rules) == "same" &&
                                          Left("path.test", "/a/b/c", "p=1&q=2", rules) == "same");

  check("an email's parameters go, but where the page needs them",
        left("mkt_tok=1") == "" && left("h_sid=1&h_slt=1&ck_subscriber_id=1") == "" &&
            Left("a.test", "/unsubscribe", "ck_subscriber_id=1", rules) == "same" &&
            Left("a.test", "/email/1", "h_sid=1&h_slt=1", rules) == "same" &&
            Left("a.test", "/Unsubscribe", "mkt_tok=1", rules) == "same" &&
            Left("a.test", "/emailWebview", "mkt_tok=1&gclid=1", rules) == "mkt_tok=1");
  check("and without any rules too", Left("a.test", "/", "mkt_tok=1&gclid=1", {}) == "gclid=1");
  check("an address that is checked for changes stays", Left("urldefense.com", "/v3/", "gclid=1&_hsenc=2", rules) == "same");
}

int main() {
  CheckCatalog();
  CheckConditions();
  CheckIncludes();
  CheckPopupLines();
  CheckSchedule();
  CheckTracking();
  if (failures > 0) {
    std::printf("%d failed\n", failures);
    return 1;
  }
  std::printf("All passed\n");
  return 0;
}
EOC

if ! clang++ -std=c++23 -O1 -Wall -Wextra -Werror -I "$overlay" "$core"/*.cc "$workdir/test.cc" -o "$workdir/test"; then
  echo "FAIL     the code doesn't compile"
  exit 1
fi
"$workdir/test" || exit 1

# ClairUI turns a regional list on by the Mac's language, from a map of its own. A
# list the map lacks, or one whose ID it has wrong, would never turn on.
map="$script_dir/../../native/ClairUI/RegionalBlockLists.swift"
awk -F'"' '/\.id = "/ { id = $2 } /\.section = kRegional/ { print id }' "$core/block_lists.cc" | sort >"$workdir/catalog"
sed -n 's/^ *"\([a-z-]*\)": \["[a-z", ]*\],$/\1/p' "$map" | sort >"$workdir/map"
if [[ -s "$workdir/catalog" ]] && diff "$workdir/catalog" "$workdir/map"; then
  echo "ok       ClairUI has the languages of every regional list"
else
  echo "FAIL     ClairUI has the languages of every regional list (RegionalBlockLists.swift)"
  exit 1
fi
