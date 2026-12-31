// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import SwiftUI
import Testing

@testable import ClairUI

/// Onboarding's model, its button rows, the welcome round and what it holds
/// back.
@MainActor
struct OnboardingTests {
  let host = FakeHost()
  let apps = FakeAppWatcher()
  let fixture: ImportFixture
  let defaults: UserDefaults = {
    let name = "ClairUITests.Onboarding.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
  }()

  init() throws {
    fixture = try ImportFixture()
  }

  private func model() -> OnboardingModel {
    let host = host
    let apps = apps
    let environment = fixture.environment()
    return OnboardingModel(
      host: host, contentBlocking: ContentBlockingModel(host: host, regional: ["polish"]), toolbar: ToolbarPreference(defaults: defaults)
    ) {
      ImportFlow(host: host, environment: environment, apps: apps)
    }
  }

  private func buttons(_ model: OnboardingModel) -> OnboardingButtons {
    OnboardingButtons.of(model, step: model.flow.map { ImportStepContent.current(of: $0) { _ in } })
  }

  private func titles(_ items: [OnboardingButtons.Item]) -> [String] {
    items.map(\.button.title)
  }

  /// To an Arc import's extensions step.
  private func toExtensions(_ flow: ImportFlow) {
    flow.selectedIndex = 1
    flow.continueToDetails()
    flow.proceed()
  }

  // MARK: The model

  @Test func nextShowsTheImportWithANewFlow() {
    defer { fixture.remove() }
    let model = model()
    #expect(model.screen.name == "welcome")
    model.next()
    #expect(model.screen.name == "import")
    let flow = try! #require(model.flow)
    #expect(flow.step == .choose)
    // Next again makes no second flow.
    model.next()
    #expect(model.flow === flow)
  }

  @Test func skipOnEachStepBeforeTheImportShowsThePrivacyScreen() {
    defer { fixture.remove() }
    for steps in 0..<3 {
      let model = model()
      model.next()
      let flow = try! #require(model.flow)
      if steps >= 1 {
        flow.selectedIndex = 1
        flow.continueToDetails()
        #expect(flow.step == .details)
      }
      if steps == 2 {
        flow.proceed()
        #expect(flow.step == .extensions)
      }
      #expect(host.enabledBlockListIDs.isEmpty)
      model.skip()
      // The language's regional list turns on as the screen shows.
      #expect(host.enabledBlockListIDs == ["polish"])
      host.setEnabledBlockListIDs([], asDefaults: true)
      #expect(model.screen.name == "privacy")
      #expect(host.importPlans.isEmpty)
    }
  }

  @Test func noScreenGoesBackToAnEarlierOne() async {
    defer { fixture.remove() }
    let model = model()
    // The welcome screen has nothing to skip or continue.
    model.skip()
    model.continueAfterImport()
    model.continueAfterPrivacy()
    model.getStarted()
    #expect(model.screen.name == "welcome")
    model.next()
    // The import's own Back stays within the import.
    let flow = try! #require(model.flow)
    flow.selectedIndex = 1
    flow.continueToDetails()
    flow.back()
    #expect(model.screen.name == "import")
    #expect(flow.step == .choose)
    model.continueAfterPrivacy()
    #expect(model.screen.name == "import")
    model.skip()
    // The privacy screen, then the location bar screen: nothing goes back, and
    // only the last one finishes.
    model.next()
    model.skip()
    model.continueAfterImport()
    model.getStarted()
    #expect(model.screen.name == "privacy")
    model.continueAfterPrivacy()
    model.next()
    model.skip()
    model.continueAfterImport()
    model.continueAfterPrivacy()
    #expect(model.screen.name == "locationBar")
    #expect(host.finishOnboardingCount == 0)
  }

  @Test func noSkipWhileTheImportRunsOrOnItsSummary() async throws {
    defer { fixture.remove() }
    host.importsAtOnce = false
    let model = model()
    model.next()
    let flow = try! #require(model.flow)
    toExtensions(flow)
    flow.startImport()
    try await host.waitForImport()
    #expect(flow.step == .importing)
    model.skip()
    #expect(model.screen.name == "import")
    host.finishImport()
    await flow.importTask?.value
    #expect(flow.step == .summary)
    model.skip()
    #expect(model.screen.name == "import")
  }

