// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI
import Testing

@testable import ClairUI

@MainActor
final class ClairDialogTests {
  private var begun: [ClairDialog] = []
  private var ended: [ClairDialog] = []
  private var answers: [String] = []
  private var presenter: ClairDialogPresenter!

  init() {
    presenter = ClairDialogPresenter(
      host: .init(
        begin: { [unowned self] in begun.append($0) },
        end: { [unowned self] in ended.append($0) }))
  }

  private func dialog(_ title: String, buttons: [ClairDialogButton]? = nil) -> ClairDialog {
    ClairDialog(
      ClairDialogPage(
        title: title,
        buttons: buttons ?? [.init(title: "Cancel", role: .cancel), .init(title: "OK", role: .default)]))
  }

  private func show(_ dialog: ClairDialog) {
    presenter.show(dialog) { [unowned self] answer in answers.append("\(dialog.page.title) \(answer)") }
  }

  // MARK: Buttons

  @Test func rolesMapToEscAndReturn() {
    let cancel = ClairDialogButton(title: "Cancel", role: .cancel)
    let ok = ClairDialogButton(title: "OK", role: .default)
    #expect(cancel.shortcut == .cancelAction)
    #expect(cancel.keyLabel == "ESC")
    #expect(!cancel.isDefault)
    #expect(ok.shortcut == .defaultAction)
    #expect(ok.keyLabel == "↩")
    #expect(ok.isDefault)
    #expect(!ok.isDestructive)
  }

  @Test func destructiveDefaultIsMarkedDestructive() {
    let remove = ClairDialogButton(title: "Remove", role: .destructive)
    #expect(remove.isDestructive)
    #expect(remove.isDefault)
    #expect(remove.shortcut == .defaultAction)
  }

  /// add-data-reset D7: red, with no key to show or press, but it accepts.
  @Test func clickOnlyDestructiveTakesNoKey() {
    let delete = ClairDialogButton(title: "Delete and Quit", role: .destructiveClickOnly)
    #expect(delete.isDestructive)
    #expect(delete.isAccepting)
    #expect(!delete.isDefault)
    #expect(delete.shortcut == nil)
    #expect(delete.keyLabel == nil)
    #expect(delete.identifier == "clair.dialogDestructive")
  }

  @Test func clickOnlyDestructiveSitsLastAndAccepts() {
    let shown = dialog("A", buttons: clickOnlyButtons)
    #expect(ClairDialogRow(shown.page).trailing.map(\.button.title) == ["Cancel", "Delete"])
    show(shown)
    shown.press(shown.page.buttons[0])
    #expect(answers == ["A accepted"])
  }

  /// Delete first, so the row has to put it last.
  private var clickOnlyButtons: [ClairDialogButton] {
    [.init(title: "Delete", role: .destructiveClickOnly), .init(title: "Cancel", role: .cancel)]
  }

  private func key(_ characters: String, code: UInt16, in window: NSWindow) throws -> NSEvent {
    try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
        context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
  }

  /// Sends Return to a dialog's card, as a key press in its sheet is.
  private func pressReturn(in buttons: [ClairDialogButton]) throws {
    let shown = dialog("A", buttons: buttons)
    show(shown)
    let window = ClairDialogWindow(dialog: shown)
    window.orderFront(nil)
    defer { window.orderOut(nil) }
    window.contentView?.layoutSubtreeIfNeeded()
    let event = try key("\r", code: 36, in: window)
    if !window.performKeyEquivalent(with: event) {
      window.sendEvent(event)
    }
  }

  @Test func returnChoosesADefaultButtonButNotAClickOnlyOne() throws {
    try pressReturn(in: [.init(title: "Cancel", role: .cancel), .init(title: "Delete", role: .destructive)])
    #expect(answers == ["A accepted"])
    answers = []
    try pressReturn(in: clickOnlyButtons)
    #expect(!answers.contains("A accepted"))
  }

