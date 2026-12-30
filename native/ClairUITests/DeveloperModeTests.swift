// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// Which websites are in developer mode, and View › Developer's item
/// (developer-mode spec).
@MainActor
struct DeveloperModeTests {
  private let defaults = UserDefaults(suiteName: "ClairUITests.DeveloperMode.\(UUID().uuidString)")!

  private func makeModel() -> DeveloperModeModel { .fake(defaults) }

  private func url(_ string: String) -> URL { URL(string: string)! }

  @Test(arguments: [
    ("http://localhost:3000/", true), ("http://app.localhost:8080/", true), ("https://127.0.0.1:5173/", true),
    ("http://192.168.1.20:3000/", false), ("https://example.com/", false),
    // Local, but not a website's page.
    ("ftp://localhost/", false), ("chrome://newtab/", false), ("file:///tmp/a.html", false),
  ])
  func localWebsitesAreOnByDefault(address: String, isOn: Bool) {
    #expect(makeModel().isOn(for: url(address)) == isOn)
  }

  /// By site, on every port, and across launches. The keys are a stored
  /// format.
  @Test func eachSiteKeepsItsOwn() {
    let model = makeModel()
    model.setOn(true, for: url("https://example.com/"))
    model.setOn(false, for: url("http://localhost:3000/"))
    for model in [model, makeModel()] {
      #expect(model.isOn(for: url("https://docs.example.com/a")))
      #expect(!model.isOn(for: url("http://localhost:8080/")))
      #expect(model.isOn(for: url("http://127.0.0.1:8080/")))
      #expect(!model.isOn(for: url("https://other.example/")))
    }
    #expect(defaults.stringArray(forKey: "ClairDeveloperModeSites") == ["example.com"])
    #expect(defaults.stringArray(forKey: "ClairDeveloperModeOffSites") == ["localhost"])
    // Back at its default, a site is in neither list.
    model.setOn(false, for: url("https://example.com/"))
    model.setOn(true, for: url("http://localhost:3000/"))
    #expect(makeModel().sites.isEmpty && makeModel().offSites.isEmpty)
    #expect(model.isOn(for: url("http://localhost:8080/")) && !model.isOn(for: url("https://example.com/")))
  }

  @Test func aPageThatIsntAWebsitesTakesNoSetting() {
    let model = makeModel()
    model.setOn(true, for: url("chrome://settings/"))
    #expect(model.sites.isEmpty && !model.isOn(for: url("chrome://settings/")))
  }

  // MARK: View › Developer

  /// It ends Chromium's Developer menu, found by its tag, and acts on the
  /// active tab's page.
  @Test func theMenusItemTurnsItOnAndOff() throws {
    let main = NSMenu(), view = NSMenu(), developer = NSMenu()
    main.addItem(withTitle: "Présentation", action: nil, keyEquivalent: "").submenu = view
    let submenu = view.addItem(withTitle: "Développeur", action: nil, keyEquivalent: "")
    submenu.tag = 57318
    submenu.submenu = developer
    developer.addItem(withTitle: "Source", action: nil, keyEquivalent: "")
    let target = DeveloperModeMenuTarget()
    let item = try #require(target.install(in: main))
    #expect(target.install(in: main) === item && developer.items.last === item && developer.items.count == 3)
    #expect(item.keyEquivalent == "d" && item.keyEquivalentModifierMask == .control)

    let w = PinWindow(suite: "DeveloperModeTests")
    target.currentModel = { w.model }
    #expect(!target.validateMenuItem(item), "It's on with no tab")
    w.browser.addTab(url: "chrome://newtab/")
    #expect(!target.validateMenuItem(item))
    let page = w.browser.addTab(title: "Page", url: "https://example.com/")
    #expect(target.validateMenuItem(item) && item.title == "Turn On Developer Mode for This Site")
    target.toggleDeveloperMode(item)
    #expect(w.model.isInDeveloperMode(page))
    #expect(target.validateMenuItem(item) && item.title == "Turn Off Developer Mode for This Site")
    target.toggleDeveloperMode(item)
    #expect(!w.model.isInDeveloperMode(page))
    target.currentModel = { nil }
    #expect(!target.validateMenuItem(item))
  }
}

extension DeveloperModeModel {
  /// One of a test's own, with the fake host's sites.
  static func fake(_ defaults: UserDefaults) -> DeveloperModeModel {
    DeveloperModeModel(
      preference: DeveloperModePreference(defaults: defaults), siteOf: FakeHost.site, isLocal: FakeHost.isLocal)
  }
}