  @Test func aFailedImportContinuesToThePrivacyScreen() async {
    defer { fixture.remove() }
    host.importSummary = ImportSummary(skipped: [ImportSkip(reason: .importFailed, name: "Arc")])
    let model = model()
    model.next()
    let flow = try! #require(model.flow)
    toExtensions(flow)
    flow.startImport()
    await flow.importTask?.value
    #expect(flow.title == "Import Failed")
    #expect(titles(buttons(model).trailing) == ["Continue"])
    model.continueAfterImport()
    #expect(model.screen.name == "privacy")
  }

  @Test func getStartedFinishesOnboardingOnce() {
    defer { fixture.remove() }
    let model = model()
    var closed = 0
    model.onFinish = { closed += 1 }
    model.next()
    model.skip()
    model.continueAfterPrivacy()
    model.getStarted()
    model.getStarted()
    #expect(host.finishOnboardingCount == 1)
    #expect(closed == 1)
    #expect(model.isFinished)
  }

  // MARK: The button rows

  @Test func eachImportStepHasSkipBackWhereTheDialogHasItAndTheDialogsButton() async throws {
    defer { fixture.remove() }
    host.importsAtOnce = false
    let model = model()
    model.next()
    let flow = try! #require(model.flow)
    var steps: [ImportFlow.Step] = []
    func check() {
      let dialog = ImportDialog.page(for: flow) { _ in }
      let row = buttons(model)
      #expect(titles(row.leading) == ["Skip"])
      #expect(row.leading.map(\.button.role) == [.cancel])
      #expect(row.leading.map(\.kind) == [.keyed])
      #expect(row.escape != nil)
      // Back only where the dialog has it, then the dialog's default button.
      let back = row.trailing.filter { $0.kind == .back }.map(\.button.title)
      #expect(back == (dialog.backButton.map { [$0.title] } ?? []))
      let proceed = try! #require(row.trailing.last)
      let dialogDefault = try! #require(dialog.buttons.last)
      #expect(proceed.button.title == dialogDefault.title)
      #expect(proceed.button.isEnabled == dialogDefault.isEnabled)
      #expect(proceed.button.role == .default)
      #expect(!titles(row.trailing).contains("Cancel"))
      steps.append(flow.step)
    }
    check()
    flow.selectedIndex = 1
    flow.continueToDetails()
    check()
    flow.proceed()
    check()
    #expect(steps == [.choose, .details, .extensions])

    flow.startImport()
    try await host.waitForImport()
    let progress = buttons(model)
    #expect(progress.leading.isEmpty && progress.trailing.isEmpty)
    #expect(progress.escape == nil)

    host.finishImport()
    await flow.importTask?.value
    let summary = buttons(model)
    #expect(summary.leading.isEmpty)
    #expect(titles(summary.trailing) == ["Continue"])
    #expect(!titles(summary.trailing).contains("Done"))
    #expect(summary.escape != nil)
    summary.escape?()
    #expect(model.screen.name == "privacy")
  }

  /// "The privacy screen's buttons": Customize…, which no key chooses, and
  /// Continue. No Back, no Skip, and nothing for Esc.
  @Test func thePrivacyScreensButtons() {
    defer { fixture.remove() }
    let model = model()
    var customized = 0
    model.customizeBlocking = { customized += 1 }
    model.next()
    model.skip()
    let row = buttons(model)
    #expect(titles(row.leading) == ["Customize…"] && row.leading.map(\.kind) == [.leading])
    #expect(titles(row.trailing) == ["Continue"] && row.trailing.map(\.button.role) == [.default])
    #expect(row.escape == nil)
    row.leading[0].press()
    #expect(customized == 1 && model.screen.name == "privacy")
    row.trailing[0].press()
    #expect(model.screen.name == "locationBar")
  }

  @Test func theIdentifiersTheRuntimeSuiteFinds() {
    defer { fixture.remove() }
    let model = model()
    #expect(buttons(model).trailing.map(\.identifier) == ["clair.onboarding.next"])
    model.next()
    #expect(buttons(model).leading.map(\.identifier) == ["clair.onboarding.skip"])
    model.skip()
    #expect(buttons(model).leading.map(\.identifier) == ["clair.customizeBlocking"])
    #expect(buttons(model).trailing.map(\.identifier) == ["clair.onboarding.privacyContinue"])
    model.continueAfterPrivacy()
    #expect(buttons(model).trailing.map(\.identifier) == ["clair.onboarding.getStarted"])
  }

