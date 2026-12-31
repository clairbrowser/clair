// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Foundation
import XCTest

/// What tests/runtime/run.sh prepared: `CLAIR_RUNTIME_DIR` holds Clair.app and
/// config.json.
struct Fixture: Decodable {
  let version: String
  let build: String
  let updateVersion: String
  let updateBuild: String
  let chromiumVersion: String
  let ungoogledVersion: String
  let baseURL: String

  static let directory: URL = {
    guard let path = ProcessInfo.processInfo.environment["CLAIR_RUNTIME_DIR"] else {
      fatalError("CLAIR_RUNTIME_DIR isn't set; run tests/runtime/run.sh")
    }
    return URL(fileURLWithPath: path)
  }()

  static func load() throws -> Fixture {
    let data = try Data(contentsOf: directory.appending(path: "config.json"))
    return try JSONDecoder().decode(Fixture.self, from: data)
  }
}

@MainActor
enum Harness {
  static let bundleID = "com.clairbrowser.clair"

  /// Runs a tool to the end and returns its status and output, with what it
  /// writes to standard error. Without `mergingErrors`, for a caller that reads
  /// the output line by line, that goes to the test's log instead: a system
  /// library may log there too, as SQLite does on the hosted runner.
  @discardableResult
  static func run(
    _ tool: String, _ arguments: [String], mergingErrors: Bool = true
  ) throws -> (status: Int32, output: String) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = arguments
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = mergingErrors ? pipe : FileHandle.standardError
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: data, as: UTF8.self))
  }

  /// Waits for a condition, checking every tenth of a second. Returns whether it held.
  static func wait(
    for seconds: TimeInterval, until condition: () async throws -> Bool
  ) async -> Bool {
    let deadline = Date.now.addingTimeInterval(seconds)
    while Date.now < deadline {
      if (try? await condition()) == true {
        return true
      }
      try? await Task.sleep(for: .milliseconds(100))
    }
    return (try? await condition()) == true
  }

  /// Turns "When opening Clair, restore windows from previous session" on or
  /// off, as Settings › Advanced does. Clair reads it at launch.
  static func setRestoreWindows(_ on: Bool) throws {
    let result = try run("/usr/bin/defaults", ["write", bundleID, "ClairRestoreWindows", "-bool", on ? "YES" : "NO"])
    try require(result.status == 0, "Couldn't set ClairRestoreWindows: \(result.output)")
  }

  /// Shows the toolbar above the page or keeps the browser controls in the
  /// sidebar, as Settings › General does. On when unset; written before
  /// launch, as the restore setting is.
  static func setShowsToolbar(_ on: Bool) throws {
    let result = try run("/usr/bin/defaults", ["write", bundleID, "ClairShowsToolbar", "-bool", on ? "YES" : "NO"])
    try require(result.status == 0, "Couldn't set ClairShowsToolbar: \(result.output)")
  }

  /// Turns developer mode off for the pages this suite serves, which come from
  /// this Mac and so have it on by default: a test sees the toolbar and rows of
  /// any website's page. With `on`, for a test of the mode, the default stays.
  /// Written before launch, as the restore setting is.
  static func setDeveloperMode(_ on: Bool) throws {
    let sites = on ? [] : ["127.0.0.1", "localhost"]
    let result = try run("/usr/bin/defaults", ["write", bundleID, "ClairDeveloperModeOffSites", "-array"] + sites)
    try require(result.status == 0, "Couldn't set ClairDeveloperModeOffSites: \(result.output)")
  }

  /// Runs Clair in `language` with the region of `locale`, whatever the
  /// machine's: English and the United States unless a test says otherwise, so
  /// tests can name controls by their English text.
  /// They're Clair's preferences, written before each launch, not launch
  /// arguments: Chromium would open `-AppleLanguages (en)`'s `(en)` as a tab.
  /// reset() deletes them with the rest.
  static func setLanguage(_ language: String, locale: String) throws {
    for arguments in [["AppleLanguages", "-array", language], ["AppleLocale", "-string", locale]] {
      let result = try run("/usr/bin/defaults", ["write", bundleID] + arguments)
      try require(result.status == 0, "Couldn't set \(arguments[0]): \(result.output)")
    }
  }

  /// Makes every string catalog lookup read twice ("Home Home"), so a test can
  /// tell text that came from ClairUI's catalog from text that didn't. A
  /// preference of Clair's, written before launch; reset() deletes it with
  /// the rest.
  static func setDoubledStrings() throws {
    let result = try run("/usr/bin/defaults", ["write", bundleID, "NSDoubleLocalizedStrings", "-bool", "YES"])
    try require(result.status == 0, "Couldn't set NSDoubleLocalizedStrings: \(result.output)")
  }

  /// Clears what an earlier test left behind: running copies of Clair and
  /// Autoupdate, Sparkle's state, and Clair's data. run.sh refuses to run
  /// anywhere this could reach someone's real data.
  static func reset() throws {
    // Named steps, so a slow set-up or tear-down says in the log what it
    // waited for.
    try XCTContext.runActivity(named: "End Clair and its updaters") { _ in
      for name in ["Clair", "Autoupdate", "Updater"] {
        try run("/usr/bin/pkill", ["-9", "-x", name])
      }
    }
    try XCTContext.runActivity(named: "Delete Clair's preferences") { _ in
      _ = try run("/usr/bin/defaults", ["delete", bundleID])
    }
    XCTContext.runActivity(named: "Delete Clair's data") { _ in
      let home = FileManager.default.homeDirectoryForCurrentUser
      for path in [
        "Library/Application Support/Clair",
        "Library/Caches/Clair",
        "Library/Caches/\(bundleID)",
        "Library/HTTPStorages/\(bundleID)",
        "Library/Preferences/\(bundleID).plist",
      ] {
        try? FileManager.default.removeItem(at: home.appending(path: path))
      }
    }
    try XCTContext.runActivity(named: "Delete Clair's keychain item") { _ in
      _ = try run("/usr/bin/security", ["delete-generic-password", "-s", "Clair Safe Storage"])
    }
  }
}

