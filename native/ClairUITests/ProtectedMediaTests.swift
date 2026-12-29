// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The known services and what matches them (protected-media spec).
struct ProtectedMediaSitesTests {
  private func entry(_ url: String, environment: [String: String] = [:]) -> ProtectedMediaSites.Entry? {
    ProtectedMediaSites(environment: environment).entry(for: URL(string: url))
  }

  @Test(arguments: [
    ("https://www.netflix.com/login", "Netflix", "netflix.com"),
    ("https://www.disneyplus.com/home", "Disney+", "disneyplus.com"),
    ("https://play.max.com/", "HBO Max", "max.com"),
    ("https://www.hbomax.com/", "HBO Max", "hbomax.com"),
    ("https://www.primevideo.com/", "Prime Video", "primevideo.com"),
    ("https://www.hulu.com/welcome", "Hulu", "hulu.com"),
    ("https://tv.apple.com/us", "Apple TV", "apple.com"),
    ("https://www.peacocktv.com/", "Peacock", "peacocktv.com"),
    ("https://www.paramountplus.com/", "Paramount+", "paramountplus.com"),
    ("https://www.crunchyroll.com/", "Crunchyroll", "crunchyroll.com"),
    ("https://www.hotstar.com/in", "JioHotstar", "hotstar.com"),
    ("https://www.jiohotstar.com/", "JioHotstar", "jiohotstar.com"),
    ("https://v.qq.com/", "Tencent Video", "qq.com"),
    ("https://tv.youtube.com/", "YouTube TV", "youtube.com"),
    ("https://open.spotify.com/track/abc", "Spotify", "spotify.com"),
    ("https://music.apple.com/us/new", "Apple Music", "apple.com"),
    ("https://tidal.com/album/1", "Tidal", "tidal.com"),
    ("https://www.deezer.com/en/", "Deezer", "deezer.com"),
  ])
  func aServicesPageMatches(url: String, service: String, site: String) {
    #expect(entry(url)?.service == service)
    #expect(entry(url)?.site == site)
  }

  @Test(arguments: [
    "amazon.com", "amazon.co.uk", "amazon.de", "amazon.fr", "amazon.it", "amazon.es", "amazon.ca", "amazon.co.jp",
    "amazon.com.au", "amazon.in", "amazon.com.mx", "amazon.com.br",
  ])
  func amazonsStoresHaveVideoAndMusic(store: String) {
    #expect(entry("https://www.\(store)/gp/video/storefront")?.service == "Prime Video")
    #expect(entry("https://www.\(store)/gp/video")?.site == store)
    #expect(entry("https://music.\(store)/")?.service == "Amazon Music")
    #expect(entry("https://music.\(store)/")?.site == store)
    #expect(entry("https://www.\(store)/dp/B000000000") == nil)
  }

  /// Whatever the port or the case, but no host or path that only starts the
  /// same, no other page of a site whose player alone is listed, and no
  /// other scheme.
  @Test func onlyAServicesPagesMatch() {
    #expect(entry("http://NETFLIX.com:8080/")?.service == "Netflix")
    for url in [
      "https://netflix.com.example.org/", "https://notnetflix.com/", "https://www.amazon.com/gp/videogames",
      "https://accounts.spotify.com/login", "https://www.youtube.com/watch?v=abc", "https://www.apple.com/",
      "ftp://netflix.com/", "chrome://newtab/", "view-source:https://www.netflix.com/",
    ] {
      #expect(entry(url) == nil, "\(url)")
    }
    #expect(ProtectedMediaSites().entry(for: nil) == nil)
  }

  @Test func theTestVariableAddsEntries() {
    let environment = [ProtectedMediaSites.testVariable: "localhost,a.example/watch"]
    #expect(entry("http://localhost:8765/a.html", environment: environment)?.site == "localhost")
    #expect(entry("https://a.example/watch/1", environment: environment) != nil)
    #expect(entry("https://a.example/", environment: environment) == nil)
    #expect(entry("https://www.netflix.com/", environment: environment) != nil)
    #expect(entry("http://localhost/") == nil)
  }
}

/// When the message shows, and the setting that turns it off.
@MainActor
struct ProtectedMediaLogicTests {
  private let netflix = URL(string: "https://www.netflix.com/login")
  private let browse = URL(string: "https://www.netflix.com/browse")
  private let disney = URL(string: "https://www.disneyplus.com/")
  private let spotify = URL(string: "https://open.spotify.com/")
  private let example = URL(string: "https://example.com/")