  // MARK: The location bar screen

  /// The import may bring the setting, after the model was made.
  @Test func theLocationBarScreenShowsAnImportedChoice() {
    defer { fixture.remove() }
    let model = model()
    model.next()
    ToolbarPreference(defaults: defaults).isOn = false
    model.skip()
    model.continueAfterPrivacy()
    #expect(!model.showsToolbar)
    #expect(!ToolbarPreference(defaults: defaults).isOn)
  }

  @Test func choosingWritesTheToolbarPreference() {
    defer { fixture.remove() }
    let model = model()
    model.next()
    model.skip()
    #expect(model.showsToolbar)
    let picker = LocationBarPicker(showsToolbar: OnboardingView.showsToolbar(of: model))
    picker.choose(.sidebar)
    #expect(!ToolbarPreference(defaults: defaults).isOn)
    picker.choose(.toolbar)
    #expect(ToolbarPreference(defaults: defaults).isOn)
  }
}

// MARK: The welcome round

/// A bundle of `.lproj` folders, each translating the key or not.
private struct WordsBundle {
  let url: URL

  init(_ words: [String: String?]) throws {
    url = FileManager.default.temporaryDirectory.appending(path: "ClairWelcomeWords-\(UUID().uuidString).bundle")
    for (language, word) in words {
      let folder = url.appending(path: "\(language).lproj")
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let table: [String: String] = word.map { [WelcomeWords.key: $0] } ?? ["Next": "Next"]
      let data = try PropertyListSerialization.data(fromPropertyList: table, format: .xml, options: 0)
      try data.write(to: folder.appending(path: "Localizable.strings"))
    }
  }

  var bundle: Bundle { Bundle(url: url)! }

  func remove() {
    try? FileManager.default.removeItem(at: url)
  }
}

struct WelcomeWordsTests {
  private let words: [String: String?] = [
    "en": "Welcome", "de": "Willkommen", "fr": "Bienvenue", "ja": "ようこそ", "pl": nil,
  ]

  private func texts(_ round: [WelcomeWords.Word]) -> [String] {
    round.map(\.text)
  }

  @Test func theRoundFromFrench() throws {
    let fixture = try WordsBundle(words)
    defer { fixture.remove() }
    let round = WelcomeWords.round(in: fixture.bundle, startingWith: "fr")
    #expect(texts(round) == ["Bienvenue", "ようこそ", "Willkommen", "Welcome"])
  }

  /// A system language Clair doesn't ship runs Clair in English.
  @Test func theRoundFromALanguageClairDoesntShip() throws {
    let fixture = try WordsBundle(words)
    defer { fixture.remove() }
    let round = WelcomeWords.round(in: fixture.bundle, startingWith: "sv")
    #expect(round.first == WelcomeWords.Word(language: "en", text: "Welcome"))
  }

  @Test func aLanguageWithoutTheWordIsLeftOut() throws {
    let fixture = try WordsBundle(words)
    defer { fixture.remove() }
    let round = WelcomeWords.round(in: fixture.bundle, startingWith: "en")
    #expect(!round.map(\.language).contains("pl"))
    #expect(texts(round).filter { $0 == "Welcome" }.count == 1)
    #expect(Set(texts(round)).count == round.count)
  }

  @Test func noTranslationsGiveOneWord() throws {
    let fixture = try WordsBundle(["en": "Welcome", "fr": nil, "de": nil])
    defer { fixture.remove() }
    #expect(WelcomeWords.round(in: fixture.bundle, startingWith: "fr") == [WelcomeWords.Word(language: "en", text: "Welcome")])
  }

  @Test func theCatalogsWordIsEnglishsHere() {
    #expect(WelcomeWords.localized == "Welcome")
    #expect(WelcomeWords.current.first?.text == "Welcome")
  }
}

// MARK: What onboarding holds back

@MainActor
struct OnboardingHoldsBackTests {
  /// Chromium's File menu, with a target that enables everything, and Clair's
  /// Import item in the application menu.
  private final class Enabler: NSObject, NSMenuItemValidation {
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool { true }
    @objc func command(_ sender: Any?) {}
  }

  private let enabler = Enabler()

