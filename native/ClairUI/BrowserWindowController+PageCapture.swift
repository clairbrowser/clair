// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// Capture Full Page: asks the engine for the picture, covers the page while
/// the engine scrolls through it, and opens the picture in Preview. The capture
/// goes on with its tab, which another window may take, as when this one
/// closes: nothing that ends it needs the window that started it.
extension BrowserWindowController {
  static let capturingNoticeID = "clair.capturingPage"
  static let captureFailedNoticeID = "clair.captureFailed"

  func captureFullPage(of tabID: TabID) {
    let tab = tabID == model.activeTabID ? model.activeTab : model.allTabs.first { $0.tabID == tabID }
    guard let browser, let tab, model.canCaptureFullPage(tab) else { return }
    let file: URL
    do {
      file = try PageCaptureLogic.makeFile(named: PageCaptureLogic.fileName(for: tab, at: .now))
    } catch {
      NativeLayer.logger.error("No folder for a captured page: \(error.localizedDescription)")
      showCaptureFailed()
      return
    }
    let captures = model.pageCaptures
    captures.begin(tabID)
    followPageCapture()
    browser.captureFullPage(
      of: tabID, to: file,
      cover: { [weak self] picture in
        captures.setCover(picture)
        // Now, not a turn later: the page scrolls next.
        self?.followPageCapture()
      },
      completion: { [weak self] result in
        let window = Self.window(holding: tabID, startedIn: self)
        captures.end()
        self?.followPageCapture()
        Self.captureEnded(result, file: file, captures: captures, window: window)
      })
  }

  /// The window a capture's notices and dialog belong to: the one that has its
  /// tab now, or else the one it started in, or any.
  private static func window(holding tabID: TabID, startedIn starter: BrowserWindowController?) -> BrowserWindowController? {
    if starter?.browser?.pageView(for: tabID) != nil { return starter }
    return holding(tabID) ?? (starter?.browser != nil ? starter : main)
  }

  /// Shows what a running capture means for this window, if it has the tab: the
  /// page covered in the card that shows it, the notice, and no find, whose
  /// matches scroll the page. Called as the capture or the pages shown change.
  func followPageCapture() {
    let capture = model.pageCaptures.running
    let page = capture.flatMap { browser?.pageView(for: $0.tabID) }
    let cards = [pageArea.card, pageArea.secondCard]
    let hadKeyboard = cards.contains { $0.coverHasKeyboard }
    for card in cards { card.cover(page, with: capture?.cover) }
    if hadKeyboard, !cards.contains(where: { $0.coverHasKeyboard }) { returnKeyboardToPage() }
    guard let capture, page != nil else {
      noticedCapture = nil
      if model.notice.isShown, model.notice.notice?.identifier == Self.capturingNoticeID { model.notice.hide() }
      return
    }
    if noticedCapture != capture.id {
      // Once: a newer notice may take its place.
      noticedCapture = capture.id
      model.notice.show(Notice(text: PageCaptureLogic.capturing, isOngoing: true, identifier: Self.capturingNoticeID))
    }
    if model.find != nil, isActivePageCaptured { closeFind() }
  }

  /// Whether the active tab's page is being captured.
  var isActivePageCaptured: Bool {
    model.pageCaptures.running.map { $0.tabID == model.activeTabID } ?? false
  }

  private static func captureEnded(
    _ result: PageCaptureResult, file: URL, captures: PageCaptures, window: BrowserWindowController?
  ) {
    switch result {
    case .done:
      captures.opening = Task { [weak window] in
        await PageCaptureLogic.open(file, with: captures.opener) { window?.browser != nil ? window?.browserWindow : nil }
      }
    case .tabClosed:
      PageCaptureLogic.discard(file)
    default:
      PageCaptureLogic.discard(file)
      window?.showCaptureFailed()
    }
  }

  private func showCaptureFailed() {
    model.notice.show(Notice(text: PageCaptureLogic.failed, identifier: Self.captureFailedNoticeID))
  }
}
