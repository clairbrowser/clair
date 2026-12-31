// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import XCTest

extension Browser {
  /// Opens Settings on its Privacy page.
  func openPrivacyPage() throws {
    ui.typeKey(",", modifierFlags: .command)
    let page = ui.toolbars.buttons["Privacy"]
    try require(page.appears(within: 15), "Settings has no Privacy page")
    page.click()
    try require(ui.windows["Privacy"].appears(within: 10), "The Privacy page didn't open")
  }

  /// The Privacy page's switch for a category.
  func blockingSwitch(_ category: String) -> XCUIElement {
    ui.windows["Privacy"].descendants(matching: .any).matching(identifier: "clair.blocking.\(category)").firstMatch
  }

  func isBlocking(_ category: String) -> Bool? { PeekTests.isOn(blockingSwitch(category)) }
}

/// Content blocking (content-blocking spec). Runtime tests because the engine
/// does it: the requests of real pages, frames and workers, what a page shows,
/// the windows it opens, the tracking parameters of addresses, and the lists'
/// downloads and files, and what the interface's switches do to a page. The
/// lists are the suite's own, `pages/blocking/lists`, which its server serves in the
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
    let extensionPath = Fixture.directory.appending(path: "extensions/blocked-request").path
    try await browser.start(
      arguments: [Self.hosts, Self.lists + ",easyprivacy", "--load-extension=\(extensionPath)"], listServer: listServer)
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
    expect("socket", "failed", "The shared worker's WebSocket got an answer, or the worker didn't run")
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
    expect("edited", false, "A card shows, though its text came to match")
    expect("relabelled", false, "An element shows, though its attribute came to match")
    expect("srcdoc", false, "An ad in a frame with no address shows")
    // What the page can't tell apart: the server had no request at all.
    for blocked in ["link.html?ad", "?included", "?stub", "?frame", "?from-a-worker"] {
      let count = try await hits(blocked)
      XCTAssertEqual(count, 0, "The server was asked for \(blocked)")
    }

    // What an extension asks for itself is its own.
    let worker = try await extensionWorker(browser, named: "Clair Test Request")
    let ownRequest = try await worker.evaluate("loads('\(at("ads.test", "pages/link.html?from-an-extension"))')") as? Bool
    XCTAssertEqual(ownRequest, true, "An extension's own request was blocked")
    worker.close()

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
    try await checkTrackingParameters(tab)
  }

  /// The pages asked for with `text` in their address. A redirect's own address
  /// has the one it leads to.
  private func pagesAsked(_ text: String) async throws -> [String] {
    try await ask("paths", text).split(separator: "\n").map(String.init).filter { $0.hasPrefix("/pages/") }
  }

  /// The parameters that only track the user, on their way to another site.
  /// Which ones those are is `content-blocking.test.sh`'s.
  private func checkTrackingParameters(_ tab: DevToolsSession) async throws {
    let page = at("shop.test", "pages/blocking/page.html")
    func search() async throws -> String? { try await tab.evaluate("location.search") as? String }

    try await tab.navigate(to: page + "?keep=typed&gclid=typed")
    var left = try await search()
    XCTAssertEqual(left, "?keep=typed", "A typed address kept its tracking parameter")
    try await tab.navigate(to: at("site.test", "redirect?\(page)?gclid=redirected&keep=redirected"))
    left = try await search()
    XCTAssertEqual(left, "?keep=redirected", "A redirect to another site kept its tracking parameter")

    // From this page, a request, one that is redirected and a frame.
    let requests = [
      "loads(at('other.test', 'link.html?gclid=request&keep=request'))",
      "loads('/redirect?' + at('other.test', 'link.html?gclid=sent-on&keep=sent-on'))",
      "frameHeight(at('other.test', 'link.html?gclid=frame&keep=frame')).then((height) => height > 0)",
    ]
    for (request, name) in zip(requests, ["request", "sent-on", "frame"]) {
      let loaded = try await tab.evaluate(request) as? Bool
      XCTAssertEqual(loaded, true, "\(name): it didn't load without its tracking parameter")
      let asked = try await pagesAsked("keep=\(name)")
      XCTAssertEqual(asked, ["/pages/link.html?keep=\(name)"], "\(name): it kept its tracking parameter")
    }
    for name in ["typed", "redirected"] {
      let asked = try await pagesAsked("gclid=\(name)")
      XCTAssertEqual(asked, [], "\(name): the server was told the tracking parameter")
    }

    // A site may have them in its own addresses.
    let own = try await tab.evaluate("loads('link.html?gclid=own')") as? Bool
    XCTAssertEqual(own, true, "A site's own request didn't load")
    let asked = try await pagesAsked("gclid=own")
    XCTAssertEqual(asked.count, 1, "A site's own address lost a parameter")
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

    // A tab the user asks for with Cmd is theirs, whatever a list says.
    let link = try await tab.evaluate(
      "(({x, y}) => [x + 20, y + 20])(document.getElementById('ad-link').getBoundingClientRect())") as? [Double]
    let point = try XCTUnwrap(link)
    for type in ["mousePressed", "mouseReleased"] {
      // 4 is Cmd.
      try await tab.send(
        "Input.dispatchMouseEvent",
        ["type": type, "x": point[0], "y": point[1], "button": "left", "clickCount": 1, "modifiers": 4])
    }
    let chosen = await Harness.wait(for: 10) {
      try await browser.pageTargets().contains { $0.url.hasSuffix("?popup-chosen") }
    }
    XCTAssertTrue(chosen, "Cmd+click on a link to a blocked pop-up opened no tab")

    // A rule that doesn't name pop-ups leaves a window alone.
    let linked = try await tab.evaluate("open_.link()") as? Bool
    XCTAssertEqual(linked, true, "A window for a host blocked only inside pages was refused")
    let shown = await Harness.wait(for: 10) {
      try await browser.pageTargets().contains { $0.url.hasSuffix("?linked") }
    }
    XCTAssertTrue(shown, "A window for a host blocked only inside pages closed")
  }

  /// The lists' downloads and files, and excluded sites, over three launches:
  /// the first downloads the lists; the second checks them again, with one of
  /// them damaged, another whose new copy can't be had whole, and two sites
  /// excluded; and the third has no list switch and a ClairUI that doesn't
  /// start blocking, as one without the settings to turn it off, so nothing
  /// does.
  func testListsAndExcludedSitesAcrossLaunches() async throws {
    let lists = Self.lists + ",ublock-unbreak"
    let browser = try Browser()
    self.browser = browser
    try await browser.start(arguments: [Self.hosts, lists], listServer: listServer)
    // localhost, where Chromium allows a service worker over HTTP.
    let service = url("blocking/service.html")
    var tab = try await browser.open(at("site.test", "pages/blocking/page.html"))
    try await waitForBlocking(in: tab)
    try await tab.navigate(to: service)
    var loads = try await tab.evaluate("loadsThroughWorker()") as? Bool
    XCTAssertEqual(loads, false, "A service worker's request for an ad loaded")
    // No list of trackers is on.
    try await tab.navigate(to: at("site.test", "pages/link.html?gclid=no-trackers"))
    var search = try await tab.evaluate("location.search") as? String
    XCTAssertEqual(search, "?gclid=no-trackers", "An address lost its tracking parameter with no list of trackers on")

    let first = try await ask("headers", "/lists/easylist.to/easylist/easylist.txt").lowercased()
    XCTAssertTrue(first.contains("user-agent: mozilla/5.0"), "The download's user agent isn't Clair's usual one: \(first)")
    for header in ["cookie:", "authorization:", "referer:", "origin:", "if-modified-since:", "x-client"] {
      XCTAssertFalse(first.contains(header), "A list's first download sent \(header)")
    }
    let others = try await ask("paths", "/lists/").split(separator: "\n")
    XCTAssertEqual(
      Set(others.map { String($0.split(separator: "/").last ?? "") }),
      ["easylist.txt", "filters.min.txt", "more.txt", "unbreak.min.txt"], "Lists that are off were asked for")
    tab.close()
    try await browser.quit()

    let folder = browser.dataDirectory.appending(path: "Content Blocking/lists")
    /// Has a list checked again at the next launch. The suite's files all have
    /// the time they were copied, so a list whose new copy matters forgets
    /// which one it has: the server would say that nothing changed.
    func expire(_ list: String, forgettingItsCopy: Bool = false) throws {
      let file = folder.appending(path: "\(list)/metadata.json")
      var metadata = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
      metadata["checked"] = "0"
      if forgettingItsCopy {
        let files = try XCTUnwrap(metadata["files"] as? [[String: Any]])
        metadata["files"] = files.map { $0.merging(["last_modified": ""]) { _, new in new } }
      }
      try JSONSerialization.data(withJSONObject: metadata).write(to: file)
    }
    try expire("easylist")
    try expire("ublock-ads", forgettingItsCopy: true)
    try Data("damaged".utf8).write(to: folder.appending(path: "ublock-unbreak/0.txt"))
    try browser.editClairState { state in
      var blocking = state["content_blocking"] as? [String: Any] ?? [:]
      blocking["excluded_sites"] = ["localhost", "ads.test"]
      state["content_blocking"] = blocking
    }

    try await browser.start(
      arguments: [Self.hosts, lists + ",easyprivacy"], listServer: "\(fixture.baseURL)/pages/blocking/lists-later")
    tab = try await browser.open(at("site.test", "pages/blocking/page.html"))
    let checked = await Harness.wait(for: 30) {
      let headers = try await self.ask("headers", "/lists-later/easylist.to/easylist/easylist.txt").lowercased()
      return headers.contains("if-modified-since:")
    }
    XCTAssertTrue(checked, "The second check of a list didn't say which copy Clair has")
    let tried = await Harness.wait(for: 20) { try await self.hits("parts/gone.txt") ?? 0 > 0 }
    XCTAssertTrue(tried, "The later copy's included file wasn't asked for")
    // From the copy of a list whose later one couldn't be had whole.
    try await waitForBlocking(in: tab)
    let repaired = await Harness.wait(for: 20) {
      try await tab.evaluate("loads(at('damaged.test', 'link.html?probe'))") as? Bool == false
    }
    XCTAssertTrue(repaired, "The damaged list wasn't downloaded again")
    // The worker the first launch registered, on a site that's excluded now.
    try await tab.navigate(to: service)
    loads = try await tab.evaluate("loadsThroughWorker()") as? Bool
    XCTAssertEqual(loads, true, "A service worker's request was blocked on an excluded site")
    try await tab.navigate(to: url("link.html?gclid=excluded"))
    search = try await tab.evaluate("location.search") as? String
    XCTAssertEqual(search, "?gclid=excluded", "An excluded site's address lost its tracking parameter")
    // The site of the page counts, not that of a frame, which is excluded.
    try await tab.navigate(to: at("site.test", "pages/blocking/page.html"))
    let framed = try await tab.evaluate("frameHeight(at('ads.test', 'link.html?frame-again'))") as? Int
    XCTAssertEqual(framed, 0, "A frame loaded in another site's page because the frame's own site is excluded")
    tab.close()
    try await browser.quit()

    // The lists are still on, one is due and one is missing, and nothing turns
    // blocking on.
    try expire("easylist")
    try FileManager.default.removeItem(at: folder.appending(path: "ublock-ads"))
    let downloads = try await hits("/lists")
    try await browser.start(
      arguments: [Self.hosts], environment: ["CLAIR_TEST_NO_CONTENT_BLOCKING": "1"], listServer: listServer)
    tab = try await browser.open(at("site.test", "pages/blocking/page.html"))
    defer { tab.close() }
    // Nothing shows that no check will come. With a list server, one comes a
    // second after Clair has started.
    try await Task.sleep(for: .seconds(3))
    let ad = try await tab.evaluate("loads(at('ads.test', 'link.html?not-started'))") as? Bool
    XCTAssertEqual(ad, true, "Something was blocked before anything started blocking")
    let shows = try await tab.evaluate("shows('.clair-ad')") as? Bool
    XCTAssertEqual(shows, true, "Something was hidden before anything started blocking")
    let after = try await hits("/lists")
    XCTAssertEqual(after, downloads, "A list was asked for before anything started blocking")
  }

  /// The way through the interface, with no list switch: a new data folder
  /// blocks ads and trackers, the Site Control Center's switch turns that off
  /// for the page's site and reloads it, and what Settings turns off, ads here,
  /// stays off after a relaunch, with the rest on. ClairUI's unit tests cover
  /// which lists a switch turns, and everything turned off.
  func testTheInterfacesSwitches() async throws {
    let browser = try Browser()
    self.browser = browser
    try await browser.start(arguments: [Self.hosts], listServer: listServer)
    var tab = try await browser.open(at("site.test", "pages/blocking/page.html"))
    try await waitForBlocking(in: tab)
    try await tab.navigate(to: at("shop.test", "pages/blocking/page.html?gclid=interface"))
    let search = try await tab.evaluate("location.search") as? String
    XCTAssertEqual(search, "", "A new data folder doesn't block trackers")

    let loadsAd = "loads(at('ads.test', 'link.html?switched'))"
    _ = try await tab.evaluate("window.before = true")
    browser.element("clair.siteControls", in: browser.element("clair.toolbar")).click()
    let toggle = browser.ui.descendants(matching: .any).matching(identifier: "clair.blockAds").firstMatch
    try require(toggle.appears(within: 10), "The Site Control Center has no Block Ads & Trackers")
    XCTAssertEqual(PeekTests.isOn(toggle), true, "The switch is off on a site that isn't excluded")
    toggle.click()
    let reloaded = await Harness.wait(for: 15) {
      try await tab.evaluate("window.before === undefined && document.readyState === 'complete'") as? Bool == true
    }
    XCTAssertTrue(reloaded, "The switch didn't reload the page")
    var ad = try await tab.evaluate(loadsAd) as? Bool
    XCTAssertEqual(ad, true, "An excluded site's page is still blocked")
    XCTAssertTrue(toggle.exists, "The switch closed the Site Control Center")
    XCTAssertEqual(PeekTests.isOn(toggle), false, "The switch didn't turn off")
    browser.ui.typeKey(.escape, modifierFlags: [])

    try browser.openPrivacyPage()
    XCTAssertEqual(browser.isBlocking("cookieBanners"), false, "Cookie banners are blocked by default")
    for category in ["ads", "trackers"] {
      XCTAssertEqual(browser.isBlocking(category), true, "\(category): not blocked by default")
    }
    browser.blockingSwitch("ads").click()
    let off = await Harness.wait(for: 5) { browser.isBlocking("ads") == false }
    XCTAssertTrue(off, "ads: its switch didn't turn off")
    tab.close()
    try await browser.quit()

    try await browser.start(arguments: [Self.hosts], listServer: listServer)
    // A site that isn't excluded.
    tab = try await browser.open(at("site.test", "pages/blocking/page.html"))
    defer { tab.close() }
    // An ad that loads means nothing until the lists are in use, which a
    // tracking parameter's removal shows.
    let inUse = await Harness.wait(for: 30) {
      try await tab.navigate(to: self.at("other.test", "pages/blocking/page.html?gclid=relaunched"))
      return try await tab.evaluate("location.search") as? String == ""
    }
    try require(inUse, "Trackers, left on, aren't blocked after a relaunch")
    try await tab.navigate(to: at("site.test", "pages/blocking/page.html"))
    ad = try await tab.evaluate(loadsAd) as? Bool
    XCTAssertEqual(ad, true, "Ads, turned off, are blocked after a relaunch")
  }
}
