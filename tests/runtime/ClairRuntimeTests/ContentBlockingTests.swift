// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import XCTest

/// Content blocking (content-blocking spec). Runtime tests because the engine
/// does it: the requests of real pages, frames and workers, what a page shows,
/// the windows it opens, and the lists' downloads and files. The lists are the
/// suite's own, `pages/blocking/lists`, which its server serves in the
/// publishers' place; `scripts/engine/content-blocking.test.sh` covers how
/// lists are read and when they're due.
@MainActor
final class ContentBlockingTests: NativeWindowTestCase {
  /// Every `.test` host is the suite's server.
  private static let hosts = "--host-resolver-rules=MAP *.test 127.0.0.1"
  private static let lists = "--clair-content-blocking-lists=easylist,ublock-ads"

  private var listServer: String { "\(fixture.baseURL)/pages/blocking/lists" }

  /// The suite's server under another host's name.
  private func at(_ host: String, _ path: String) -> String {
    "\(fixture.baseURL)/\(path)".replacingOccurrences(of: "//localhost", with: "//\(host)")
  }

  private func ask(_ question: String, _ text: String) async throws -> String {
    let url = try XCTUnwrap(URL(string: "\(fixture.baseURL)/\(question)?\(text)"))
    let (data, _) = try await URLSession.shared.data(from: url)
    return String(decoding: data, as: UTF8.self)
  }

  /// How many requests the server has had with `text` in their path.
  private func hits(_ text: String) async throws -> Int? { Int(try await ask("hits", text)) }

  /// Waits until the lists are in use: a page's request for an ad fails.
  private func waitForBlocking(in tab: DevToolsSession) async throws {
    let blocking = await Harness.wait(for: 30) {
      let ad = try await tab.evaluate("loads(at('ads.test', 'link.html?probe'))") as? Bool
      // From the list's last file.
      let included = try await tab.evaluate("loads(at('included.test', 'link.html?probe'))") as? Bool
      return ad == false && included == false
    }
    try require(blocking, "The lists block nothing within 30 seconds")
  }

