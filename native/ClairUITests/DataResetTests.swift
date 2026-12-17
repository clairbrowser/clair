// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI
import Testing

@testable import ClairUI

/// Settings › Advanced › Delete All Data & Reset… (add-data-reset design D2,
/// D7).
@MainActor
struct DataResetTests {
  private let defaults: UserDefaults
  private let host = FakeHost()
  private let settings: SettingsWindowController

  init() throws {
    defaults = try #require(UserDefaults(suiteName: "DataResetTests-\(UUID().uuidString)"))
    settings = SettingsWindowController(host: host, defaults: defaults)
    settings.show()
  }

  @Test func theDialogSaysWhatIsDeletedAndWhatStays() {
    let page = DataResetDialog.page()
    #expect(page.title == "Delete all data and reset Clair?")
    for word in ["every profile", "Spaces", "tabs", "bookmarks", "history", "logins", "extensions", "settings"] {
      #expect(page.message?.contains(word) == true, "\(word)")
    }
    #expect(page.message?.contains("permanently") == true)
    #expect(page.message?.contains("Downloads in progress are cancelled") == true)
    #expect(page.message?.contains("files you've downloaded stay") == true)
    #expect(page.message?.contains("Clair then quits") == true)
    #expect(page.buttons.map(\.title) == ["Cancel", "Delete and Quit"])
    #expect(page.buttons.map(\.role) == [.cancel, .destructiveClickOnly])
  }

  /// The runtime suite clicks the card's button (DataResetTests there).
  @Test func theCardsButtonOpensTheDialog() throws {
    let window = try #require(settings.window)
    defer { window.close() }
    #expect(AdvancedSettingsView.resetLabel == "Delete everything and start over")
    #expect(AdvancedSettingsView.resetButton == "Delete All Data & Reset…")
    let dialog = try #require(settings.showDataReset())
    #expect(settings.dialogs?.showing === dialog)
    #expect(window.attachedSheet is ClairDialogWindow)
    #expect(host.dataResetCount == 0)
    dialog.answer(.cancelled)
  }

  @Test func cancelDeletesNothing() throws {
    let window = try #require(settings.window)
    defer { window.close() }
    let dialog = try #require(settings.showDataReset())
    dialog.press(dialog.page.buttons[0])
    #expect(settings.dialogs?.showing == nil)
    #expect(host.dataResetCount == 0)
    #expect(host.quitCount == 0)
    #expect(window.isVisible)
  }

  @Test func deleteAndQuitClosesSettingsThenAsksTheHostOnce() throws {
    let window = try #require(settings.window)
    let dialog = try #require(settings.showDataReset())
    var wasOpen: Bool?
    var hadSheet: Bool?
    host.onDataReset = {
      wasOpen = window.isVisible
      hadSheet = window.attachedSheet != nil
    }
    dialog.press(dialog.page.buttons[1])
    #expect(host.dataResetCount == 1)
    #expect(wasOpen == false)
    #expect(hadSheet == false)
    // It's answered: another press does nothing.
    dialog.press(dialog.page.buttons[1])
    #expect(host.dataResetCount == 1)
    // The host quits by itself, with no warning to pass.
    #expect(host.quitCount == 0)
  }

  @Test func theDialogDoesntStack() throws {
    let window = try #require(settings.window)
    defer { window.close() }
    let dialog = try #require(settings.showDataReset())
    #expect(settings.showDataReset() == nil)
    dialog.press(dialog.page.buttons[0])
    #expect(settings.dialogs?.showing == nil)
    let again = try #require(settings.showDataReset())
    again.press(again.page.buttons[0])
  }
}
