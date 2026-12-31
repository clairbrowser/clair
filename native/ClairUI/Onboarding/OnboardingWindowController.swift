// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// Onboarding's window: titled for VoiceOver, with its title bar transparent
/// and no close, minimise or zoom button, not resizable, centred and movable
/// by its background. It isn't a browser window, so
/// `BrowserWindowController.main` and the window list ignore it.
final class OnboardingWindow: NSWindow {
  /// What Esc does on the screen showing, if anything.
  var escape: (@MainActor () -> Void)?

  init(content: NSView) {
    super.init(
      contentRect: NSRect(origin: .zero, size: OnboardingView.size), styleMask: [.titled, .fullSizeContentView],
      backing: .buffered, defer: false)
    titlebarAppearsTransparent = true
    titleVisibility = .hidden
    isMovableByWindowBackground = true
    isReleasedWhenClosed = false
    collectionBehavior.insert(.fullScreenNone)
    identifier = NSUserInterfaceItemIdentifier("clair.onboarding")
    setAccessibilityIdentifier("clair.onboarding")
    contentView = content
    // The frame, title bar included: the content runs under the transparent
    // title bar, so the window is the view's size.
    setFrame(NSRect(origin: .zero, size: OnboardingView.size), display: false)
    center()
  }

  /// Esc when no control took it, as on the summary, whose Continue it
  /// chooses.
  override func cancelOperation(_ sender: Any?) {
    MainActor.assumeIsolated { escape?() }
  }
}

/// Shows onboarding when the engine asks (`+showOnboarding`), brings it
/// forward when it asks again, and closes it on Get Started, before the
/// engine opens the first browser window.
@MainActor
final class OnboardingWindowController {
  static let windowTitle = String(
    localized: "Welcome to Clair", bundle: #bundle,
    comment: "Onboarding: the window's title, which isn't shown but VoiceOver reads.")

  private let host: any ClairHost
  private let contentBlocking: ContentBlockingModel
  private let environment: () -> ImportEnvironment
  private let applySettings: @MainActor (ClairSettings) -> Void
  private(set) var window: OnboardingWindow?
  private(set) var model: OnboardingModel?
  /// The dialogs on the window: the filter lists, and the import's question
  /// about an ad blocker.
  private var dialogs: ClairDialogPresenter?
  /// Runs when Get Started has closed the window, before the engine opens
  /// the first browser window.
  var onFinish: (@MainActor () -> Void)?

  init(
    host: any ClairHost, contentBlocking: ContentBlockingModel,
    environment: @escaping () -> ImportEnvironment = { .current },
    applySettings: @escaping @MainActor (ClairSettings) -> Void = { _ in }
  ) {
    self.host = host
    self.applySettings = applySettings
    self.contentBlocking = contentBlocking
    self.environment = environment
  }

  /// Whether onboarding shows: from the engine's first call until Get
  /// Started. Menus and the update controller hold back while it does.
  var isShowing: Bool { model.map { !$0.isFinished } ?? false }

  /// Shows the window, or brings it forward.
  func show() {
    if let window, isShowing {
      NSApplication.shared.activate()
      window.makeKeyAndOrderFront(nil)
      return
    }
    let host = self.host
    let environment = self.environment
    let applySettings = self.applySettings
    // The import's flow, its access panels on the onboarding window.
    let model = OnboardingModel(host: host, contentBlocking: contentBlocking) { [weak self] in
      let flow = ImportFlow(host: host, environment: environment(), applySettings: applySettings)
      flow.requestAccess = { folder, source, done in
        ImportDialog.requestAccess(to: folder, of: source, on: self?.window, done: done)
      }
      flow.confirmAdBlocker = { answer in
        guard let dialogs = self?.dialogs else { return }
        AdBlockerQuestion.show(on: dialogs, answer: answer)
      }
      return flow
    }
    model.onFinish = { [weak self] in self?.close() }
    self.model = model
    let view = OnboardingView(
      model: model, icon: NSApplication.shared.applicationIconImage, words: WelcomeWords.current,
      chooseFile: { [weak self] flow in ImportDialog.chooseFile(for: flow, on: self?.window) })
    let hosting = NSHostingView(rootView: view)
    // The window's frame is the view's size; the view doesn't add the title
    // bar's height to it.
    hosting.sizingOptions = []
    let window = OnboardingWindow(content: hosting)
    window.title = Self.windowTitle
    window.escape = { [weak self] in self?.pressEscape() }
    self.window = window
    // With no info buttons: no page can open while onboarding shows.
    let dialogs = ClairDialogPresenter(window: window)
    self.dialogs = dialogs
    model.customizeBlocking = { [contentBlocking] in
      BlockListsDialog.show(on: dialogs, model: contentBlocking, openHomePage: nil)
    }
    NSApplication.shared.activate()
    window.makeKeyAndOrderFront(nil)
  }

  private func pressEscape() {
    guard let model else { return }
    let step = model.flow.map { ImportStepContent.current(of: $0, chooseFile: { _ in }) }
    OnboardingButtons.of(model, step: step).escape?()
  }

  private func close() {
    window?.orderOut(nil)
    window?.close()
    window = nil
    dialogs = nil
    onFinish?()
  }
}