  private func preference() -> ProtectedMediaPreference {
    ProtectedMediaPreference(defaults: UserDefaults(suiteName: "ClairUITests.ProtectedMedia.\(UUID().uuidString)")!)
  }

  @Test func itShowsOnceUntilTheTabComesBack() {
    let media = ProtectedMediaModel()
    #expect(media.activeTabShows(netflix, in: 1)?.service == "Netflix")
    #expect(media.activeTabShows(browse, in: 1) == nil)
    #expect(media.activeTabShows(example, in: 1) == nil)
    #expect(media.activeTabShows(netflix, in: 1) != nil)
    // Another service, and another tab, are arrivals of their own.
    #expect(media.activeTabShows(disney, in: 1)?.service == "Disney+")
    #expect(media.activeTabShows(netflix, in: 2) != nil)
  }

  /// A service that takes the page to its other domain is one visit.
  @Test func aRedirectWithinAServiceIsOneVisit() {
    let media = ProtectedMediaModel()
    #expect(media.activeTabShows(URL(string: "https://max.com/"), in: 1) != nil)
    #expect(media.activeTabShows(URL(string: "https://www.hbomax.com/"), in: 1) == nil)
  }

  /// A tab in the background keeps the message for when it's selected, and
  /// one that left and came back there has it again.
  @Test func aBackgroundTabWaits() {
    let media = ProtectedMediaModel()
    media.tabChanged(1, url: spotify)
    #expect(media.activeTabShows(spotify, in: 1) != nil)
    media.tabChanged(1, url: spotify)
    #expect(media.activeTabShows(spotify, in: 1) == nil)
    media.tabChanged(1, url: example)
    media.tabChanged(1, url: spotify)
    #expect(media.activeTabShows(spotify, in: 1) != nil)
  }

  /// Off for one site, it shows on the others; on again, it waits for the
  /// next arrival.
  @Test func theSettingIsTheSites() {
    let media = ProtectedMediaModel()
    media.setOff(true, for: "netflix.com")
    #expect(media.activeTabShows(netflix, in: 1) == nil)
    #expect(media.activeTabShows(disney, in: 2) != nil)
    media.setOff(false, for: "netflix.com")
    #expect(media.activeTabShows(browse, in: 1) == nil)
    #expect(media.activeTabShows(example, in: 1) == nil)
    #expect(media.activeTabShows(netflix, in: 1) != nil)
  }

  /// It's off on all the site's pages, its sign-in too, and on no other's.
  @Test func theSettingCoversTheWholeSite() {
    let media = ProtectedMediaModel(siteOf: FakeHost.site)
    media.setOff(true, for: "spotify.com")
    for url in ["https://open.spotify.com/", "https://accounts.spotify.com/login", "https://spotify.com/"] {
      #expect(media.isOff(for: URL(string: url)), "\(url)")
    }
    for url in ["https://notspotify.com/", "https://www.netflix.com/", "chrome://newtab/"] {
      #expect(!media.isOff(for: URL(string: url)), "\(url)")
    }
  }

  @Test func theSettingOutlivesTheApp() {
    let preference = preference()
    ProtectedMediaModel(preference: preference).setOff(true, for: "spotify.com")
    #expect(ProtectedMediaModel(preference: preference).activeTabShows(spotify, in: 1) == nil)
    ProtectedMediaModel(preference: preference).setOff(false, for: "spotify.com")
    #expect(ProtectedMediaModel(preference: preference).activeTabShows(spotify, in: 1) != nil)
  }