@MainActor
extension XCUIElement {
  /// Whether the element exists within `timeout`: looked for at once, and
  /// then every tenth of a second. XCTest's `waitForExistence(timeout:)` makes
  /// its first check a second in, even for an element that's already there,
  /// and later ones a second apart.
  func appears(within timeout: TimeInterval) -> Bool {
    poll(for: timeout) { exists }
  }

  /// Whether the element exists and has the keyboard within `timeout`. Wait
  /// for this before typing into a field that has just appeared: some take the
  /// keyboard a turn after they're added, and what's typed before then is lost
  /// or fails the test.
  func takesKeyboard(within timeout: TimeInterval) -> Bool {
    poll(for: timeout) { exists && value(forKey: "hasKeyboardFocus") as? Bool == true }
  }

  /// Whether the element is gone within `timeout`, looked for as `appears` does.
  func disappears(within timeout: TimeInterval) -> Bool {
    poll(for: timeout) { !exists }
  }

  /// Pastes `text`, for a long one such as an address: `typeText` sends a key
  /// at a time, 2 to 3 s for an address. The element, or what has the keyboard
  /// in it, must take Cmd+V.
  func paste(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
    typeKey("v", modifierFlags: .command)
  }

  private func poll(for timeout: TimeInterval, until condition: () -> Bool) -> Bool {
    let deadline = Date.now.addingTimeInterval(timeout)
    while !condition() {
      guard Date.now < deadline else { return false }
      RunLoop.current.run(until: Date.now.addingTimeInterval(0.1))
    }
    return true
  }
}

/// A failed step that later ones depend on. It throws rather than stopping the
/// test with `continueAfterFailure = false`, which hangs an async test: XCTest
/// raises an exception through the continuation, and the test then sits until
/// its time allowance runs out.
func require(_ condition: Bool, _ message: String) throws {
  if !condition {
    throw HarnessError(message)
  }
}