  /// add-link-rules D6: a page's leading button takes neither Esc nor
  /// Return, whatever its role.
  @Test func leadingButtonTakesNeitherKey() {
    var pressed = 0
    let leading = ClairDialogButton(title: "Add Rule", role: .default, action: { _ in pressed += 1 })
    #expect(leading.shortcut(isLeading: true) == nil)
    #expect(ClairDialogButton(title: "Always", role: .cancel).shortcut(isLeading: true) == nil)
    #expect(leading.shortcut(isLeading: false) == .defaultAction)
    let shown = ClairDialog(ClairDialogPage(title: "A", buttons: [.init(title: "Done", role: .default)], leadingButton: leading))
    show(shown)
    ClairDialogWindow(dialog: shown).cancelOperation(nil)
    #expect(pressed == 0)
    #expect(answers == [])
  }

  /// add-link-rules D6: Cancel turned into "Discard Changes" is red, keeps
  /// Esc and its place, and answers `.cancelled`.
  @Test func destructiveCancelKeepsEsc() {
    let discard = ClairDialogButton(title: "Discard Changes", role: .cancel, isDestructive: true)
    #expect(discard.isDestructive)
    #expect(!discard.isDefault)
    #expect(discard.shortcut == .cancelAction)
    #expect(discard.keyLabel == "ESC")
    #expect(discard.identifier == "clair.dialogCancel")
    let shown = dialog("Rules", buttons: [discard, .init(title: "Done", role: .default)])
    show(shown)
    ClairDialogWindow(dialog: shown).cancelOperation(nil)
    #expect(answers == ["Rules cancelled"])
  }

  @Test func pageWidthDefaultsToTheCards() {
    #expect(ClairDialogPage(title: "A", buttons: []).width == nil)
    #expect(ClairDialogView.contentWidth(forCardWidth: ClairDialogView.width) == ClairDialogView.contentWidth)
    let wide = ClairDialog(ClairDialogPage(title: "Link Rules", buttons: [], width: 640))
    let window = ClairDialogWindow(dialog: wide)
    #expect(window.frame.width == 640)
  }

  @Test func theCardWidensForButtonsThatDontFit() {
    // Short titles keep the card at its width…
    #expect(ClairDialogWindow(dialog: ClairDialog(QuitConfirmation.page(icon: nil))).frame.width == ClairDialogView.width)
    // …and titles too long for one row widen it, rather than wrapping
    // inside the buttons, keeping them all on one row.
    let long = String(repeating: "Lange Beschriftung ", count: 2)
    let page = ClairDialogPage(
      title: "A",
      buttons: [.init(title: long, role: .cancel), .init(title: long, role: .destructive)],
      leadingButton: .init(title: long, role: .cancel, action: { _ in }))
    let width = ClairDialogWindow(dialog: ClairDialog(page)).frame.width
    #expect(width > ClairDialogView.width)
  }

  @Test func leadingButtonAnswersOnlyThroughItsAction() {
    var pressed = 0
    let page = ClairDialogPage(
      title: "A", buttons: [.init(title: "Cancel", role: .cancel)],
      leadingButton: .init(title: "Always", role: .cancel, action: { _ in pressed += 1 }))
    let shown = ClairDialog(page)
    show(shown)
    shown.pressLeading()
    #expect(pressed == 1)
    #expect(answers == [])
    #expect(presenter.showing === shown)
    let silent = ClairDialog(ClairDialogPage(title: "B", buttons: [], leadingButton: .init(title: "X", role: .cancel)))
    silent.pressLeading()
    #expect(answers == [])
  }

  // MARK: Stepped dialogs (dialogs "Stepped dialogs")

  private func steppedPage(back: Bool, onBack: (@MainActor (ClairDialog) -> Void)? = nil) -> ClairDialogPage {
    ClairDialogPage(
      title: "Step", buttons: [.init(title: "Cancel", role: .cancel), .init(title: "Import", role: .default)],
      width: 520, isStepped: true, backButton: back ? .init(title: "Back", role: .cancel, action: onBack) : nil)
  }

  @Test func aMiddleStepPutsCancelLeadingAndBackBeforeTheDefault() {
    let row = ClairDialogRow(steppedPage(back: true))
    #expect(row.leading.map(\.button.title) == ["Cancel"])
    #expect(row.leading.map(\.kind) == [.keyed])
    #expect(row.leading.first?.button.shortcut == .cancelAction)
    #expect(row.trailing.map(\.button.title) == ["Back", "Import"])
    #expect(row.trailing.map(\.kind) == [.back, .keyed])
    #expect(row.trailing.last?.button.shortcut == .defaultAction)
  }