  /// The stored key and format, which a later version has to read.
  @Test func theSettingIsStoredAsAListOfSites() {
    let preference = preference()
    #expect(preference.offSites.isEmpty)
    preference.setOff(true, for: "spotify.com")
    preference.setOff(true, for: "netflix.com")
    #expect(
      preference.defaults.array(forKey: "ClairProtectedMediaOffSites") as? [String] == ["netflix.com", "spotify.com"])
  }

  /// The balloon goes with another tab or another site, and stays where the
  /// service or its site took the page, unless it's off there.
  @Test func theBalloonStaysOnTheSite() throws {
    let sites = ProtectedMediaSites()
    func stays(_ from: String, _ to: String?, tab: TabID = 1, isOff: Bool = false) throws -> Bool {
      let entry = try #require(sites.entry(for: URL(string: from)))
      let message = ProtectedMediaMessage(tabID: 1, site: entry.site, service: entry.service)
      let url = to.flatMap(URL.init(string:))
      return ProtectedMediaLogic.stays(
        message, tabID: tab, site: url.flatMap(FakeHost.site), service: sites.entry(for: url)?.service, isOff: isOff)
    }
    #expect(try stays("https://www.netflix.com/", "https://www.netflix.com/browse"))
    #expect(try stays("https://max.com/", "https://www.hbomax.com/"))
    #expect(try stays("https://open.spotify.com/", "https://accounts.spotify.com/login"))
    #expect(try !stays("https://www.netflix.com/", "https://www.netflix.com/", tab: 2))
    #expect(try !stays("https://www.netflix.com/", "https://example.com/"))
    #expect(try !stays("https://www.netflix.com/", nil))
    #expect(try !stays("https://max.com/", "https://www.hbomax.com/", isOff: true))
    // A page that is no service's, going to another that isn't.
    let attempt = ProtectedMediaMessage(tabID: 1, site: "example.com")
    #expect(ProtectedMediaLogic.stays(attempt, tabID: 1, site: "example.com", service: nil, isOff: false))
    #expect(!ProtectedMediaLogic.stays(attempt, tabID: 1, site: "other.example", service: nil, isOff: false))
  }

  // MARK: A page that tries to play protected media

  /// Each wait asked for, which `end` ends.
  @MainActor
  final class Clock {
    var waits: [Duration] = []
    private var timers: [AsyncStream<Void>.Continuation] = []

    func install(in media: ProtectedMediaModel) {
      media.wait = { [weak self] duration in
        let (elapsed, done) = AsyncStream.makeStream(of: Void.self)
        self?.waits.append(duration)
        self?.timers.append(done)
        for await _ in elapsed { return }
      }
    }

    /// Ends the wait `task` is on, the model's for a tab, once it has started,
    /// and returns once the model has heard of it. A task cancelled meanwhile
    /// ends too.
    func end(_ task: Task<Void, Never>?, sourceLocation: SourceLocation = #_sourceLocation) async {
      guard let task else {
        Issue.record("The model isn't waiting", sourceLocation: sourceLocation)
        return
      }
      for _ in 0..<1000 where timers.isEmpty { await Task.yield() }
      guard !timers.isEmpty else {
        Issue.record("The wait didn't start", sourceLocation: sourceLocation)
        return
      }
      for timer in timers { timer.finish() }
      timers = []
      await task.value
    }
  }

  private let video = URL(string: "https://video.example.com/watch/1")
  private let other = URL(string: "https://other.example/")

  private func attempting(clock: Clock) -> ProtectedMediaModel {
    let media = ProtectedMediaModel(siteOf: FakeHost.site)
    clock.install(in: media)
    media.tabRequestedProtectedMedia(1, url: video, isPlaying: false)
    return media
  }

  /// The message shows 5 seconds after the page asked, and not before; then
  /// not again on the site's pages, however often one asks, until the tab has
  /// been to another site.
  @Test func aFailedAttemptShowsItOnce() async {
    let clock = Clock()
    let media = attempting(clock: clock)
    #expect(media.activeTabShows(video, in: 1) == nil)
    await clock.end(media.waits[1])
    #expect(clock.waits == [.seconds(5)])
    #expect(media.activeTabShows(video, in: 1) == ProtectedMediaMessage(tabID: 1, site: "example.com"))
    #expect(media.activeTabShows(video, in: 1) == nil)
    media.tabChanged(1, url: example)
    media.tabRequestedProtectedMedia(1, url: example, isPlaying: false)
    #expect(media.waits.isEmpty && media.activeTabShows(example, in: 1) == nil)
    media.tabChanged(1, url: other)
    media.tabChanged(1, url: video)
    media.tabRequestedProtectedMedia(1, url: video, isPlaying: false)
    await clock.end(media.waits[1])
    #expect(media.activeTabShows(video, in: 1) != nil)
  }

  /// Something plays, before the request or after it, and what played needn't
  /// go on; the next request has a time of its own. What plays once that's up,
  /// in a tab not selected yet, changes nothing.
  @Test func aPageThatPlaysDidntFail() async {
    let clock = Clock()
    let media = attempting(clock: clock)
    let first = media.waits[1]
    media.tabChanged(1, url: video, isPlaying: true)
    media.tabChanged(1, url: video, isPlaying: false)
    await clock.end(first)
    #expect(media.activeTabShows(video, in: 1) == nil)
    media.tabRequestedProtectedMedia(1, url: video, isPlaying: true)
    #expect(media.attempts.isEmpty)
    media.tabRequestedProtectedMedia(1, url: video, isPlaying: false)
    await clock.end(media.waits[1])
    media.tabChanged(1, url: video, isPlaying: true)
    #expect(media.activeTabShows(video, in: 1) != nil)
  }

  /// Leaving the site ends the wait, and coming back doesn't resume it. So
  /// does going on to a known service's page, which has a message of its own.
  @Test func leavingEndsTheAttempt() async {
    let clock = Clock()
    let media = attempting(clock: clock)
    let first = media.waits[1]
    media.tabChanged(1, url: other)
    media.tabChanged(1, url: video)
    await clock.end(first)
    #expect(media.activeTabShows(video, in: 1) == nil)
    let signIn = URL(string: "https://accounts.spotify.com/")
    media.tabRequestedProtectedMedia(1, url: signIn, isPlaying: false)
    let second = media.waits[1]
    media.tabChanged(1, url: spotify)
    await clock.end(second)
    #expect(media.activeTabShows(spotify, in: 1)?.service == "Spotify")
    #expect(media.activeTabShows(signIn, in: 1) == nil)
  }

  /// A known service's page and a site turned off, before the request or
  /// during its wait, have no attempt; turned on again, the next one counts.
  @Test func aKnownServiceAndASiteTurnedOffHaveNoAttempt() async {
    let clock = Clock()
    let media = attempting(clock: clock)
    media.setOff(true, for: "example.com")
    await clock.end(media.waits[1])
    #expect(media.attempts.isEmpty)
    media.tabRequestedProtectedMedia(1, url: video, isPlaying: false)
    media.tabRequestedProtectedMedia(2, url: netflix, isPlaying: false)
    #expect(media.attempts.isEmpty)
    media.setOff(false, for: "example.com")
    #expect(media.activeTabShows(video, in: 1) == nil)
    media.tabRequestedProtectedMedia(1, url: video, isPlaying: false)
    await clock.end(media.waits[1])
    #expect(media.activeTabShows(video, in: 1) != nil)
  }
}