/// A private copy of the package, started by path, so an update can replace it
/// and a test can't affect the next one.
///
/// XCUITest sees the app only when it launched it through this URL. On the
/// hosted runner, a handle by bundle identifier reports a copy in a temporary
/// directory as not running, or stops the test. `ui` therefore doesn't follow a
/// relaunch, so what comes after one is checked over DevTools.
@MainActor
final class Browser {
  let workDirectory: URL
  let userDataDirectory: URL?
  let appPath: URL
  let ui: XCUIApplication

  /// With `defaultDataDirectory`, Clair runs with its real data directory and
  /// keychain. Otherwise it gets a throwaway directory and a mock keychain.
  init(defaultDataDirectory: Bool = false) throws {
    workDirectory = FileManager.default.temporaryDirectory.appending(
      path: "clair-runtime-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: workDirectory, withIntermediateDirectories: true)
    appPath = workDirectory.appending(path: "Clair.app")
    // A clone on APFS, so it's instant.
    try FileManager.default.copyItem(at: Fixture.directory.appending(path: "Clair.app"), to: appPath)
    userDataDirectory = defaultDataDirectory ? nil : workDirectory.appending(path: "data")
    ui = XCUIApplication(url: appPath)
  }

  /// The directory Clair writes DevToolsActivePort into.
  var dataDirectory: URL {
    userDataDirectory
      ?? FileManager.default.homeDirectoryForCurrentUser.appending(
        path: "Library/Application Support/Clair")
  }

  /// The arguments every launch passes: DevTools on, logging to a fresh
  /// file, no downloads of filter lists unless there's a `listServer` to get
  /// them from, and the throwaway data directory, if any. With `allowsFirstRun`,
  /// it leaves out `--no-first-run`, so a data folder without Chromium's
  /// `First Run` file gets a real first run, and one with it doesn't, unlike
  /// with `--force-first-run`.
  func launchArguments(allowsFirstRun: Bool = false, listServer: String? = nil) throws -> [String] {
    // run.sh uploads these logs when the suite fails.
    let logs = Fixture.directory.appending(path: "logs")
    try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
    var launchArguments = allowsFirstRun ? [] : ["--no-first-run"]
    launchArguments += [
      "--no-default-browser-check", "--remote-debugging-port=0",
      "--autoplay-policy=no-user-gesture-required", "--enable-logging",
      "--log-file=\(logs.appending(path: "clair-\(UUID().uuidString).log").path)",
      listServer.map { "--clair-content-blocking-list-server=\($0)" }
        ?? "--clair-content-blocking-no-list-updates",
    ]
    if let userDataDirectory {
      launchArguments += ["--user-data-dir=\(userDataDirectory.path)", "--use-mock-keychain"]
    }
    return launchArguments
  }

  /// The default profile's preferences file.
  var preferencesFile: URL { dataDirectory.appending(path: "Default/Preferences") }

  /// Starts Clair and waits until it answers over DevTools. Unless
  /// `searchSuggestions` is set, a profile Clair hasn't created yet starts
  /// with search suggestions off, so the command bar's rows don't depend on
  /// Google. Unless `waitsForPage` is false, it also waits for a page, which
  /// a launch that shows onboarding has none of. `allowsFirstRun` and
  /// `listServer` are launchArguments', `language` and `locale` are
  /// setLanguage's, and `developerMode` is setDeveloperMode's.
  func start(
    feed: String? = nil, idleSeconds: Int = 3600, arguments: [String] = [],
    searchSuggestions: Bool = false, environment: [String: String] = [:], waitsForPage: Bool = true,
    allowsFirstRun: Bool = false, listServer: String? = nil, language: String = "en", locale: String = "en_US",
    developerMode: Bool = false
  ) async throws {
    if !searchSuggestions, !FileManager.default.fileExists(atPath: preferencesFile.path) {
      try FileManager.default.createDirectory(
        at: preferencesFile.deletingLastPathComponent(), withIntermediateDirectories: true)
      let preferences = ["search": ["suggest_enabled": false]]
      try JSONSerialization.data(withJSONObject: preferences).write(to: preferencesFile)
    }
    try Harness.setLanguage(language, locale: locale)
    try Harness.setDeveloperMode(developerMode)
    ui.launchArguments = try launchArguments(allowsFirstRun: allowsFirstRun, listServer: listServer) + arguments
    ui.launchEnvironment["CLAIR_TEST_UPDATE_IDLE_SECONDS"] = String(idleSeconds)
    // run.sh turns on Clair's layout check, and fails the run when Clair logs
    // a layout fault.
    if let check = ProcessInfo.processInfo.environment["CLAIR_LAYOUT_CHECK"] {
      ui.launchEnvironment["CLAIR_LAYOUT_CHECK"] = check
    }
    if let feed {
      ui.launchEnvironment["CLAIR_TEST_FEED_URL"] = feed
    }
    for (name, value) in environment {
      ui.launchEnvironment[name] = value
    }
    ui.launch()
    let answered = await Harness.wait(for: 120) {
      _ = try await self.devToolsPort()
      guard waitsForPage else { return true }
      return try await !self.pageTargets().isEmpty
    }
    try require(answered, "Clair didn't answer over DevTools within two minutes")
  }

  /// Quits the way the user would, and returns once the process has ended.
  /// By then Clair has written its logs, the session and Local State: the
  /// quit ends every profile's session service first, which saves the
  /// commands its 2.5 s timer hadn't yet (`chrome::ExitIgnoreUnloadHandlers`,
  /// `SessionService::~SessionService`), and the browser process commits its
  /// preferences as it goes. So nothing sleeps before a quit to let them be
  /// written. What a test does wait for is its own last step: a key or a
  /// click XCUITest sent reaches Clair after this command may, so wait until
  /// the window shows what it did.
  func quit() async throws {
    let browser = try await browserSession()
    defer { browser.close() }
    _ = try? await browser.send("Browser.close")
    let finished = await Harness.wait(for: 60) { try self.runningProcessID() == nil }
    try require(finished, "Clair didn't quit")
  }

  func cleanUp() {
    // Harness.reset() ends whatever is still running, including after a relaunch.
    XCTContext.runActivity(named: "Delete the private copy") { _ in
      try? FileManager.default.removeItem(at: workDirectory)
    }
  }

  /// The installed package's version, as Sparkle would have left it.
  var installedVersion: String? {
    let plist = NSDictionary(contentsOf: appPath.appending(path: "Contents/Info.plist"))
    return plist?["CFBundleShortVersionString"] as? String
  }

  /// What sits beside the private Clair.app, hidden files included: Clair's
  /// data directory, and anything else a test or an update put there.
  func itemsBesideApp() throws -> Set<String> {
    let names = try FileManager.default.contentsOfDirectory(atPath: workDirectory.path)
    return Set(names).subtracting([appPath.lastPathComponent])
  }

  /// The ID of the running Clair process, wherever it was started from.
  func runningProcessID() throws -> Int32? {
    let result = try Harness.run("/usr/bin/pgrep", ["-x", "Clair"])
    return result.output.split(separator: "\n").first.flatMap { Int32($0) }
  }

  // MARK: - DevTools

  func devToolsPort() async throws -> Int {
    let file = dataDirectory.appending(path: "DevToolsActivePort")
    let contents = try String(contentsOf: file, encoding: .utf8)
    guard let line = contents.split(separator: "\n").first, let port = Int(line) else {
      throw HarnessError("No port in \(file.path)")
    }
    return port
  }

  struct Target: Decodable {
    let id: String
    let type: String
    let url: String
    let webSocketDebuggerUrl: String?
  }

  /// The open tabs, apart from DevTools' own targets.
  func pageTargets() async throws -> [Target] {
    let port = try await devToolsPort()
    let url = URL(string: "http://127.0.0.1:\(port)/json/list")!
    let (data, _) = try await URLSession.shared.data(from: url)
    return try JSONDecoder().decode([Target].self, from: data).filter { $0.type == "page" }
  }

  /// Opens a new tab, or a new window, at a URL and returns a session on it.
  func open(_ url: String, newWindow: Bool = false) async throws -> DevToolsSession {
    let browser = try await browserSession()
    defer { browser.close() }
    let result = try await browser.send(
      "Target.createTarget", ["url": "about:blank", "newWindow": newWindow])
    guard let targetID = result["targetId"] as? String else {
      throw HarnessError("Target.createTarget returned no targetId")
    }
    let page = try await session(onTarget: targetID)
    if url != "about:blank" {
      try await page.navigate(to: url)
    }
    return page
  }

  func session(onTarget id: String) async throws -> DevToolsSession {
    let port = try await devToolsPort()
    return try DevToolsSession(url: URL(string: "ws://127.0.0.1:\(port)/devtools/page/\(id)")!)
  }

  func browserSession() async throws -> DevToolsSession {
    let port = try await devToolsPort()
    let url = URL(string: "http://127.0.0.1:\(port)/json/version")!
    let (data, _) = try await URLSession.shared.data(from: url)
    let version = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    guard let socket = (version?["webSocketDebuggerUrl"] as? String).flatMap(URL.init(string:)) else {
      throw HarnessError("/json/version has no webSocketDebuggerUrl")
    }
    return try DevToolsSession(url: socket)
  }

  /// The number of distinct browser windows with a tab open.
  func windowCount() async throws -> Int {
    let browser = try await browserSession()
    defer { browser.close() }
    var windows = Set<Int>()
    for target in try await pageTargets() {
      let result = try await browser.send("Browser.getWindowForTarget", ["targetId": target.id])
      if let window = result["windowId"] as? Int {
        windows.insert(window)
      }
    }
    return windows.count
  }

  // MARK: - The Clair menu

  func clairMenuItem(titled title: String) -> XCUIElement {
    ui.menuBars.menuItems.matching(NSPredicate(format: "title == %@", title)).firstMatch
  }

  /// The update item. Its accessibility name includes the badge while an update
  /// is waiting, so this matches on how the title begins.
  func updateItem(titled prefix: String) -> XCUIElement {
    ui.menuBars.menuItems.matching(NSPredicate(format: "title BEGINSWITH %@", prefix)).firstMatch
  }

  /// Clicks `item` in a menu that's open, at its place on the screen. Its own
  /// `click()` hovers over it first and then waits a second for the menu, 1.7 s
  /// in all, and so does a click by a place in the item. An item that opens a
  /// submenu takes `hover()`.
  func choose(_ item: XCUIElement) throws {
    try require(item.appears(within: 5), "No open menu has the item to choose")
    let frame = item.frame
    let menuBar = ui.menuBars.firstMatch
    let origin = menuBar.frame.origin
    menuBar.coordinate(withNormalizedOffset: .zero)
      .withOffset(CGVector(dx: frame.midX - origin.x, dy: frame.midY - origin.y)).click()
  }

  func chooseUpdateItem(titled prefix: String) throws {
    ui.activate()
    let clair = ui.menuBars.menuBarItems["Clair"]
    try require(clair.appears(within: 30), "There's no Clair menu")
    clair.click()
    let item = updateItem(titled: prefix)
    try require(item.appears(within: 10), "The Clair menu has no \(prefix) item")
    item.click()
  }

  /// Whether the update item reads this way, without opening the menu or
  /// causing any input that would restart the idle clock.
  func updateItemExists(titled prefix: String, within seconds: TimeInterval) -> Bool {
    updateItem(titled: prefix).appears(within: seconds)
  }

  /// Requires the update alert with this title to show.
  func requireAlert(titled title: String, within seconds: TimeInterval = 60) throws {
    try require(ui.staticTexts[title].appears(within: seconds), "No \"\(title)\" alert")
  }

  func clickAlertButton(_ title: String) throws {
    let button = ui.buttons[title]
    try require(button.appears(within: 10), "The alert has no \(title) button")
    button.click()
  }
}

// MARK: - Bookmarks

/// A bookmark or folder to write into a profile's Bookmarks file, or one read
/// back from it.
struct BookmarkNode: Equatable {
  var title: String
  /// A bookmark's URL, or nil for a folder.
  var url: String?
  var children: [BookmarkNode] = []