  @Test func theFirstStepHasNoBack() {
    let row = ClairDialogRow(steppedPage(back: false))
    #expect(row.leading.map(\.button.title) == ["Cancel"])
    #expect(row.trailing.map(\.button.title) == ["Import"])
  }

  @Test func anOrdinaryDialogKeepsItsButtonsTogether() {
    let row = ClairDialogRow(ClairDialogPage(title: "A", buttons: [.init(title: "Cancel", role: .cancel), .init(title: "OK", role: .default)]))
    #expect(row.leading.isEmpty)
    #expect(row.trailing.map(\.button.title) == ["Cancel", "OK"])
  }

  @Test func escClosesRatherThanGoingBack() {
    var backs = 0
    let shown = ClairDialog(steppedPage(back: true, onBack: { _ in backs += 1 }))
    show(shown)
    ClairDialogWindow(dialog: shown).cancelOperation(nil)
    #expect(backs == 0)
    #expect(answers == ["Step cancelled"])
  }

  @Test func backTakesNoKeyAndAnswersOnlyThroughItsAction() {
    var backs = 0
    let page = steppedPage(back: true, onBack: { _ in backs += 1 })
    // Back shows no key; Return stays the default button's.
    #expect(page.backButton?.shortcut(isLeading: true) == nil)
    let shown = ClairDialog(page)
    show(shown)
    shown.pressBack()
    #expect(backs == 1)
    #expect(answers == [])
    // Return presses the default button, not Back.
    shown.press(page.buttons[1])
    #expect(backs == 1)
    #expect(answers == ["Step accepted"])
  }

  @Test func theCardKeepsItsWidthFromStepToStep() {
    let shown = ClairDialog(steppedPage(back: false))
    let window = ClairDialogWindow(dialog: shown)
    #expect(window.frame.width == 520)
    shown.swap(to: steppedPage(back: true))
    #expect(ClairDialogWindow(dialog: shown).frame.width == 520)
  }

  @Test func containsFindsShownAndWaitingDialogs() {
    show(dialog("A"))
    show(dialog("B"))
    #expect(presenter.contains { $0.page.title == "A" })
    #expect(presenter.contains { $0.page.title == "B" })
    #expect(!presenter.contains { $0.page.title == "C" })
  }

  // MARK: Quit confirmation (native-quit-confirmation)

  @Test func quitDialogIsWordedAndLaidOutAsDias() {
    let page = QuitConfirmation.page(icon: nil)
    #expect(page.title == "Are you sure you want to quit Clair?")
    #expect(page.message == "You may lose unsaved work in your tabs.")
    #expect(page.leadingButton?.title == "Always quit")
    #expect(page.buttons.map(\.title) == ["Cancel", "Quit"])
    #expect(page.buttons.map(\.role) == [.cancel, .destructive])
  }

  @Test func quitDialogAnswers() {
    let host = FakeHost()
    QuitConfirmation.show(on: presenter, host: host, icon: nil)
    // A second Cmd+Q while it shows adds nothing.
    QuitConfirmation.show(on: presenter, host: host, icon: nil)
    #expect(begun.count == 1)
    presenter.showing?.answer(.cancelled)
    #expect(host.quitCount == 0)
    #expect(host.warnsBeforeQuitting)

    QuitConfirmation.show(on: presenter, host: host, icon: nil)
    presenter.showing?.answer(.accepted)
    #expect(host.quitCount == 1)
    #expect(host.warnsBeforeQuitting)

    QuitConfirmation.show(on: presenter, host: host, icon: nil)
    presenter.showing?.pressLeading()
    #expect(host.quitCount == 2)
    #expect(!host.warnsBeforeQuitting)
  }

  @Test func disabledDefaultHasNoReturn() {
    let ok = ClairDialogButton(title: "OK", role: .default, isEnabled: false)
    #expect(ok.shortcut == nil)
    let remove = ClairDialogButton(title: "Remove", role: .destructive, isEnabled: false)
    #expect(remove.shortcut == nil)
  }

