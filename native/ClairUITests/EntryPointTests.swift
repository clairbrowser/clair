// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation
import Testing

@testable import ClairUI

/// How Chromium finds and starts the native layer (`ClairHost.h`).
@MainActor
struct EntryPointTests {
  let bundle = Bundle(for: ClairUIMain.self)

  @Test func principalClassIsTheEntryPoint() throws {
    let principal = try #require(bundle.principalClass as? NSObject.Type)
    #expect(NSStringFromClass(principal) == "ClairUIMain")
    #expect(principal.conforms(to: ClairUIEntryPoint.self))
  }

  @Test func bundleIdentifierIsUnderClairs() {
    #expect(bundle.bundleIdentifier == "com.clairbrowser.clair.ClairUI")
  }

  @Test func startKeepsTheFirstHost() throws {
    let first = FakeHost()
    let second = FakeHost(chromiumVersion: "157.0.0.0")
    // Another test may have started the layer already; either way, a later
    // call keeps the host it has.
    ClairUIMain.start(host: first)
    let kept = try #require(NativeLayer.current).host
    ClairUIMain.start(host: second)
    let layer = try #require(NativeLayer.current)
    #expect(layer.host === kept)
    #expect(layer.host !== second)
  }

  @Test(arguments: [ProfileKind.regular, .incognito, .guest])
  func windowForEveryBrowser(kind: ProfileKind) throws {
    // The window reads its tabs from the running layer's host.
    let layer = NativeLayer.current ?? NativeLayer.start(host: FakeHost())
    let host = try #require(layer.host as? FakeHost)
    let browser = FakeBrowser(host: host, profileKind: kind)
    browser.addTab(title: "Example", url: "https://example.com/")
    let clairWindow = ClairUIMain.window(for: browser)
    let controller = try #require(clairWindow as? BrowserWindowController)
    let window = browser.window

    #expect(controller.browserWindow === window)
    #expect(window.styleMask.contains(.fullSizeContentView))
    #expect(window.titlebarAppearsTransparent)
    #expect(window.titleVisibility == .hidden)
    #expect(window.toolbar == nil)
    #expect(window.appearance?.name == (kind == .incognito ? .darkAqua : nil))
    #expect(controller.model.profileKind == kind)
    #expect(controller.model.tabs.map(\.title) == ["Example"])
    #expect(controller.model.activeTabID == browser.activeTabID)
  }

  /// The engine's English for each text is the same wording
  /// (close-localization-gaps D1), so these are what `clair::EngineText`
  /// falls back to.
  @Test func engineTextInEnglish() {
    #expect(ClairUIMain.text(for: .bookmarkThisPage, name: nil) == "Bookmark This Page…")
    #expect(ClairUIMain.text(for: .editBookmark, name: nil) == "Edit Bookmark…")
    #expect(ClairUIMain.text(for: .firstSpaceName, name: nil) == "Home")
    #expect(
      ClairUIMain.text(for: .pointerHidden, name: nil) == "Your cursor is hidden. Press |esc| to show cursor.")
    #expect(
      ClairUIMain.text(for: .extensionIsMalware, name: "Example")
        == "“Example” contains malware, so Clair turned it off for your safety.")
    #expect(
      ClairUIMain.text(for: .extensionsAreMalware, name: nil)
        == "These extensions contain malware, so Clair turned them off for your safety.")
  }

  @Test func engineTextIgnoresANameItDoesNotTake() {
    #expect(ClairUIMain.text(for: .firstSpaceName, name: "Example") == "Home")
  }

  /// A newer engine may ask for a text this ClairUI doesn't have: the empty
  /// answer makes it use its own English.
  @Test func unknownEngineTextIsEmpty() throws {
    let unknown = try #require(EngineText(rawValue: 9999))
    #expect(ClairUIMain.text(for: unknown, name: nil) == "")
  }

  @Test func layerReachesChromiumOnlyThroughTheHost() {
    let host = FakeHost()
    host.blockers = [.downloadInProgress, .audioPlaying]
    let layer = NativeLayer(host: host)
    #expect(layer.host.silentRelaunchBlockers() == [.downloadInProgress, .audioPlaying])
    layer.host.relaunch()
    #expect(host.relaunchCount == 1)
  }
}