  static func folder(_ title: String, _ children: [BookmarkNode]) -> BookmarkNode {
    BookmarkNode(title: title, url: nil, children: children)
  }
}

extension Browser {
  /// The default profile's Bookmarks file.
  var bookmarksFile: URL { dataDirectory.appending(path: "Default/Bookmarks") }

  /// Writes the default profile's Bookmarks file before Clair starts, with
  /// `bar` in the Bookmarks Bar and `other` in Other Bookmarks. Chromium reads
  /// it without a checksum.
  func writeBookmarks(bar: [BookmarkNode] = [], other: [BookmarkNode] = []) throws {
    var nextID = 4
    func encode(_ node: BookmarkNode) -> [String: Any] {
      defer { nextID += 1 }
      var object: [String: Any] = [
        "id": String(nextID), "name": node.title, "date_added": "13300000000000000",
        "date_modified": "0", "type": node.url == nil ? "folder" : "url",
      ]
      if let url = node.url {
        object["url"] = url
      } else {
        object["children"] = node.children.map(encode)
      }
      return object
    }
    func root(_ id: String, _ name: String, _ children: [BookmarkNode]) -> [String: Any] {
      [
        "id": id, "name": name, "type": "folder", "date_added": "13300000000000000", "date_modified": "0",
        "children": children.map(encode),
      ]
    }
    let file: [String: Any] = [
      "version": 1,
      "roots": [
        "bookmark_bar": root("1", "Bookmarks bar", bar),
        "other": root("2", "Other bookmarks", other),
        "synced": root("3", "Mobile bookmarks", []),
      ],
    ]
    try FileManager.default.createDirectory(
      at: bookmarksFile.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONSerialization.data(withJSONObject: file, options: [.prettyPrinted]).write(to: bookmarksFile)
  }

  /// The Bookmarks Bar's and Other Bookmarks' contents as Chromium last saved
  /// them, a couple of seconds after a change; empty before the first save.
  func savedBookmarks() throws -> (bar: [BookmarkNode], other: [BookmarkNode]) {
    guard let data = try? Data(contentsOf: bookmarksFile),
      let file = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let roots = file["roots"] as? [String: Any]
    else { return ([], []) }
    func decode(_ object: Any) -> BookmarkNode? {
      guard let object = object as? [String: Any], let title = object["name"] as? String else { return nil }
      let children = (object["children"] as? [Any] ?? []).compactMap(decode)
      return BookmarkNode(title: title, url: object["url"] as? String, children: children)
    }
    return (
      decode(roots["bookmark_bar"] as Any)?.children ?? [],
      decode(roots["other"] as Any)?.children ?? []
    )
  }

  /// Waits until the saved bookmarks satisfy `condition`.
  func waitForSavedBookmarks(
    _ seconds: TimeInterval = 15, _ condition: @escaping (_ bar: [BookmarkNode], _ other: [BookmarkNode]) -> Bool
  ) async -> Bool {
    await Harness.wait(for: seconds) {
      let saved = try self.savedBookmarks()
      return condition(saved.bar, saved.other)
    }
  }
}

struct HarnessError: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) {
    self.description = description
  }
}

