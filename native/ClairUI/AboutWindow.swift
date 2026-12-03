// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// The text of the About window (design D13), from the app's Info.plist and the
/// engine versions Chromium reports.
struct AboutInfo: Equatable {
  static let name = "Clair"

  /// "Version 0.1.0 (123)": the Clair version and build number.
  let version: String
  /// The Chromium version websites see, then the ungoogled-chromium release.
  let engine: String
  /// Chromium writes it, localized, into InfoPlist.strings.
  let copyright: String?

  /// `value` looks up an Info.plist key, localized where the bundle localizes it.
  init(value: (String) -> Any?, chromiumVersion: String, ungoogledChromiumVersion: String) {
    let short = value("CFBundleShortVersionString") as? String ?? ""
    let build = value("CFBundleVersion") as? String ?? ""
    version =
      build.isEmpty
      ? String(
        localized: "Version \(short)", bundle: #bundle,
        comment: "About window. The placeholder is Clair's version number, such as 0.1.0.")
      : String(
        localized: "Version \(short) (\(build))", bundle: #bundle,
        comment: "About window. The placeholders are Clair's version number, such as 0.1.0, and its build number.")
    engine = String(
      localized: "Chromium Engine Version \(chromiumVersion)\n(ungoogled-chromium \(ungoogledChromiumVersion))",
      bundle: #bundle,
      comment: """
        About window, on two lines. The placeholders are the version of Chromium that websites see, such as \
        156.0.8078.79, and the ungoogled-chromium release, such as 156.0.8078.79-1. Keep "Chromium" and \
        "ungoogled-chromium" as they are.
        """)
    copyright = (value("NSHumanReadableCopyright") as? String).flatMap { $0.isEmpty ? nil : $0 }
  }

  init(bundle: Bundle, host: any ClairHost) {
    self.init(
      value: { bundle.object(forInfoDictionaryKey: $0) },
      chromiumVersion: host.chromiumVersion,
      ungoogledChromiumVersion: host.ungoogledChromiumVersion)
  }

  /// The credits and license line, with its links.
  var credits: AttributedString {
    AttributedString(
      localized: """
        Clair is made possible by the [Chromium](\(AboutLink.chromium.url.absoluteString)) open source project, \
        Chromium's [open source software](\(AboutLink.chromiumCredits.url.absoluteString)), as well as other \
        [open source software](\(AboutLink.otherCredits.url.absoluteString)). It's free software under the \
        [GPLv3](\(AboutLink.license.url.absoluteString)), with no warranty.
        """,
      bundle: #bundle,
      comment: """
        About window, below the version. Markdown: each [text](placeholder) is a link, whose placeholder is its \
        address. Keep each link around the words that name what it opens: the Chromium project, Chromium's \
        credits page, Clair's credits and the GPLv3 license. Keep "Clair", "Chromium" and "GPLv3" as they are.
        """)
  }
}

/// Where the About window's links go. They open in a Clair tab, through the host.
enum AboutLink: CaseIterable {
  case chromium
  case chromiumCredits
  case otherCredits
  case license

  var url: URL {
    switch self {
    case .chromium: URL(string: "https://www.chromium.org/")!
    case .chromiumCredits: URL(string: "chrome://credits/")!
    case .otherCredits: URL(string: "https://github.com/clairbrowser/clair/blob/main/README.md#license--branding")!
    case .license: URL(string: "https://www.gnu.org/licenses/gpl-3.0.html")!
    }
  }
}

struct AboutView: View {
  let info: AboutInfo
  let icon: NSImage

  var body: some View {
    VStack(spacing: 0) {
      Image(nsImage: icon)
        .resizable()
        .frame(width: 96, height: 96)
        .accessibilityHidden(true)
      Text(AboutInfo.name)
        .font(.title2.bold())
        .padding(.top, 6)
      Text(info.version)
        .padding(.top, 12)
      Text(info.engine)
      if let copyright = info.copyright {
        Text(copyright)
          .padding(.top, 12)
      }
      Text(info.credits)
        .padding(.top, 12)
    }
    .multilineTextAlignment(.center)
    .fixedSize(horizontal: false, vertical: true)
    .padding(.horizontal, 28)
    .padding(.top, 12)
    .padding(.bottom, 24)
    .frame(width: 420)
  }
}

/// The About window, which "About Clair" in the application menu opens instead
/// of Chromium's chrome://settings/help tab (design D13).
final class AboutWindowController: NSObject {
  /// Chromium's IDC_ABOUT, the application menu's About Clair item, found by
  /// its tag, since its title is in Chromium's language.
  static let menuTag = 40018
  static let windowTitle = String(
    localized: "About Clair", bundle: #bundle, comment: "The About window's title, which VoiceOver reads.")

  private let host: any ClairHost
  private let info: AboutInfo

  /// The one About window, once it has been opened. Closing only hides it.
  private(set) var window: NSWindow?

  init(host: any ClairHost, info: AboutInfo) {
    self.host = host
    self.info = info
  }

  /// Points Chromium's "About Clair", the first item of the application menu, at
  /// this window. If that item isn't where it's expected, it's left alone, so it
  /// still opens chrome://settings/help.
  @discardableResult
  func install(in mainMenu: NSMenu?) -> Bool {
    guard let item = mainMenu?.items.first?.submenu?.items.first(where: { $0.tag == Self.menuTag }) else {
      NativeLayer.logger.error("The application menu has no About item (IDC_ABOUT); leaving it to Chromium")
      return false
    }
    item.target = self
    item.action = #selector(choose)
    return true
  }

  /// Brings the About window to the front, opening it the first time.
  func show() {
    let window = self.window ?? makeWindow()
    NSApplication.shared.activate()
    window.makeKeyAndOrderFront(nil)
  }

  @objc private func choose() {
    show()
  }

  private func makeWindow() -> NSWindow {
    let host = self.host
    let view = AboutView(info: info, icon: NSApplication.shared.applicationIconImage)
      .environment(
        \.openURL,
        OpenURLAction { url in
          host.open(url)
          return .handled
        })
    let window = NSWindow(contentViewController: NSHostingController(rootView: view))
    window.styleMask = [.titled, .closable]
    window.title = Self.windowTitle
    window.titleVisibility = .hidden
    window.isReleasedWhenClosed = false
    window.center()
    self.window = window
    return window
  }
}