  @Test func pressingButtonsAnswersWithTheirRole() {
    let first = dialog("A")
    show(first)
    first.press(first.page.buttons[1])
    let second = dialog("B")
    show(second)
    second.press(second.page.buttons[0])
    #expect(answers == ["A accepted", "B cancelled"])
    #expect(ended.map(\.page.title) == ["A", "B"])
  }

  @Test func disabledButtonDoesNothing() {
    let shown = dialog("A", buttons: [.init(title: "OK", role: .default, isEnabled: false)])
    show(shown)
    shown.press(shown.page.buttons[0])
    #expect(answers == [])
    #expect(presenter.showing === shown)
  }

  // MARK: Presenter

  @Test func secondRequestWaitsForTheFirst() {
    let first = dialog("A")
    show(first)
    show(dialog("B"))
    #expect(begun.map(\.page.title) == ["A"])
    first.answer(.accepted)
    #expect(begun.map(\.page.title) == ["A", "B"])
    #expect(presenter.showing === begun[1])
  }

  @Test func answersOnce() {
    let shown = dialog("A")
    show(shown)
    shown.answer(.accepted)
    shown.answer(.cancelled)
    #expect(answers == ["A accepted"])
    #expect(ended.count == 1)
  }

  @Test func dismissedDialogIsNotAnswered() {
    let first = dialog("A")
    let second = dialog("B")
    let third = dialog("C")
    show(first)
    show(second)
    show(third)
    presenter.dismiss(second)
    presenter.dismiss(first)
    #expect(ended.map(\.page.title) == ["A"])
    first.answer(.accepted)
    #expect(answers == [])
    // The next one still waiting takes its place.
    #expect(begun.map(\.page.title) == ["A", "C"])
  }

  @Test func cancelAllCancelsEveryPendingRequest() {
    show(dialog("A"))
    show(dialog("B"))
    presenter.cancelAll()
    #expect(ended.map(\.page.title) == ["A"])
    #expect(answers == ["A cancelled", "B cancelled"])
    #expect(begun.count == 1)
    #expect(presenter.showing == nil)
  }

  @Test func completionCanAskAgain() {
    let first = dialog("A")
    presenter.show(first) { [unowned self] _ in show(dialog("Again")) }
    first.answer(.accepted)
    #expect(begun.map(\.page.title) == ["A", "Again"])
  }

  // MARK: Swapping content

  @Test func swapsContentAndReturns() {
    let shown = dialog("Manage")
    show(shown)
    shown.swap(
      to: ClairDialogPage(
        title: "Delete?",
        buttons: [
          .init(title: "Cancel", role: .cancel, action: { $0.swapBack() }),
          .init(title: "Delete", role: .destructive, action: { $0.swapBack() }),
        ]))
    #expect(shown.page.title == "Delete?")
    shown.press(shown.page.buttons[0])
    #expect(shown.page.title == "Manage")
    #expect(answers == [])
    shown.swapBack()
    #expect(shown.page.title == "Manage")
  }

  @Test func updateChangesTheShownPage() {
    let shown = dialog("Name", buttons: [.init(title: "OK", role: .default, isEnabled: false)])
    shown.update { $0.buttons[0].isEnabled = true }
    #expect(shown.page.buttons[0].shortcut == .defaultAction)
  }

  // MARK: The sheet

  @Test func sheetIsClearAndBorderless() {
    let window = ClairDialogWindow(dialog: dialog("A"))
    #expect(window.styleMask == .borderless)
    #expect(!window.isOpaque)
    #expect(window.backgroundColor == .clear)
    #expect(window.canBecomeKey)
    #expect(window.title == "A")
    #expect(window.accessibilityTitle() == "A")
    #expect(window.frame.width == ClairDialogView.width)
  }

  @Test func escCancelsThroughTheWindow() {
    let shown = dialog("A")
    show(shown)
    ClairDialogWindow(dialog: shown).cancelOperation(nil)
    #expect(answers == ["A cancelled"])
  }