/// A Chrome DevTools Protocol connection to one target.
@MainActor
final class DevToolsSession {
  private let task: URLSessionWebSocketTask
  private var lastID = 0
  private static let replyAllowance = Duration.seconds(30)

  init(url: URL) throws {
    task = URLSession.shared.webSocketTask(with: url)
    task.maximumMessageSize = 64 * 1024 * 1024
    task.resume()
  }

  func close() {
    task.cancel(with: .normalClosure, reason: nil)
  }

  /// Sends a command and waits for its reply. A target that dies, such as a tab
  /// whose renderer crashed, never replies, so the wait is limited: this cancels
  /// the connection, and every later command on it fails at once.
  @discardableResult
  func send(_ method: String, _ parameters: [String: Any] = [:]) async throws -> [String: Any] {
    lastID += 1
    let id = lastID
    let message: [String: Any] = ["id": id, "method": method, "params": parameters]
    let data = try JSONSerialization.data(withJSONObject: message)
    let task = task
    let watchdog = Task {
      try await Task.sleep(for: Self.replyAllowance)
      task.cancel(with: .goingAway, reason: nil)
    }
    defer { watchdog.cancel() }
    do {
      try await task.send(.string(String(decoding: data, as: UTF8.self)))
      while true {
        guard let object = try await receiveMessage(), object["id"] as? Int == id else {
          continue
        }
        if let error = object["error"] as? [String: Any] {
          throw HarnessError("\(method) failed: \(error)")
        }
        return object["result"] as? [String: Any] ?? [:]
      }
    } catch is URLError, is CancellationError {
      throw HarnessError("\(method) got no reply within \(Self.replyAllowance)")
    }
  }

