// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import XCTest

/// What makes sites and extensions made for Chrome work in Clair. Runtime tests
/// because the engine does it, and a native messaging host is another process.
@MainActor
final class ChromeCompatibilityTests: NativeWindowTestCase {
  /// One launch for the brand a page reads (app-identity spec, "Engine version
  /// preserved for web and extension compatibility") and for the folders native
  /// messaging hosts are found in (extensions spec).
  func testTheBrandAndNativeMessagingHosts() async throws {
    let extensionPath = Fixture.directory.appending(path: "extensions/native-messaging").path
    let (browser, tab) = try await startWithPage(arguments: ["--load-extension=\(extensionPath)"])
    defer { tab.close() }

    let brands = try await tab.evaluate(
      """
      navigator.userAgentData.getHighEntropyValues(['fullVersionList']).then(({brands, fullVersionList}) =>
        [brands, fullVersionList].map(list =>
          list.filter(({brand}) => !brand.startsWith('Not')).map(({brand, version}) => brand + ' ' + version).sort()))
      """) as? [[String]]
    let full = fixture.chromiumVersion
    let major = try XCTUnwrap(full.split(separator: ".").first)
    XCTAssertEqual(
      brands, [["Chromium \(major)", "Google Chrome \(major)"], ["Chromium \(full)", "Google Chrome \(full)"]],
      "A page doesn't read Chrome's brands at the engine's version")

    // The host is `cat`: a message comes back as it went, its length included.
    let program = browser.workDirectory.appending(path: "host.sh")
    try "#!/bin/sh\nexec /bin/cat\n".write(to: program, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
    // Registered under a name of this test's own, since Chrome's folder is the
    // user's real one.
    let host = "com.clairbrowser.clair.runtime_test"
    func register(in folder: URL, allowing id: String) throws {
      let registration: [String: Any] = [
        "name": host, "description": "Clair's runtime suite", "path": program.path, "type": "stdio",
        "allowed_origins": ["chrome-extension://\(id)/"],
      ]
      try JSONSerialization.data(withJSONObject: registration).write(to: folder.appending(path: "\(host).json"))
    }
    let worker = try await extensionWorker(browser, named: "Clair Test Native Messaging")
    defer { worker.close() }
    let extensionID = try await worker.evaluate("chrome.runtime.id") as? String
    let id = try XCTUnwrap(extensionID)
    let ask = "ask('\(host)', 'hello')"

    let ownFolder = browser.dataDirectory.appending(path: "NativeMessagingHosts")
    try FileManager.default.createDirectory(at: ownFolder, withIntermediateDirectories: true)
    try register(in: ownFolder, allowing: id)
    let fromOwnFolder = try await worker.evaluate(ask) as? String
    XCTAssertEqual(
      fromOwnFolder, "Specified native messaging host not found.", "A host registered in Clair's folder was used")

    // Clair creates it at launch where Chrome's data folder is. macOS 27 lets
    // no other app than Chrome create that one.
    let chromeFolder = FileManager.default.homeDirectoryForCurrentUser.appending(
      path: "Library/Application Support/Google/Chrome/NativeMessagingHosts")
    guard FileManager.default.fileExists(atPath: chromeFolder.path) else {
      try require(
        !FileManager.default.fileExists(atPath: chromeFolder.deletingLastPathComponent().path),
        "Clair didn't create the native messaging folder in Chrome's data folder")
      throw XCTSkip("This Mac has no Chrome data folder, so no host can be registered there")
    }
    defer { try? FileManager.default.removeItem(at: chromeFolder.appending(path: "\(host).json")) }
    try register(in: chromeFolder, allowing: id)
    let answer = try await worker.evaluate(ask) as? String
    XCTAssertEqual(answer, "hello", "A host registered for Chrome didn't answer")

    try register(in: chromeFolder, allowing: String(repeating: "a", count: 32))
    let forbidden = try await worker.evaluate(ask) as? String
    XCTAssertEqual(
      forbidden, "Access to the specified native messaging host is forbidden.",
      "A host answered an extension its registration doesn't allow")
  }
}