/// The message in the window: the balloon on the site-controls popover, the
/// notice where no button can show, and what their buttons do.
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct ProtectedMediaWindowTests {
  final class Opener: PageOpener {
    var opened: [String] = []
    func open(_ url: URL, inApp bundleID: String) { opened.append("\(bundleID) \(url.absoluteString)") }
  }

  private let browser: FakeBrowser
  private let controller: BrowserWindowController
  private let opener = Opener()

  init() {
    let defaults = UserDefaults(suiteName: "ClairUITests.ProtectedMediaWindow.\(UUID().uuidString)")!
    let toolbar = ToolbarPreference(defaults: defaults)
    toolbar.isOn = true
    browser = FakeBrowser(host: FakeHost())
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, protectedMedia: ProtectedMediaModel(siteOf: FakeHost.site),
      preferences: SidebarPreferences(defaults: defaults), peekPreference: PeekPreference(defaults: defaults),
      pinsPreferences: PinsPreferences(defaults: defaults), toolbarPreference: toolbar)
    browser.clairWindow = controller
    controller.pageOpener = opener
    controller.browserWindow.orderFront(nil)
    settle()
  }

  private var model: BrowserWindowModel { controller.model }

  private func settle() {
    for _ in 0..<2 {
      runLoopTurn()
      controller.rootViewController.view.layoutSubtreeIfNeeded()
    }
  }

  /// Closes the popover and the window, which lets go of the controller.
  private func close() {
    model.siteControlsPopover = nil
    settle()
    controller.browserWindow.orderOut(nil)
    browser.closeWindow()
  }

  private var message: ProtectedMediaMessage? {
    if case .protectedMedia(let message) = model.siteControlsPopover { message } else { nil }
  }

  private static func find(_ identifier: String, in view: NSView) -> NSView? {
    if view.accessibilityIdentifier() == identifier { return view }
    return view.subviews.lazy.compactMap { find(identifier, in: $0) }.first
  }

  private func balloon(_ anchor: PopoverAnchorView) throws -> ProtectedMediaView {
    try #require(anchor.popover?.contentViewController?.view as? ProtectedMediaView)
  }

  @Test func arrivingShowsTheBalloonFromTheToolbar() throws {
    defer { close() }
    let tab = browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    #expect(message?.tabID == tab.tabID)
    #expect(model.siteControlsPopoverPlace == .pane(0))
    let view = try balloon(controller.toolbar.siteControlsAnchor)
    #expect(view.open.keyEquivalent.isEmpty, "A stray Return opens Safari")
    #expect(view.copy.accessibilityLabel() == "Copy Link")
    #expect(!controller.toolbar.siteControls.ignoresClicks, "The button's click can't open the Site Control Center")
    #expect(model.notice.notice == nil)
  }

  /// The button's click opens the Site Control Center in the balloon's place.
  @Test func theSiteControlCenterTakesItsPlace() {
    defer { close() }
    browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    controller.toolbar.siteControls.onClick()
    settle()
    #expect(model.siteControlsPopover == .controlCenter)
    #expect(controller.toolbar.siteControlsAnchor.popover?.contentViewController is SiteControlCenterViewController)
  }

  /// Esc reaches a popover only while something in it has the keyboard, and
  /// neither did with macOS's keyboard navigation off. That's the default, and
  /// the hosted Macs' setting: with it on, this passed all the same.
  @Test func bothTakeTheKeyboard() throws {
    defer { close() }
    browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    let anchor = controller.toolbar.siteControlsAnchor
    let balloon = try #require(anchor.popover?.contentViewController?.view)
    #expect(balloon.window?.firstResponder === balloon)
    controller.toolbar.siteControls.onClick()
    settle()
    let controlCenter = try #require(anchor.popover?.contentViewController?.view as? SiteControlCenterView)
    #expect(controlCenter.window?.firstResponder === controlCenter)
  }

  @Test func itGoesWithTheTabAndTheSite() {
    defer { close() }
    let other = browser.addTab(title: "Other", url: "https://other.example/")
    let tab = browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    browser.change(tab.with(url: "https://www.netflix.com/browse"))
    settle()
    #expect(message != nil)
    browser.activate(tab: other.tabID)
    settle()
    #expect(model.siteControlsPopover == nil)
    #expect(controller.toolbar.siteControlsAnchor.popover == nil)
    // Back in the tab, which stayed on the service.
    browser.activate(tab: tab.tabID)
    settle()
    #expect(model.siteControlsPopover == nil)
    browser.change(tab.with(url: "https://example.com/"))
    settle()
    browser.change(tab.with(url: "https://www.netflix.com/"))
    settle()
    #expect(message != nil)
    browser.change(tab.with(url: "https://example.com/"))
    settle()
    #expect(model.siteControlsPopover == nil)
  }

  /// Its tab closed, the window showing no tab in its place.
  @Test func itGoesAsTheWindowShowsNoTab() {
    defer { close() }
    browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    #expect(message != nil)
    browser.showNoTab(commandBar: false)
    settle()
    #expect(model.activeTab == nil)
    #expect(model.siteControlsPopover == nil)
  }

  /// Esc and a click outside both ask the popover to close.
  @Test func thePersonClosesIt() {
    defer { close() }
    browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    controller.toolbar.siteControlsAnchor.popover?.performClose(nil)
    #expect(model.siteControlsPopover == nil)
    settle()
    #expect(controller.toolbar.siteControlsAnchor.popover == nil)
  }

  /// The balloon opens as another site's page starts to load, and Chromium
  /// then hides the view that had the keyboard: the popover gives the keyboard
  /// back to that one, and the page that shows had none after Esc.
  @Test func thePageHasTheKeyboardOnceItGoes() async throws {
    defer { close() }
    final class Page: NSView {
      override var acceptsFirstResponder: Bool { true }
    }
    browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    let old = Page()
    controller.pageArea.addSubview(old)
    controller.browserWindow.makeFirstResponder(old)
    let popover = try #require(controller.toolbar.siteControlsAnchor.popover)
    func asks() -> Int { browser.commands.filter { $0 == "focusPage" }.count }
    // A page that still shows keeps it.
    controller.returnKeyboardToPage()
    for _ in 0..<20 { await Task.yield() }
    #expect(asks() == 0)
    old.isHidden = true
    controller.browserWindow.makeFirstResponder(old)
    popover.performClose(nil)
    for _ in 0..<100 where asks() == 0 { await Task.yield() }
    #expect(asks() > 0)
    runLoop(within: 2) { !popover.isShown }
    old.removeFromSuperview()
  }

  /// The engine's call reaches the model, and the end of the wait the window,
  /// with nothing else changing; a tab left meanwhile, whose Space the window
  /// no longer shows, has the message once it's selected.
  @Test func aFailedAttemptShowsTheBalloon() async throws {
    defer { close() }
    let clock = ProtectedMediaLogicTests.Clock()
    clock.install(in: model.protectedMedia)
    let tab = browser.addTab(title: "Video", url: "https://video.example.com/")
    let second = browser.addTab(title: "Second", url: "https://second.example/")
    settle()
    browser.host.requestProtectedMedia(in: second)
    await clock.end(model.protectedMedia.waits[second.tabID])
    settle()
    #expect(message == ProtectedMediaMessage(tabID: second.tabID, site: "second.example"))
    let work = try #require(browser.host.createSpace(named: "Work", icon: nil))
    browser.showSpace(work)
    settle()
    #expect(!model.allTabs.contains { $0.tabID == tab.tabID })
    browser.host.requestProtectedMedia(in: tab)
    await clock.end(model.protectedMedia.waits[tab.tabID])
    settle()
    #expect(message == nil)
    browser.showSpace(FakeHost.homeID)
    browser.activate(tab: tab.tabID)
    settle()
    #expect(message?.tabID == tab.tabID)
    browser.change(tab.with(url: "https://other.example/"))
    settle()
    #expect(model.siteControlsPopover == nil)
  }

  @Test func aBackgroundTabShowsItOnceSelected() {
    defer { close() }
    let first = browser.addTab(title: "First", url: "https://first.example/")
    let tab = browser.addTab(title: "Spotify", url: "https://open.spotify.com/", at: 1, activate: false)
    settle()
    #expect(model.activeTabID == first.tabID && model.siteControlsPopover == nil)
    browser.activate(tab: tab.tabID)
    settle()
    #expect(message?.tabID == tab.tabID)
  }

  /// With the toolbar hidden, it hangs from the sidebar's button, which shows
  /// without the pointer for as long as it's open.
  @Test func theSidebarsButtonHoldsIt() throws {
    defer { close() }
    controller.setToolbarShown(false)
    settle()
    browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    #expect(message != nil && model.siteControlsPopoverPlace == .sidebar)
    let button = try #require(Self.find("clair.siteControls", in: controller.sidebar.view))
    #expect(!button.isHidden)
    model.siteControlsPopover = nil
    settle()
    runLoop(within: 2) { button.isHidden }
    #expect(button.isHidden)
  }

  @Test func aPeeksButtonHoldsIt() throws {
    defer { close() }
    let parent = browser.addTab(title: "Parent", url: "https://parent.example/")
    settle()
    #expect(browser.openPeek(of: parent.tabID, title: "Netflix", url: "https://www.netflix.com/") != nil)
    settle()
    #expect(message != nil && model.siteControlsPopoverPlace == .peek)
    #expect(controller.peekToolbar.siteControlsAnchor.popover?.isShown == true)
  }

  /// No button can show: the toolbar and the sidebar hidden, or the page in
  /// full screen.
  @Test(arguments: ["hidden", "full screen"])
  func withoutAButtonTheNoticeShows(how: String) throws {
    defer { close() }
    if how == "hidden" {
      controller.setToolbarShown(false)
      controller.toggleSidebar()
    } else {
      controller.pageFullscreenDidChange(true)
    }
    settle()
    let tab = browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    #expect(model.siteControlsPopover == nil)
    let notice = try #require(model.notice.notice)
    #expect(notice.text == "Can't play protected media")
    #expect(notice.action?.title == "Open in Safari")
    #expect(notice.stays, "The notice goes before it's answered")
    // The address the page has when it's pressed.
    browser.change(tab.with(url: "https://www.netflix.com/watch/1"))
    settle()
    notice.action?.perform()
    #expect(opener.opened == ["com.apple.Safari https://www.netflix.com/watch/1"])
    #expect(!model.notice.isShown)
  }

  /// Another window turns the site off while the notice shows: it goes, and
  /// no other notice does.
  @Test func turningTheSiteOffHidesItsNotice() {
    defer { close() }
    controller.pageFullscreenDidChange(true)
    browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    #expect(model.notice.isShown)
    model.protectedMedia.setOff(true, for: "disneyplus.com")
    settle()
    #expect(model.notice.isShown)
    model.protectedMedia.setOff(true, for: "netflix.com")
    settle()
    #expect(!model.notice.isShown)
    controller.showZoomLevel(110)
    model.protectedMedia.setOff(true, for: "hulu.com")
    settle()
    #expect(model.notice.isShown)
  }

  /// The notice, which waits to be answered, goes with the page it's about.
  @Test func leavingThePageHidesItsNotice() {
    defer { close() }
    controller.pageFullscreenDidChange(true)
    let first = browser.addTab(title: "First", url: "https://first.example/")
    let tab = browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    #expect(model.notice.isShown)
    browser.change(tab.with(url: "https://www.netflix.com/watch/1"))
    settle()
    #expect(model.notice.isShown, "Another page of the site hid the notice")
    browser.activate(tab: first.tabID)
    settle()
    #expect(!model.notice.isShown)
  }

  @Test func openInSafariOpensThePageAsItIsNow() throws {
    defer { close() }
    let tab = browser.addTab(title: "Netflix", url: "https://www.netflix.com/")
    settle()
    browser.change(tab.with(url: "https://www.netflix.com/watch/1"))
    settle()
    try balloon(controller.toolbar.siteControlsAnchor).open.performClick(nil)
    #expect(opener.opened == ["com.apple.Safari https://www.netflix.com/watch/1"])
    #expect(model.siteControlsPopover == nil)
    #expect(model.activeTab?.url?.absoluteString == "https://www.netflix.com/watch/1")
    // Only a web page opens there.
    browser.change(tab.with(url: "chrome://settings/"))
    settle()
    controller.openInSafari(tab.tabID)
    #expect(opener.opened.count == 1)
  }

  @Test func copyLinkCopiesAsCopyURLDoes() throws {
    defer { close() }
    browser.addTab(title: "Spotify", url: "https://open.spotify.com/track/abc")
    settle()
    let view = try balloon(controller.toolbar.siteControlsAnchor)
    NSPasteboard.general.clearContents()
    view.copy.onClick()
    #expect(NSPasteboard.general.string(forType: .string) == "https://open.spotify.com/track/abc")
    #expect(model.siteControlsPopover == nil)
    #expect(model.notice.notice?.text == "Copied Current URL")
  }

  /// The balloon shows nothing of the model's, so it has no observation
  /// test.
  @Test func theBalloonsLayoutIsSound() throws {
    let controller = ProtectedMediaViewController(tabID: 1, actions: nil) {}
    _ = controller.view
    let size = controller.preferredContentSize
    #expect(size.width == ProtectedMediaView.Metrics.width)
    // The popover's size, which the content's own has to be.
    #expect(controller.view.fittingSize == size)
    expectSoundLayout(of: ProtectedMediaView(), sizes: [size])
    // "Open in Safari" fills the row up to the copy-link button, at its end.
    let view = try #require(controller.view as? ProtectedMediaView)
    view.setFrameSize(size)
    view.layoutSubtreeIfNeeded()
    let open = view.convert(view.open.bounds, from: view.open), copy = view.convert(view.copy.bounds, from: view.copy)
    let padding = ProtectedMediaView.Metrics.padding
    #expect(open.minX == padding && copy.maxX == size.width - padding)
    #expect(copy.size == PopoverButton.Metrics.tile && copy.minX - open.maxX == PopoverButton.Metrics.gap)
  }

  @Test func theNoticesLayoutIsSoundWithItsButton() throws {
    let bubble = NoticeBubbleView(
      notice: Notice(
        text: "Can't play protected media", action: NoticeAction(title: "Open in Safari", identifier: "a") {},
        stays: true, identifier: "b"))
    let size = bubble.fittingSize
    expectSoundLayout(of: bubble, sizes: [size])
    let button = try #require(bubble.actionButton)
    #expect(button.frame.width >= button.intrinsicContentSize.width)
    // The close button after it, as far from the end as from the top.
    let close = bubble.closeButton
    let end = bubble.convert(close.bounds, from: close)
    #expect(end.minX - bubble.convert(button.bounds, from: button).maxX == NoticeBubbleView.Metrics.closeSpacing)
    #expect(size.width - end.maxX == NoticeBubbleView.Metrics.closeTrailing && end.minY == NoticeBubbleView.Metrics.closeTrailing)
    // Another notice, in place, has no button of the last one's.
    bubble.notice = Notice(text: "110%", identifier: "c")
    #expect(bubble.actionButton == nil && button.superview == nil && close.isHidden)
  }
}