  /// Waits for the next `method` event whose parameters satisfy `condition`,
  /// and returns them. It reads the events that arrived since the last
  /// command, in order, so enable their domain first and send no command
  /// while they're expected: a command's wait skips them. Past `allowance`,
  /// it cancels the connection, as a command's wait does.
  func waitForEvent(
    _ method: String, within allowance: Duration = .seconds(30),
    where condition: ([String: Any]) -> Bool = { _ in true }
  ) async throws -> [String: Any] {
    let task = task
    let watchdog = Task {
      try await Task.sleep(for: allowance)
      task.cancel(with: .goingAway, reason: nil)
    }
    defer { watchdog.cancel() }
    do {
      while true {
        guard let object = try await receiveMessage(), object["method"] as? String == method,
          let parameters = object["params"] as? [String: Any], condition(parameters)
        else {
          continue
        }
        return parameters
      }
    } catch is URLError, is CancellationError {
      throw HarnessError("No matching \(method) event within \(allowance)")
    }
  }

  /// The next message, decoded, or nil for one that isn't a JSON object.
  private func receiveMessage() async throws -> [String: Any]? {
    let text: Data
    switch try await task.receive() {
    case .string(let string): text = Data(string.utf8)
    case .data(let data): text = data
    @unknown default: return nil
    }
    return try JSONSerialization.jsonObject(with: text) as? [String: Any]
  }

  /// Navigates and waits until the document has loaded. The wait's evaluations
  /// are user gestures in the loading page, unless `asUser` is false.
  func navigate(to url: String, asUser: Bool = true) async throws {
    let result = try await send("Page.navigate", ["url": url])
    if let error = result["errorText"] as? String {
      throw HarnessError("Navigating to \(url) failed: \(error)")
    }
    let loaded = await Harness.wait(for: 60) {
      try await self.evaluate("document.readyState", asUser: asUser) as? String == "complete"
    }
    if !loaded {
      throw HarnessError("\(url) didn't finish loading")
    }
  }

  /// Evaluates an expression as a user gesture, unless `asUser` is false, and
  /// returns its value. A gesture activates the page as a click does, for 5
  /// seconds.
  func evaluate(_ expression: String, asUser: Bool = true) async throws -> Any? {
    let result = try await send(
      "Runtime.evaluate",
      [
        "expression": expression, "returnByValue": true, "awaitPromise": true,
        "userGesture": asUser,
      ])
    if let exception = result["exceptionDetails"] {
      throw HarnessError("\(expression) threw: \(exception)")
    }
    return (result["result"] as? [String: Any])?["value"]
  }
}
