// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import SwiftUI

/// The Settings window's Privacy page: a switch for each category of content
/// blocking, and the button that opens their lists.
struct PrivacySettingsView: View {
  let model: ContentBlockingModel
  /// Opens the lists dialog on the Settings window.
  let customize: () -> Void

  static let heading = String(
    localized: "Content blocking", bundle: #bundle,
    comment: "Settings › Privacy: the heading above the switches that block ads, trackers and cookie banners.")
  static let customizeButton = String(
    localized: "Customize…", bundle: #bundle,
    comment: """
      Settings › Privacy and onboarding's privacy screen: the button that opens the dialog of filter lists, where \
      each can be turned on or off.
      """)

  var body: some View {
    Form {
      Section {
        ForEach(ContentBlockingCategory.allCases, id: \.self) { ContentBlockingRow(category: $0, model: model) }
      } header: {
        Text(Self.heading)
      } footer: {
        // Below the card at its trailing edge, as Dia's Advanced Settings.
        Button(Self.customizeButton, action: customize)
          .frame(maxWidth: .infinity, alignment: .trailing)
          .padding(.top, 4)
          .accessibilityIdentifier("clair.customizeBlocking")
      }
    }
    .formStyle(.grouped)
    .scrollDisabled(true)
    .frame(width: SettingsWindowController.width)
    .fixedSize(horizontal: false, vertical: true)
  }
}

/// A category, in Settings and in onboarding: its icon, as Dia's, its name, a
/// warning where it has one, and its switch.
struct ContentBlockingRow: View {
  let category: ContentBlockingCategory
  let model: ContentBlockingModel

  static let iconSize: CGFloat = 20

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: category.symbol)
        .font(.system(size: category.symbolSize, weight: .medium))
        .foregroundStyle(.white)
        .frame(width: Self.iconSize, height: Self.iconSize)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(category.color))
        .accessibilityHidden(true)
      // The switch has the name.
      Text(category.label)
        .accessibilityHidden(true)
      if let warning = category.warning {
        Image(systemName: "info.circle")
          .foregroundStyle(.secondary)
          .help(warning)
          .accessibilityLabel(warning)
          .accessibilityIdentifier("clair.blocking.\(category.rawValue).info")
      }
      Spacer(minLength: 8)
      Toggle(category.label, isOn: Binding(get: { model.isOn(category) }, set: { model.set(category, on: $0) }))
        .labelsHidden()
        .toggleStyle(.switch)
        .controlSize(.small)
        .accessibilityIdentifier("clair.blocking.\(category.rawValue)")
    }
  }
}

extension ContentBlockingCategory {
  var label: String {
    switch self {
    case .ads:
      String(
        localized: "Block ads", bundle: #bundle,
        comment: "Settings › Privacy and onboarding's privacy screen: the switch that blocks ads on websites.")
    case .trackers:
      String(
        localized: "Block trackers", bundle: #bundle,
        comment: """
          Settings › Privacy and onboarding's privacy screen: the switch that blocks what follows the user from one \
          website to another.
          """)
    case .cookieBanners:
      String(
        localized: "Block cookie banners", bundle: #bundle,
        comment: """
          Settings › Privacy and onboarding's privacy screen: the switch that hides websites' requests to accept \
          cookies.
          """)
    }
  }

  /// What the info icon beside the name says.
  var warning: String? {
    guard self == .cookieBanners else { return nil }
    return String(
      localized: "Blocking cookie banners may cause pages to load incorrectly", bundle: #bundle,
      comment: """
        Settings › Privacy and onboarding's privacy screen: the tooltip of the info icon beside “Block cookie \
        banners”.
        """)
  }

  /// SF Symbols has no cookie; a disc with chips is the nearest.
  var symbol: String {
    switch self {
    case .ads: "hand.raised.fill"
    case .trackers: "sunglasses.fill"
    case .cookieBanners: "circle.hexagongrid.circle.fill"
    }
  }

  var symbolSize: CGFloat {
    switch self {
    case .ads: 11
    case .trackers: 9
    case .cookieBanners: 14
    }
  }

  var color: Color {
    switch self {
    case .ads: .red
    case .trackers: .yellow
    case .cookieBanners: .orange
    }
  }
}