  private func mainMenu(extra: [NSMenuItem]) -> (NSMenu, [NSMenuItem]) {
    let main = NSMenu()
    let app = NSMenuItem(title: "Clair", action: nil, keyEquivalent: "")
    app.submenu = NSMenu(title: "Clair")
    let file = NSMenuItem(title: "File", action: nil, keyEquivalent: "")
    file.submenu = NSMenu(title: "File")
    let history = NSMenuItem(title: "History", action: nil, keyEquivalent: "")
    history.tag = 57324
    history.submenu = NSMenu(title: "History")
    let bookmarks = NSMenuItem(title: "Bookmarks", action: nil, keyEquivalent: "")
    bookmarks.tag = 57333
    bookmarks.submenu = NSMenu(title: "Bookmarks")
    for item in [app, file, history, bookmarks] {
      main.addItem(item)
    }
    var held: [NSMenuItem] = []
    for tag in OnboardingMenuGuard.commandTags.sorted() {
      let item = NSMenuItem(title: "\(tag)", action: #selector(Enabler.command(_:)), keyEquivalent: "")
      item.tag = tag
      item.target = enabler
      file.submenu?.addItem(item)
      held.append(item)
    }
    for item in extra {
      app.submenu?.addItem(item)
    }
    // About Clair and Quit Clair stay.
    for tag in [AboutWindowController.menuTag, 34031] {
      let item = NSMenuItem(title: "\(tag)", action: #selector(Enabler.command(_:)), keyEquivalent: "")
      item.tag = tag
      item.target = enabler
      app.submenu?.addItem(item)
    }
    return (main, held)
  }

  private func isEnabled(_ item: NSMenuItem) -> Bool {
    guard let action = item.action else { return item.isEnabled }
    guard let validator = item.target as? NSMenuItemValidation else { return item.target != nil }
    return item.target!.responds(to: action) && validator.validateMenuItem(item)
  }

  @Test func eachItemIsDisabledWhileOnboardingShowsAndAsBeforeAfter() {
    let importMenu = ImportMenu(host: FakeHost())
    let exportMenu = ExportMenu(host: FakeHost()) { ClairSettings() }
    let help = HelpMenu(host: FakeHost())
    let helpMenu = NSMenu(title: "Help")
    help.install(in: helpMenu)
    let helpItems = Array(help.items.values)
    for item in helpItems {
      helpMenu.removeItem(item)
    }
    let (main, held) = mainMenu(extra: [importMenu.item, exportMenu.item] + helpItems)
    let guarded = held + [importMenu.item, exportMenu.item] + helpItems
    let before = guarded.map { ($0.target, $0.action) }
    #expect(guarded.allSatisfy(isEnabled))

    let guardian = OnboardingMenuGuard()
    guardian.begin(in: main, items: [importMenu.item, exportMenu.item] + helpItems)
    #expect(guarded.allSatisfy { !isEnabled($0) })
    let history = main.items.first { $0.tag == 57324 }!
    let bookmarks = main.items.first { $0.tag == 57333 }!
    #expect(!history.isEnabled && !bookmarks.isEnabled)
    #expect(!main.autoenablesItems)
    // About Clair and Quit Clair stay enabled.
    let stay = main.items[0].submenu!.items.filter { [AboutWindowController.menuTag, 34031].contains($0.tag) }
    #expect(stay.count == 2 && stay.allSatisfy(isEnabled))

    guardian.end()
    #expect(guarded.allSatisfy(isEnabled))
    #expect(zip(guarded, before).allSatisfy { $0.target === $1.0 && $0.action == $1.1 })
    #expect(history.isEnabled && bookmarks.isEnabled)
    #expect(main.autoenablesItems)
  }

  @Test func theUpdateControllerHoldsASilentRelaunchWhileOnboardingShows() {
    let host = FakeHost()
    let updates = UpdateController(
      host: host, configuration: UpdateConfiguration(infoDictionary: [:], environment: [:]), prompts: FakePrompts())
    var showing = true
    updates.holdsSilentRelaunch = { showing }
    #expect(!updates.isSilentRelaunchSafe)
    updates.installWhileIdle()
    #expect(host.relaunchCount == 0)
    showing = false
    #expect(updates.isSilentRelaunchSafe)
    updates.installWhileIdle()
    #expect(host.relaunchCount == 1)
  }
}
