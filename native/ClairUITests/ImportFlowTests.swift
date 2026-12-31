// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import Testing

@testable import ClairUI

/// Running apps as the test says.
@MainActor
final class FakeAppWatcher: ImportAppWatcher {
  var onChange: (() -> Void)?
  var running: Set<String> = []
  private(set) var terminated: [String] = []
  /// Whether the app quits when asked; false as when its own confirmation is
  /// cancelled.
  var quitsWhenAsked = true

  func isRunning(_ bundleID: String) -> Bool { running.contains(bundleID) }

  func terminate(_ bundleID: String) {
    terminated.append(bundleID)
    if quitsWhenAsked {
      running.remove(bundleID)
      onChange?()
    }
  }

  func launch(_ bundleID: String) {
    running.insert(bundleID)
    onChange?()
  }
}

@MainActor
struct ImportFlowTests {
  let host = FakeHost()
  let apps = FakeAppWatcher()

  private func flow(
    _ fixture: ImportFixture, keychain: any ImportKeychain = FixedKeychain(secret: Data()), asksForAccess: Bool = false
  ) -> ImportFlow {
    ImportFlow(host: host, environment: fixture.environment(keychain: keychain, asksForAccess: asksForAccess), apps: apps)
  }

  private func select(_ id: String, in flow: ImportFlow) {
    flow.selectedIndex = flow.sources.firstIndex { $0.id == id }!
  }

  private func waitForPlan() async throws {
    for _ in 0..<200 where host.importPlans.isEmpty {
      try await Task.sleep(for: .milliseconds(10))
    }
  }

  // MARK: Choosing a browser