  /// One launch for all that lists do to pages.
  func testWhatListsDo() async throws {
    let browser = try Browser()
    self.browser = browser
    try await browser.start(arguments: [Self.hosts, Self.lists], listServer: listServer)
    let tab = try await browser.open(at("site.test", "pages/blocking/page.html"))
    defer { tab.close() }
    try await waitForBlocking(in: tab)

    // A page loaded now has everything the lists do.
    try await tab.navigate(to: at("site.test", "pages/blocking/page.html"))
    let json = try await tab.evaluate("results()") as? String
    let results = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(try XCTUnwrap(json).utf8)) as? [String: Any])
    func expect(_ name: String, _ value: AnyHashable, _ message: String) {
      XCTAssertEqual(results[name] as? AnyHashable, value, message)
    }
    expect("ad", false, "A blocked request loaded")
    expect("excepted", true, "A list's exception didn't let a request through")
    expect("included", false, "A rule from an included file blocked nothing")
    expect("stub", true, "A blocked script wasn't answered with its stand-in")
    expect("redirected", false, "A redirect to a blocked address was followed")
    expect("adFrame", 0, "A blocked frame takes room")
    expect("exceptedFrame", true, "A frame that a list excepts takes no room")
    expect("flagAtStart", true, "The scriptlet ran after the page's first script")
    expect("stored", "clairConsent", "A trusted scriptlet has to run for uBlock's list, and only for it")
    expect("banner", false, "A site's rule hides nothing")
    expect("generic", false, "A rule for every site hides nothing")
    expect("genericExcepted", true, "A rule excepted on the site hides all the same")
    expect("forSafari", true, "A rule for Safari applies")
    expect("forChromium", false, "A rule for Chromium doesn't apply")
    expect("sponsored", false, "A rule by text hides nothing")
    expect("form", false, "A form with controls named as the DOM's own methods shows")
    expect("byPath", false, "A rule by path hides nothing")
    expect("byAttribute", false, "A rule by a quoted regular expression hides nothing")
    expect("news", true, "A rule by text hides what hasn't the text")
    expect("removed", true, "A rule that removes an element left it")
    expect("styled", "0.5", "A rule's style isn't applied")
    expect("late", false, "An ad added later shows")
    expect("lateCard", false, "A card added later shows, though its text matches")
    expect("srcdoc", false, "An ad in a frame with no address shows")
    // What the page can't tell apart: the server had no request at all.
    for blocked in ["link.html?ad", "?included", "?stub", "?frame", "?from-a-worker"] {
      let count = try await hits(blocked)
      XCTAssertEqual(count, 0, "The server was asked for \(blocked)")
    }

    // The page a tab goes to is never blocked, whatever its host.
    try await tab.navigate(to: at("ads.test", "pages/link.html?typed"))
    let typed = try await tab.evaluate("document.title") as? String
    XCTAssertEqual(typed, "Clair link page", "A tab couldn't go to a host that lists block")

    // A `$csp` rule, on the one page it names, unless it would report to a
    // server.
    for (query, runs) in [("", true), ("?strict", false), ("?reported", true)] {
      try await tab.navigate(to: at("site.test", "pages/blocking/strict.html\(query)"))
      let ran = try await tab.evaluate("window.inlineRan === true") as? Bool
      XCTAssertEqual(ran, runs, "strict.html\(query): its inline script ran: \(String(describing: ran))")
    }

    // A page with an opaque origin counts as the site it's from.
    try await tab.navigate(to: at("site.test", "sandboxed?blocking/page.html"))
    let sandboxed = try await tab.evaluate("loads(at('ads.test', 'link.html?sandboxed'))") as? Bool
    XCTAssertEqual(sandboxed, false, "A sandboxed page's request for an ad loaded")

    // An incognito window has the same lists.
    let session = try await browser.browserSession()
    defer { session.close() }
    let context = try await session.send("Target.createBrowserContext")["browserContextId"] as? String
    let target = try await session.send(
      "Target.createTarget", ["url": "about:blank", "browserContextId": try XCTUnwrap(context)])
    let incognito = try await browser.session(onTarget: try XCTUnwrap(target["targetId"] as? String))
    defer { incognito.close() }
    try await incognito.navigate(to: at("site.test", "pages/blocking/page.html"))
    let private_ = try await incognito.evaluate("loads(at('ads.test', 'link.html?incognito'))") as? Bool
    XCTAssertEqual(private_, false, "An incognito window's request for an ad loaded")

    try await checkPopups(browser, tab)
  }

  /// The windows a page opens after a click, one at a time.
  private func checkPopups(_ browser: Browser, _ tab: DevToolsSession) async throws {
    try await tab.navigate(to: at("site.test", "pages/blocking/popups.html"))
    let before = try await browser.pageTargets().count
    let refused = try await tab.evaluate("open_.ad()") as? Bool
    XCTAssertEqual(refused, true, "A page got a window for an address that lists block as a pop-up")
    let afterRefusal = try await browser.pageTargets().count
    XCTAssertEqual(afterRefusal, before, "The refused pop-up left a tab")

    for kind in ["redirect", "blank"] {
      let opened = try await tab.evaluate("open_.\(kind)()") as? Bool
      XCTAssertEqual(opened, true, "\(kind): the page got no window")
      let closed = await Harness.wait(for: 10) { try await browser.pageTargets().count == before }
      XCTAssertTrue(closed, "\(kind): the window that went to the ad stayed open")
    }
    // The redirect's own path has the address too.
    let asked = try await ask("paths", "?popup").split(separator: "\n").filter { $0.hasPrefix("/pages/") }
    XCTAssertEqual(asked, [], "The server was asked for a pop-up's page")

    // A rule that doesn't name pop-ups leaves a window alone.
    let linked = try await tab.evaluate("open_.link()") as? Bool
    XCTAssertEqual(linked, true, "A window for a host blocked only inside pages was refused")
    let shown = await Harness.wait(for: 10) {
      try await browser.pageTargets().contains { $0.url.hasSuffix("?linked") }
    }
    XCTAssertTrue(shown, "A window for a host blocked only inside pages closed")
  }

  /// The lists' downloads and files, and excluded sites, over three launches:
  /// the first downloads the lists; the second checks them again, one of them
  /// damaged, with a site excluded; and the third has no list switch, so
  /// nothing starts blocking.
  func testListsAndExcludedSitesAcrossLaunches() async throws {
    let browser = try Browser()
    self.browser = browser
    try await browser.start(arguments: [Self.hosts, Self.lists], listServer: listServer)
    // localhost, where Chromium allows a service worker over HTTP.
    let service = url("blocking/service.html")
    var tab = try await browser.open(at("site.test", "pages/blocking/page.html"))
    try await waitForBlocking(in: tab)
    try await tab.navigate(to: service)
    var loads = try await tab.evaluate("loadsThroughWorker()") as? Bool
    XCTAssertEqual(loads, false, "A service worker's request for an ad loaded")

    let first = try await ask("headers", "lists/easylist.to/easylist/easylist.txt").lowercased()
    XCTAssertTrue(first.contains("user-agent: mozilla/5.0"), "The download's user agent isn't Clair's usual one: \(first)")
    for header in ["cookie:", "authorization:", "referer:", "origin:", "if-modified-since:", "x-client"] {
      XCTAssertFalse(first.contains(header), "A list's first download sent \(header)")
    }
    let others = try await ask("paths", "/lists/").split(separator: "\n")
    XCTAssertEqual(
      Set(others.map { String($0.split(separator: "/").last ?? "") }), ["easylist.txt", "filters.min.txt", "more.txt"],
      "Lists that are off were asked for")
    tab.close()
    try await browser.quit()

    // Both lists are due again, and one can't be read.
    let folder = browser.dataDirectory.appending(path: "Content Blocking/lists")
    let metadata = folder.appending(path: "easylist/metadata.json")
    var easylist = try XCTUnwrap(
      JSONSerialization.jsonObject(with: Data(contentsOf: metadata)) as? [String: Any])
    easylist["checked"] = "0"
    try JSONSerialization.data(withJSONObject: easylist).write(to: metadata)
    try Data("damaged".utf8).write(to: folder.appending(path: "ublock-ads/0.txt"))
    try browser.editClairState { state in
      var blocking = state["content_blocking"] as? [String: Any] ?? [:]
      blocking["excluded_sites"] = ["localhost"]
      state["content_blocking"] = blocking
    }

    try await browser.start(arguments: [Self.hosts, Self.lists], listServer: listServer)
    tab = try await browser.open(at("site.test", "pages/blocking/page.html"))
    try await waitForBlocking(in: tab)
    let checked = await Harness.wait(for: 20) {
      try await self.ask("headers", "lists/easylist.to/easylist/easylist.txt").lowercased().contains("if-modified-since:")
    }
    XCTAssertTrue(checked, "The second check of a list didn't say which copy Clair has")
    // The worker the first launch registered, on a site that's excluded now.
    try await tab.navigate(to: service)
    loads = try await tab.evaluate("loadsThroughWorker()") as? Bool
    XCTAssertEqual(loads, true, "A service worker's request was blocked on an excluded site")
    // The site of the page counts, not a frame's.
    try await tab.navigate(to: at("site.test", "pages/blocking/page.html"))
    let framed = try await tab.evaluate("frameHeight(at('ads.test', 'link.html?frame-again'))") as? Int
    XCTAssertEqual(framed, 0, "An excluded site changed what another site's page loads")
    tab.close()
    try await browser.quit()

    // The lists are still on, but nothing turned blocking on.
    let downloads = try await hits("/lists/")
    try await browser.start(arguments: [Self.hosts])
    tab = try await browser.open(at("site.test", "pages/blocking/page.html"))
    defer { tab.close() }
    let ad = try await tab.evaluate("loads(at('ads.test', 'link.html?not-started'))") as? Bool
    XCTAssertEqual(ad, true, "Something was blocked before anything started blocking")
    let shows = try await tab.evaluate("shows('.clair-ad')") as? Bool
    XCTAssertEqual(shows, true, "Something was hidden before anything started blocking")
    let after = try await hits("/lists/")
    XCTAssertEqual(after, downloads, "A launch with no list server asked for a list")
  }
}