  /// A control in a key view loop, as SwiftUI's key view for a button is,
  /// whatever the Mac's keyboard navigation setting.
  private final class KeyView: NSView {
    override var canBecomeKeyView: Bool { true }
    override var acceptsFirstResponder: Bool { true }
  }

  /// A card whose key view loop runs through `count` controls in order, as
  /// SwiftUI's reading order does.
  private func card(keyViews count: Int) -> (card: NSView, keyViews: [NSView]) {
    let card = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
    let keyViews = (0..<count).map { _ in KeyView(frame: NSRect(x: 0, y: 0, width: 80, height: 30)) }
    keyViews.forEach(card.addSubview)
    for (view, next) in zip([card] + keyViews, keyViews + [card]) {
      view.nextKeyView = next
    }
    return (card, keyViews)
  }

  @Test func theDefaultButtonIsTheLastKeyView() {
    let (card, keyViews) = card(keyViews: 3)
    let page = ClairDialogPage(
      title: "Quit", buttons: [.init(title: "Cancel", role: .cancel), .init(title: "Quit", role: .destructive)],
      leadingButton: .init(title: "Always quit", role: .cancel))
    #expect(ClairDialogWindow.defaultKeyView(in: card, page: page) === keyViews[2])
  }

  /// add-data-reset D7: Cancel, the one before it, takes the focus.
  @Test func theFocusStartsOnCancelBesideAClickOnlyButton() {
    let (card, keyViews) = card(keyViews: 2)
    let page = dialog("A", buttons: clickOnlyButtons).page
    #expect(ClairDialogWindow.firstKeyView(in: card, page: page) === keyViews[0])
    let window = ClairDialogWindow(dialog: ClairDialog(page))
    window.contentView = card
    window.initialFirstResponder = card
    #expect(window.initialFirstResponder === keyViews[0])
    // A default button still takes it.
    #expect(ClairDialogWindow.firstKeyView(in: card, page: dialog("B").page) === keyViews[1])
  }

  @Test func noDefaultKeyViewWithoutAnEnabledDefaultButton() {
    let (card, _) = card(keyViews: 2)
    let disabled = ClairDialogPage(
      title: "A", buttons: [.init(title: "Cancel", role: .cancel), .init(title: "OK", role: .default, isEnabled: false)])
    let cancelOnly = ClairDialogPage(title: "A", buttons: [.init(title: "Cancel", role: .cancel)])
    #expect(ClairDialogWindow.defaultKeyView(in: card, page: disabled) == nil)
    #expect(ClairDialogWindow.defaultKeyView(in: card, page: cancelOnly) == nil)
    #expect(ClairDialogWindow.lastKeyView(in: NSView()) == nil)
  }

  @Test func aFieldKeepsTheFocusFromTheDefaultButton() {
    let (card, _) = card(keyViews: 2)
    card.addSubview(NSTextField(string: ""))
    #expect(ClairDialogWindow.defaultKeyView(in: card, page: dialog("A").page) == nil)
  }

  /// The window asks as it orders in, once SwiftUI has made the key views,
  /// after AppKit has stored the card as the initial first responder.
  @Test func theWindowStartsOnTheDefaultButton() {
    let window = ClairDialogWindow(dialog: dialog("A"))
    let (card, keyViews) = card(keyViews: 2)
    window.contentView = card
    window.initialFirstResponder = card
    #expect(window.initialFirstResponder === keyViews[1])
  }

  @Test func withoutADefaultButtonTheWindowKeepsAppKitsChoice() {
    let window = ClairDialogWindow(dialog: dialog("A", buttons: [.init(title: "Close", role: .cancel)]))
    let (card, _) = card(keyViews: 2)
    window.contentView = card
    window.initialFirstResponder = card
    #expect(window.initialFirstResponder === card)
  }

  @Test func firstFieldGetsFocus() {
    var page = ClairDialogPage(title: "Name", buttons: [.init(title: "OK", role: .default)])
    page.content = AnyView(TextField("Name", text: .constant("")))
    let window = ClairDialogWindow(dialog: ClairDialog(page))
    window.contentView?.layoutSubtreeIfNeeded()
    window.focusFirstField()
    let editor = window.firstResponder as? NSTextView
    #expect((editor?.delegate as? NSTextField) != nil)
  }
}