  @Test func continueAndBackKeepTheSelection() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    let flow = flow(fixture)
    select("arc", in: flow)
    flow.continueToDetails()
    #expect(flow.step == .details)
    #expect(flow.title == "Import from Arc")
    flow.back()
    #expect(flow.step == .choose)
    #expect(flow.source.id == "arc")
  }

  // MARK: Access to protected data

  @Test func chromeAsksForAccessBeforeReadingAnything() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    let flow = flow(fixture, asksForAccess: true)
    var asked: [URL] = []
    var answer: (@MainActor (Bool) -> Void)?
    flow.requestAccess = { folder, _, done in
      asked.append(folder)
      answer = done
    }
    select("chrome", in: flow)
    flow.continueToDetails()
    #expect(asked.map(\.lastPathComponent) == ["Chrome"])
    #expect(flow.step == .choose)
    #expect(flow.rows.isEmpty)
    answer?(true)
    #expect(flow.step == .details)
    #expect(flow.rows.map(\.profile.name) == ["Person 1"])
  }

  @Test func cancellingAccessStaysOnTheFirstStep() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    let flow = flow(fixture, asksForAccess: true)
    flow.requestAccess = { _, _, done in done(false) }
    select("chrome", in: flow)
    flow.continueToDetails()
    #expect(flow.step == .choose)
    #expect(flow.source.id == "chrome")
  }

  @Test func unprotectedSourcesDontAsk() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    let flow = flow(fixture, asksForAccess: true)
    var asked = 0
    flow.requestAccess = { _, _, done in
      asked += 1
      done(true)
    }
    select("arc", in: flow)
    flow.continueToDetails()
    #expect(asked == 0)
    #expect(flow.step == .details)
  }

  // MARK: Choosing profiles and extensions

  @Test func everyProfileStartsTicked() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    let flow = flow(fixture)
    select("arc", in: flow)
    flow.continueToDetails()
    #expect(flow.source.items == ImportItemKind.ofAnotherBrowser)
    #expect(
      flow.source.items.map(\.title) == [
        "Spaces", "Favorites", "Pinned Tabs", "Today Tabs", "Bookmarks", "History", "Extensions", "Link Rules",
      ])
    #expect(flow.rows.map(\.profile.name) == ["Your Arc", "Work"])
    #expect(flow.rows.allSatisfy { $0.isTicked })
    #expect(flow.privacyNote == nil)
  }

  @Test func noTickedProfileCantGoOn() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    let flow = flow(fixture)
    select("arc", in: flow)
    flow.continueToDetails()
    flow.setTicked(false, profileAt: 0)
    flow.setTicked(false, profileAt: 1)
    #expect(!flow.canProceed)
    flow.proceed()
    #expect(flow.step == .details)
  }

  @Test func storeExtensionsGetAStepOfTheirOwnTicked() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    let flow = flow(fixture)
    select("arc", in: flow)
    flow.continueToDetails()
    // Arc's "Work" has Dark Reader.
    #expect(flow.defaultButtonTitle == "Continue")
    flow.proceed()
    #expect(flow.step == .extensions)
    #expect(flow.title == "Import your extensions")
    #expect(flow.extensionRows.map(\.extensionInfo.name) == ["Dark Reader"])
    #expect(flow.extensionRows.allSatisfy { $0.isTicked })
    #expect(flow.defaultButtonTitle == "Import")
    flow.back()
    #expect(flow.step == .details)
  }

  @Test func anExtensionUntickedBeforeBackStaysUnticked() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    let flow = flow(fixture)
    select("arc", in: flow)
    flow.continueToDetails()
    flow.proceed()
    flow.setTicked(false, extensionAt: 0)
    flow.back()
    flow.proceed()
    #expect(flow.step == .extensions)
    #expect(flow.extensionRows.map(\.isTicked) == [false])
  }

  @Test func anExtensionKeepsItsUntickWhileItsProfileIsUnticked() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    // So the step still shows without "Work".
    try fixture.addAdBlockerToArc()
    let flow = flow(fixture)
    select("arc", in: flow)
    flow.continueToDetails()
    flow.proceed()
    #expect(flow.extensionRows.map(\.extensionInfo.name) == ["uBlock Origin", "Dark Reader"])
    flow.setTicked(false, extensionAt: 1)
    flow.back()
    flow.setTicked(false, profileAt: 1)
    flow.proceed()
    #expect(flow.extensionRows.map(\.extensionInfo.name) == ["uBlock Origin"])
    flow.back()
    flow.setTicked(true, profileAt: 1)
    flow.proceed()
    #expect(flow.extensionRows.map(\.isTicked) == [false, false])
  }

  /// An ad blocker starts unticked, and ticking it asks each time until
  /// "Import Anyway", which holds for every ad blocker of that import.
  @Test func tickingAnAdBlockerAsksUntilImportAnyway() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    try fixture.addAdBlockerToArc()
    let flow = flow(fixture)
    var answers: [@MainActor (Bool) -> Void] = []
    flow.confirmAdBlocker = { answers.append($0) }
    select("arc", in: flow)
    flow.continueToDetails()
    flow.proceed()
    #expect(flow.extensionRows.map(\.isAdBlocker) == [true, false])
    #expect(flow.extensionRows.map(\.isTicked) == [false, true])

    // Another extension never asks.
    flow.setTicked(false, extensionAt: 1)
    flow.setTicked(true, extensionAt: 1)
    #expect(answers.isEmpty)

    flow.setTicked(true, extensionAt: 0)
    #expect(answers.count == 1 && !flow.extensionRows[0].isTicked)
    answers[0](false)
    #expect(!flow.extensionRows[0].isTicked)
    flow.setTicked(true, extensionAt: 0)
    #expect(answers.count == 2)
    answers[1](true)
    #expect(flow.extensionRows[0].isTicked)

    flow.setTicked(false, extensionAt: 0)
    flow.setTicked(true, extensionAt: 0)
    #expect(answers.count == 2 && flow.extensionRows[0].isTicked)
    // Back and Continue keep it.
    flow.back()
    flow.proceed()
    #expect(flow.extensionRows.map(\.isTicked) == [true, true])
  }

  @Test func untickingTheProfileWithExtensionsSkipsTheStep() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    let flow = flow(fixture)
    select("arc", in: flow)
    flow.continueToDetails()
    flow.setTicked(false, profileAt: 1)
    #expect(flow.defaultButtonTitle == "Import")
  }

  @Test func diasStepCarriesItsNote() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    try DiaDatabaseBuilder.write(
      userData: fixture.applicationSupport.appending(path: "Dia/User Data"), profile: "Profile 4", base: [], walOnly: [])
    let flow = flow(fixture)
    select("dia", in: flow)
    flow.continueToDetails()
    #expect(flow.privacyNote == ImportFlow.diaNote)
    #expect(flow.rows.map(\.profile.name) == ["Profile 2, Profile 3"])
    #expect(
      flow.source.items.map(\.title) == [
        "Spaces", "Favorites", "Pinned Tabs", "Today Tabs", "Bookmarks", "History", "Extensions", "Link Rules",
      ])
  }

  // MARK: Quitting the source

  @Test func aRunningSourceAsksToQuitThenContinues() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    apps.running = ["company.thebrowser.Browser"]
    let flow = flow(fixture)
    select("arc", in: flow)
    flow.continueToDetails()
    #expect(flow.detailsAction == .quitSource)
    #expect(flow.defaultButtonTitle == "Quit Arc")
    #expect(flow.quitNotice == "Quit Arc to import from it.")
    // Import does nothing while Arc runs.
    flow.startImport()
    #expect(flow.step == .details)
    flow.proceed()
    #expect(apps.terminated == ["company.thebrowser.Browser"])
    #expect(flow.defaultButtonTitle == "Continue")
    #expect(flow.quitNotice == nil)
    // Opened again before Import: it asks again.
    apps.launch("company.thebrowser.Browser")
    #expect(flow.defaultButtonTitle == "Quit Arc")
  }

  @Test func aCancelledQuitKeepsAsking() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    apps.running = ["com.google.Chrome"]
    apps.quitsWhenAsked = false
    let flow = flow(fixture)
    select("chrome", in: flow)
    flow.continueToDetails()
    flow.quitSource()
    #expect(flow.defaultButtonTitle == "Quit Chrome")
  }

  // MARK: Safari's file

  @Test func safariAsksForItsFileAndRefusesAWrongOne() async throws {
    let fixture = try ImportFixture(empty: true)
    defer { fixture.remove() }
    apps.running = ["com.apple.Safari"]
    let flow = flow(fixture)
    flow.continueToDetails()
    #expect(flow.source.id == "safari")
    #expect(flow.detailsAction == .chooseFile)
    #expect(flow.defaultButtonTitle == "Choose File…")
    let wrong = fixture.root.appending(path: "notes.txt")
    try Data("hi".utf8).write(to: wrong)
    flow.chooseFile(wrong)
    await flow.fileTask?.value
    #expect(flow.fileError == ImportFlow.wrongFile)
    #expect(flow.detailsAction == .chooseFile)
    flow.chooseFile(ImportFixture.safariFolder)
    await flow.fileTask?.value
    #expect(flow.fileError == nil)
    // Safari may keep running: its data comes from the file.
    #expect(flow.defaultButtonTitle == "Import")
    #expect(flow.source.items.map(\.title) == ["Bookmarks", "History"])
    #expect(flow.rows.map(\.profile.name) == ["Safari"])
  }

  // MARK: Clair's file

  /// A flow at Clair's second step with the version 1 export chosen. Clair
  /// runs, as it does whenever it imports.
  private func clairFlow(_ fixture: ImportFixture, applied: @escaping @MainActor (ClairSettings) -> Void) async -> ImportFlow {
    apps.running = ["com.clairbrowser.clair"]
    let flow = ImportFlow(host: host, environment: fixture.environment(), apps: apps, applySettings: applied)
    select("clair", in: flow)
    flow.continueToDetails()
    #expect(flow.defaultButtonTitle == "Choose File…")
    #expect(flow.source.fileWords?.steps.count == 3)
    flow.chooseFile(ClairExportTests.version1)
    await flow.fileTask?.value
    return flow
  }

  @Test func clairsFileListsItsProfilesAndNeverAsksToQuit() async throws {
    let fixture = try ImportFixture(empty: true)
    defer { fixture.remove() }
    let flow = await clairFlow(fixture) { _ in }
    #expect(flow.title == "Import from Clair")
    #expect(flow.rows.map(\.profile.name) == ["Personal", "Work"])
    #expect(flow.quitNotice == nil)
    #expect(flow.defaultButtonTitle == "Continue")
    // Back forgets the file.
    flow.back()
    #expect(flow.source.id == "clair")
    flow.continueToDetails()
    #expect(flow.needsFile)
  }

  /// A file still being checked as the user goes back isn't chosen after all.
  @Test func backForgetsAFileBeingChecked() async throws {
    let fixture = try ImportFixture(empty: true)
    defer { fixture.remove() }
    let flow = flow(fixture)
    select("clair", in: flow)
    flow.continueToDetails()
    flow.chooseFile(ClairExportTests.version1)
    let check = flow.fileTask
    flow.back()
    flow.continueToDetails()
    await check?.value
    #expect(flow.needsFile)
  }

  @Test func clairsSettingsComeOverWhileTicked() async throws {
    let fixture = try ImportFixture(empty: true)
    defer { fixture.remove() }
    var applied: [ClairSettings] = []
    for ticked in [false, true] {
      let flow = await clairFlow(fixture) { applied.append($0) }
      #expect(flow.importsSettings)
      flow.importsSettings = ticked
      flow.proceed()
      flow.startImport()
      await flow.importTask?.value
      #expect(applied.count == (ticked ? 1 : 0))
      #expect(flow.summaryLines.contains("Settings") == ticked)
    }
    #expect(applied.first?.locationBar == .sidebar)
    #expect(host.importPlans.last?.profiles.map(\.destination) == [.named("Personal"), .named("Work")])
  }

  @Test func aFailedImportChangesNoSetting() async throws {
    let fixture = try ImportFixture(empty: true)
    defer { fixture.remove() }
    host.importSummary = ImportSummary(skipped: [ImportSkip(reason: .importFailed, name: "Personal")])
    var applied = 0
    let flow = await clairFlow(fixture) { _ in applied += 1 }
    flow.proceed()
    flow.startImport()
    await flow.importTask?.value
    #expect(flow.title == "Import Failed")
    #expect(applied == 0)
  }

  @Test func safariGoesIntoTheOnlyProfile() async throws {
    let fixture = try ImportFixture(empty: true)
    defer { fixture.remove() }
    let flow = flow(fixture)
    flow.continueToDetails()
    flow.chooseFile(ImportFixture.safariFolder)
    await flow.fileTask?.value
    flow.startImport()
    #expect(flow.step == .importing)
    await flow.importTask?.value
    #expect(flow.step == .summary)
    let plan = try #require(host.importPlans.first)
    #expect(plan.source == "safari")
    #expect(plan.profiles.first?.destination == .profile(FakeHost.defaultProfileID))
    #expect(plan.profiles.first?.bookmarks?.isEmpty == false)
  }

  @Test func safariGoesIntoSafariWhenClairHasSeveralProfiles() async throws {
    let fixture = try ImportFixture(empty: true)
    defer { fixture.remove() }
    host.createProfile(named: "Work") { _ in }
    let flow = flow(fixture)
    flow.continueToDetails()
    flow.chooseFile(ImportFixture.safariFolder)
    await flow.fileTask?.value
    flow.startImport()
    await flow.importTask?.value
    #expect(host.importPlans.first?.profiles.first?.destination == .named("Safari"))
  }

  // MARK: Importing

  @Test func importingSendsTheTickedProfilesAndExtensions() async throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    host.importSummary = ImportSummary(
      imported: .init(
        spaces: 3, favorites: 3, pinnedTabs: 2, todayTabs: 6, bookmarks: 2, history: 0, extensions: 1, linkRules: 2),
      alreadyInClair: .init(bookmarks: 1, linkRules: 1),
      skipped: [ImportSkip(reason: .storeFailed, name: "Gone")])
    host.importsAtOnce = false
    let flow = flow(fixture)
    select("arc", in: flow)
    flow.continueToDetails()
    flow.proceed()
    // Dark Reader starts ticked.
    flow.proceed()
    #expect(flow.step == .importing)
    #expect(flow.defaultButtonTitle == nil)
    try await waitForPlan()
    let plan = try #require(host.importPlans.first)
    // Each into the Clair profile of its name.
    #expect(plan.profiles.map(\.destination) == [.named("Your Arc"), .named("Work")])
    #expect(plan.profiles[1].extensions.map(\.name) == ["Dark Reader"])
    host.finishImport()
    await flow.importTask?.value
    #expect(flow.step == .summary)
    #expect(flow.title == "Import Complete")
    #expect(flow.defaultButtonTitle == "Done")
    #expect(flow.progress == 1)
    #expect(
      flow.summaryLines == [
        "3 Spaces", "3 favorites", "2 pinned tabs", "6 Today tabs", "2 bookmarks", "0 history entries", "1 extension",
        "2 link rules", "Already in Clair: 1 bookmark, 1 link rule",
      ])
    // Each with the second step's icon, and a checkmark for what was there.
    #expect(flow.summaryRows.map(\.symbol) == ImportItemKind.ofAnotherBrowser.map(\.symbol) + ["checkmark"])
    // What failed is listed, and not what no import brings, as Arc's Easel
    // "Trip Board".
    #expect(flow.failureRows.map(\.text) == ["Gone"])
    // The reader's skips come first, then the engine's.
    #expect(flow.summary?.skipped.first?.name == "Trip Board")
    #expect(flow.summary?.skipped.last?.name == "Gone")
  }

  /// The summary's lines and list of failures for what the engine reports.
  private func summary(_ summary: ImportSummary) async throws -> (lines: [String], failures: [String]) {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    host.importSummary = summary
    let flow = flow(fixture)
    select("chrome", in: flow)
    flow.continueToDetails()
    flow.startImport()
    if flow.step != .importing {
      flow.proceed()
      flow.startImport()
    }
    await flow.importTask?.value
    return (flow.summaryLines, flow.failureRows.map(\.text))
  }

  private func history(_ profile: String) -> ImportSkip {
    ImportSkip(reason: .unreadableData, name: "History", kind: "history", profile: profile)
  }

  @Test func aKindThatFailedWholeShowsADashAndIsListed() async throws {
    let shown = try await summary(ImportSummary(imported: .init(bookmarks: 2), skipped: [history("Work")]))
    #expect(shown.lines.contains("– History"))
    #expect(!shown.lines.contains { $0.contains("history entr") })
    // None is no failure.
    #expect(shown.lines.contains("0 pinned tabs"))
    #expect(shown.failures == ["History from “Work”"])
  }

  @Test func aKindThatFailedInPartKeepsItsCount() async throws {
    let shown = try await summary(
      ImportSummary(
        imported: .init(todayTabs: 19, history: 5),
        skipped: [
          history("Work"), history("Work"),
          ImportSkip(reason: .invalidURL, name: "javascript:alert(1)", kind: "todayTabs", profile: "Work"),
          ImportSkip(reason: .importFailed, name: "Home", profile: "Home"),
          ImportSkip(reason: .unreadableData, name: "Icons", kind: "icons", profile: "Work"),
        ]))
    #expect(shown.lines.contains("5 history entries") && shown.lines.contains("19 Today tabs"))
    #expect(
      shown.failures == [
        "History from “Work”", "javascript:alert(1)", "Everything from “Home”", "Website icons from “Work”",
      ])
  }

  @Test func whatNoImportBringsIsNoFailure() async throws {
    let shown = try await summary(
      ImportSummary(
        imported: .init(bookmarks: 1),
        skipped: [ImportSkipReason.notFromWebStore, .themeOrApp, .alreadyInstalled, .unsupportedItem].map {
          ImportSkip(reason: $0, name: "Item", kind: "extensions", profile: "Work")
        }))
    #expect(shown.lines.contains("0 extensions"))
    #expect(shown.failures.isEmpty)
  }

  @Test func aProfileThatFailedBesideOneThatRanIsStillComplete() async throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    host.importSummary = ImportSummary(
      imported: .init(bookmarks: 2), skipped: [ImportSkip(reason: .importFailed, name: "Work")])
    let flow = flow(fixture)
    select("arc", in: flow)
    flow.continueToDetails()
    flow.proceed()
    flow.proceed()
    await flow.importTask?.value
    #expect(!flow.failed)
    #expect(flow.title == "Import Complete")
    #expect(flow.summaryLines.contains("2 bookmarks"))
  }

  /// Each count is one sentence, chosen for its number, with the number in
  /// the region's format, and the counts Clair had already are joined as
  /// the language joins a list.
  @Test func theSummaryWordsEachCountForItsNumber() async throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    host.importSummary = ImportSummary(
      imported: .init(
        spaces: 1, favorites: 1, pinnedTabs: 1, todayTabs: 1, bookmarks: 1234, history: 1, extensions: 1, linkRules: 1),
      alreadyInClair: .init(spaces: 2, bookmarks: 1, history: 1500))
    let flow = flow(fixture)
    select("arc", in: flow)
    flow.continueToDetails()
    flow.proceed()
    flow.proceed()
    await flow.importTask?.value
    #expect(
      flow.summaryLines == [
        "1 Space", "1 favorite", "1 pinned tab", "1 Today tab", "1,234 bookmarks", "1 history entry", "1 extension",
        "1 link rule", "Already in Clair: 2 Spaces, 1 bookmark, 1,500 history entries",
      ])
  }

  @Test func untickedProfilesAndExtensionsStayOut() async throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    let flow = flow(fixture)
    select("arc", in: flow)
    flow.continueToDetails()
    flow.setTicked(false, profileAt: 0)
    flow.proceed()
    flow.setTicked(false, extensionAt: 0)
    flow.proceed()
    try await waitForPlan()
    let plan = try #require(host.importPlans.first)
    #expect(plan.profiles.map(\.sourceName) == ["Work"])
    #expect(plan.profiles[0].extensions.isEmpty)
  }

  @Test func aDeniedDiaKeyStillImportsTheRest() async throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    try DiaSidebarTests.write(fixture)
    let keychain = RecordingKeychain(secret: nil)
    let flow = flow(fixture, keychain: keychain)
    select("dia", in: flow)
    flow.continueToDetails()
    // Nothing reads the keychain before Import.
    #expect(keychain.reads.isEmpty)
    flow.startImport()
    await flow.importTask?.value
    #expect(keychain.reads == ["Dia Safe Storage"])
    let plan = try #require(host.importPlans.first)
    #expect(plan.profiles.first?.spaces.isEmpty == true)
    #expect(plan.profiles.first?.destination == .named("Profile 2"))
    #expect(flow.summary?.skipped.map(\.reason) == [.sidebarUnreadable])
  }

  @Test func aFailedPlanEndsWithASummarySayingSo() async throws {
    let fixture = try ImportFixture(empty: true)
    defer { fixture.remove() }
    // The export vanished after it was chosen.
    let folder = fixture.root.appending(path: "Export")
    try FileManager.default.copyItem(at: ImportFixture.safariFolder, to: folder)
    let zip = fixture.root.appending(path: "Export.zip")
    let ditto = Process()
    ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
    ditto.arguments = ["-c", "-k", folder.path, zip.path]
    try ditto.run()
    ditto.waitUntilExit()
    let flow = flow(fixture)
    flow.continueToDetails()
    flow.chooseFile(zip)
    await flow.fileTask?.value
    try FileManager.default.removeItem(at: zip)
    flow.startImport()
    await flow.importTask?.value
    #expect(host.importPlans.isEmpty)
    #expect(flow.summary?.skipped == [ImportSkip(reason: .importFailed, name: "Safari")])
    #expect(flow.title == "Import Failed")
    #expect(flow.summaryLines == ["Clair couldn't import your data from Safari. Try again."])
    #expect(flow.summaryRows.map(\.symbol) == ["exclamationmark.triangle"])
    #expect(flow.defaultButtonTitle == "Done")
    // Its private folder is gone.
    #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.temporary.path).isEmpty)
  }
}

