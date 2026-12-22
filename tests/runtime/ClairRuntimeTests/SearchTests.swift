// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation
import XCTest

/// Google search and its suggestions on a new profile (restore-google-search
/// task 3.2). Both search from Cmd+L, and read the results page's request as
/// the tab's DevTools session sees it sent. The suggestion requests
/// themselves are the browser's, which DevTools doesn't show.
///
/// Nothing here reaches Google: Clair's requests for www.google.com go to
/// run.sh's server (server.py), which answers the suggest request Clair
/// builds for Google with suggestions of its own.
///
/// Runtime tests for the engine: the search engine's URLs, and its
/// suggestions reaching the command bar.
@MainActor
final class SearchTests: NativeWindowTestCase {
  /// The HTTPS port of run.sh's server, as run.sh names it.
  private static let serverTLSPort = 8124

  /// The arguments that send Clair's requests for www.google.com to run.sh's
  /// server: Chromium resolves the host to it, and accepts its certificate
  /// by its public key's hash alone, which run.sh wrote for this run.
  /// Chromium's `--google-base-url` would be simpler, but ungoogled-chromium
  /// removes it.
  private func googleAtTheTestServer() throws -> [String] {
    let hash = try String(contentsOf: Fixture.directory.appending(path: "tls/spki.txt"), encoding: .utf8)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    try require(!hash.isEmpty, "run.sh wrote no hash of the test server's key")
    return [
      "--host-resolver-rules=MAP www.google.com:443 127.0.0.1:\(Self.serverTLSPort)",
      "--ignore-certificate-errors-spki-list=\(hash)",
    ]
  }

  /// Starts on a new profile, with suggestions on as Clair ships them and
  /// Google at the test server, and reports the tab's network requests.
  private func start() async throws -> (Browser, DevToolsSession) {
    let (browser, tab) = try await startWithPage(arguments: try googleAtTheTestServer(), searchSuggestions: true)
    try await tab.send("Network.enable")
    return (browser, tab)
  }

  /// Opens the command bar on the page's address and selects it, so typing
  /// replaces it.
  private func editAddress(_ browser: Browser) throws -> XCUIElement {
    browser.ui.typeKey("l", modifierFlags: .command)
    let field = browser.element("clair.commandBarField")
    try require(field.waitForExistence(timeout: 10), "Cmd+L didn't open the command bar")
    field.typeKey("a", modifierFlags: .command)
    return field
  }

  /// The query of the tab's next request for a Google results page, as sent.
  private func resultsPageQuery(_ tab: DevToolsSession) async throws -> String {
    let request = try await tab.waitForEvent("Network.requestWillBeSent", within: .seconds(60)) {
      $0["type"] as? String == "Document"
        && (($0["request"] as? [String: Any])?["url"] as? String)?.hasPrefix("https://www.google.com/") == true
    }
    let address = try XCTUnwrap((request["request"] as? [String: Any])?["url"] as? String)
    let components = try XCTUnwrap(URLComponents(string: address))
    XCTAssertEqual(components.path, "/search", "The search didn't open Google's results page: \(address)")
    return components.percentEncodedQuery ?? ""
  }

  /// The path and query of each suggestion request the test server has
  /// answered, oldest first.
  private func suggestionRequests() async throws -> [String] {
    let (paths, _) = try await URLSession.shared.data(
      from: try XCTUnwrap(URL(string: "\(fixture.baseURL)/paths?/complete/search")))
    return String(decoding: paths, as: UTF8.self).split(separator: "\n").map(String.init)
  }

  /// Return searches Google with only the query and its encoding (search-engine
  /// spec, "Searching from the command bar").
  func testSearchingOpensGoogle() async throws {
    let (browser, tab) = try await start()
    defer { tab.close() }
    try editAddress(browser).typeText("clair browser\n")
    let query = try await resultsPageQuery(tab)
    XCTAssertEqual(query, "q=clair+browser&ie=UTF-8", "The results page's address has other parameters")
  }

  /// Typing asks the search engine's suggest address for suggestions and
  /// lists what it answers, and choosing one opens Google's results for it
  /// (command-bar spec, "Search engine suggestions"). The answer is the test
  /// server's, for the text Clair sent it, so no other row can read like it.
  /// The requests the server got hold only the client's name and the text
  /// typed so far (search-engine spec, "A captured suggestion request").
  func testTheSearchEnginesSuggestionsAreListedAndSearched() async throws {
    let (browser, tab) = try await start()
    defer { tab.close() }
    let earlier = try await suggestionRequests().count
    try editAddress(browser).typeText("weather")
    let suggestion = "weather suggested by the test server"
    let suggested = browser.ui.descendants(matching: .any).matching(
      NSPredicate(format: "identifier == 'clair.suggestion' AND label BEGINSWITH %@", suggestion)
    ).firstMatch
    try require(
      suggested.waitForExistence(timeout: 30),
      "Typing weather lists no suggestion from the search engine: \(browser.suggestionLabels)")
    // The server keeps every test's requests: this test's come after those.
    let requests = Array(try await suggestionRequests().dropFirst(earlier))
    let address = "/complete/search?client=chrome&q="
    XCTAssertTrue(requests.contains(address + "weather"), "No suggestion request for weather: \(requests)")
    let others = requests.filter { !$0.hasPrefix(address) || !"weather".hasPrefix($0.dropFirst(address.count)) }
    XCTAssertEqual(others, [], "A suggestion request sent more than the client's name and the text typed")
    suggested.click()
    let query = try await resultsPageQuery(tab)
    // The engine writes a space in the query as +.
    let searched = URLComponents(string: "?" + query.replacingOccurrences(of: "+", with: "%20"))?
      .queryItems?.first { $0.name == "q" }?.value
    XCTAssertEqual(searched, suggestion, "Choosing \(suggestion) didn't search for it: \(query)")
  }
}

extension Browser {
  /// The command bar's rows, as VoiceOver reads them.
  fileprivate var suggestionLabels: [String] {
    ui.descendants(matching: .any).matching(identifier: "clair.suggestion").allElementsBoundByIndex.map(\.label)
  }
}