// MARK: The dialog and the menu item

@MainActor
struct ImportDialogTests {
  let host = FakeHost()
  let apps = FakeAppWatcher()

  /// A page as `ImportDialog.page(for:)` gave it before it was built from
  /// `ImportStepContent`.
  private struct PageShape: Equatable {
    var title: String
    var message: String?
    var buttons: [String]
    var back: String?
    var width: CGFloat?
    var isStepped = true
    var escapePressesDefault = false

    init(
      title: String, message: String?, buttons: [String], back: String?, width: CGFloat? = ImportDialog.width,
      escapePressesDefault: Bool = false
    ) {
      self.title = title
      self.message = message
      self.buttons = buttons
      self.back = back
      self.width = width
      self.escapePressesDefault = escapePressesDefault
    }

    @MainActor init(_ page: ClairDialogPage) {
      title = page.title
      message = page.message
      buttons = page.buttons.map { "\($0.title) \($0.role) \($0.isEnabled ? "on" : "off")" }
      back = page.backButton.map { "\($0.title) \($0.role)" }
      width = page.width
      isStepped = page.isStepped
      escapePressesDefault = page.escapePressesDefault
    }
  }

  @Test func eachStepsPageIsAsBeforeTheSharedSteps() async throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    let flow = ImportFlow(host: host, environment: fixture.environment(), apps: apps)
    let page = { PageShape(ImportDialog.page(for: flow) { _ in }) }
    #expect(
      page()
        == PageShape(
          title: "Import from your old browser", message: ImportFlow.chooseMessage,
          buttons: ["Cancel cancel on", "Continue default on"], back: nil))

    flow.continueToDetails()
    #expect(
      page()
        == PageShape(
          title: "Import from Safari", message: nil, buttons: ["Cancel cancel on", "Choose File… default on"],
          back: "Back cancel"))
    flow.back()

    flow.selectedIndex = 1
    flow.continueToDetails()
    #expect(
      page()
        == PageShape(
          title: "Import from Arc", message: ImportFlow.profilesMessage,
          buttons: ["Cancel cancel on", "Continue default on"], back: "Back cancel"))

    flow.proceed()
    #expect(
      page()
        == PageShape(
          title: "Import your extensions", message: ImportFlow.extensionsMessage,
          buttons: ["Cancel cancel on", "Import default on"], back: "Back cancel"))

    host.importsAtOnce = false
    flow.startImport()
    try await host.waitForImport()
    #expect(page() == PageShape(title: flow.title, message: nil, buttons: [], back: nil))
    host.finishImport()
    await flow.importTask?.value
    #expect(
      page()
        == PageShape(
          title: "Import Complete", message: nil, buttons: ["Done default on"], back: nil, escapePressesDefault: true))
  }

  @Test func theDialogFollowsTheFlowAndBackReturns() async throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    let presenter = ClairDialogPresenter(host: .init(begin: { _ in }, end: { _ in }))
    let flow = ImportFlow(host: host, environment: fixture.environment(), apps: apps)
    let dialog = ImportDialog.show(flow, on: presenter) { _ in }
    dialog.press(dialog.page.buttons[1])
    try await Task.sleep(for: .milliseconds(50))
    #expect(dialog.page.title == "Import from Safari")
    #expect(dialog.page.buttons.last?.title == "Choose File…")
    dialog.pressBack()
    try await Task.sleep(for: .milliseconds(50))
    #expect(dialog.page.title == "Import from your old browser")
    #expect(presenter.showing === dialog)
  }

  /// The question takes the import's place on its card, since a second dialog
  /// would wait behind it, and the import's own changes stay under it.
  @Test func theAdBlockerQuestionStaysOnTheCardUntilAnswered() async throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    try fixture.addAdBlockerToArc()
    let presenter = ClairDialogPresenter(host: .init(begin: { _ in }, end: { _ in }))
    let flow = ImportFlow(host: host, environment: fixture.environment(), apps: apps)
    let dialog = ImportDialog.show(flow, on: presenter) { _ in }
    flow.selectedIndex = 1
    apps.launch(flow.source.bundleID)
    flow.continueToDetails()
    apps.terminate(flow.source.bundleID)
    flow.proceed()
    apps.launch(flow.source.bundleID)
    try await until { dialog.page.buttons.last?.title == "Quit Arc" }

    flow.setTicked(true, extensionAt: 0)
    #expect(dialog.page.title == "Clair already blocks ads")
    #expect(dialog.page.escapePressesDefault)
    #expect(dialog.page.buttons.map(\.title) == ["Don't Import"])
    apps.terminate(flow.source.bundleID)
    try await until { dialog.pages.first?.buttons.last?.title == "Import" }
    #expect(dialog.page.title == "Clair already blocks ads")
    dialog.press(dialog.page.buttons[0])
    #expect(dialog.page.title == "Import your extensions")
    #expect(dialog.page.buttons.last?.title == "Import")
    #expect(!flow.extensionRows[0].isTicked)

    flow.setTicked(true, extensionAt: 0)
    dialog.pressLeading()
    #expect(dialog.page.title == "Import your extensions")
    #expect(flow.extensionRows[0].isTicked)
    #expect(presenter.showing === dialog)
  }

  /// Onboarding's import is no dialog, so its question is one of its own.
  @Test func theAdBlockerQuestionOnAWindow() throws {
    let presenter = ClairDialogPresenter(host: .init(begin: { _ in }, end: { _ in }))
    var answers: [Bool] = []
    AdBlockerQuestion.show(on: presenter) { answers.append($0) }
    let first = try #require(presenter.showing)
    first.press(first.page.buttons[0])
    AdBlockerQuestion.show(on: presenter) { answers.append($0) }
    try #require(presenter.showing).pressLeading()
    #expect(answers == [false, true])
    #expect(presenter.showing == nil)
  }

  private func until(_ condition: () -> Bool) async throws {
    for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
    #expect(condition())
  }

  /// Chromium's application menu, its items tagged with their commands.
  private func appMenu(_ titles: [String]) -> NSMenu {
    let tags = [
      "Settings…": SettingsWindowController.menuTag, "Réglages…": SettingsWindowController.menuTag,
      "Clear Browsing Data…": ImportMenu.clearBrowsingDataTag,
      "Effacer les données de navigation…": ImportMenu.clearBrowsingDataTag,
      "Import Bookmarks and Settings…": ImportMenu.importSettingsTag,
    ]
    let menu = NSMenu()
    for title in titles {
      let item = title.isEmpty ? NSMenuItem.separator() : NSMenuItem(title: title, action: nil, keyEquivalent: "")
      item.tag = tags[title] ?? 0
      menu.addItem(item)
    }
    return menu
  }

  @Test func theItemGoesWhereChromiumsImportItemStood() {
    let menu = appMenu([
      "About Clair", "Check for Updates…", "", "Settings…", "", "Clear Browsing Data…",
      "Import Bookmarks and Settings…", "",
    ])
    #expect(ImportMenu.insertionIndex(in: menu) == 7)
    // With Chromium's item hidden.
    menu.removeItem(at: 6)
    #expect(ImportMenu.insertionIndex(in: menu) == 6)
    let main = NSMenu()
    let app = NSMenuItem(title: "Clair", action: nil, keyEquivalent: "")
    app.submenu = menu
    main.addItem(app)
    let importMenu = ImportMenu(host: host)
    importMenu.install(in: main)
    importMenu.install(in: main)
    #expect(menu.items.map(\.title).filter { $0 == ImportMenu.title }.count == 1)
    #expect(menu.items[6].title == "Import from Another Browser…")
  }

  /// The items are found by their tags, not their titles, which are in
  /// Chromium's language.
  @Test func theItemGoesAfterClearBrowsingDataInAnotherLanguage() {
    let menu = appMenu(["À propos de Clair", "", "Réglages…", "", "Effacer les données de navigation…", ""])
    #expect(ImportMenu.insertionIndex(in: menu) == 5)
    menu.removeItem(at: 4)
    #expect(ImportMenu.insertionIndex(in: menu) == 3)
  }

  @Test func oneDialogAtATime() throws {
    let fixture = try ImportFixture()
    defer { fixture.remove() }
    let window = PinWindow()
    let importMenu = ImportMenu(host: window.host) { fixture.environment() }
    importMenu.show(on: window.controller)
    let first = importMenu.dialog
    #expect(first != nil)
    importMenu.show(on: window.controller)
    #expect(importMenu.dialog === first)
    #expect(window.controller.dialogs.showing === first)
  }
}
