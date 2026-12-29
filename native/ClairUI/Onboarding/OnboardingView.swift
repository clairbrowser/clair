// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI

/// Onboarding's window content: the screen, and its button row at the bottom,
/// as a stepped dialog's. Screens crossfade; with Reduce Motion they switch.
struct OnboardingView: View {
  let model: OnboardingModel
  let icon: NSImage
  let words: [WelcomeWords.Word]
  /// Asks for Safari's export with a file panel on the onboarding window.
  let chooseFile: @MainActor (ImportFlow) -> Void
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  static let size = CGSize(width: 640, height: 520)
  static let insets = ClairDialogView.insets
  /// The welcome's: its icon, word and Next stand in the window's middle.
  static let centeredInsets = EdgeInsets(
    top: insets.top, leading: (insets.leading + insets.trailing) / 2, bottom: insets.bottom,
    trailing: (insets.leading + insets.trailing) / 2)
  /// The location bar picker, about twice its size in Settings.
  static let pickerWidth: CGFloat = 460
  static let changeLater = String(
    localized: "You can change this later in Settings.", bundle: #bundle,
    comment: "Onboarding, privacy and location bar screens: the message under the title.")

  var body: some View {
    let step = model.flow.map { ImportStepContent.current(of: $0, chooseFile: chooseFile) }
    let buttons = OnboardingButtons.of(model, step: step)
    VStack(alignment: .leading, spacing: 0) {
      screen(step: step)
        .id(model.screen.name)
        .transition(.opacity)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      HStack(spacing: 8) {
        if buttons.isCentered {
          Spacer(minLength: 0)
          items(buttons.trailing)
          Spacer(minLength: 0)
        } else {
          items(buttons.leading)
          Spacer(minLength: buttons.leading.isEmpty ? 0 : 16)
          items(buttons.trailing)
        }
      }
      .frame(minHeight: 40)
    }
    .padding(buttons.isCentered ? Self.centeredInsets : Self.insets)
    .frame(width: Self.size.width, height: Self.size.height)
    .background(ClairDialogView.background(colorScheme))
    // The insets count from the window's top edge, under the transparent
    // title bar.
    .ignoresSafeArea()
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: model.screen.name)
    .accessibilityElement(children: .contain)
  }

  @ViewBuilder
  private func screen(step: ImportStepContent?) -> some View {
    switch model.screen {
    case .welcome:
      VStack(spacing: 20) {
        Image(nsImage: icon)
          .resizable()
          .interpolation(.high)
          .aspectRatio(contentMode: .fit)
          .frame(width: 128, height: 128)
          .accessibilityHidden(true)
        WelcomeWordView(words: words)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    case .importing:
      if let step {
        VStack(alignment: .leading, spacing: 0) {
          title(step.title)
          if let message = step.message {
            self.message(message)
          }
          // The window doesn't grow as the dialog's card does: a step taller
          // than the room above the buttons, as one with many profiles,
          // scrolls.
          ScrollView(.vertical) {
            step.content
              .frame(width: ImportDialog.contentWidth, alignment: .leading)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
          .scrollBounceBehavior(.basedOnSize)
          .padding(.top, 9)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
    case .privacy:
      VStack(alignment: .leading, spacing: 0) {
        title(
          String(
            localized: "Block ads and trackers?", bundle: #bundle,
            comment: """
              Onboarding, privacy screen: its title, above the switches that block ads, trackers and cookie banners.
              """))
        message(Self.changeLater)
        PrivacyCard(model: model.contentBlocking)
          .padding(.top, 28)
      }
    case .locationBar:
      VStack(alignment: .leading, spacing: 0) {
        title(
          String(
            localized: "Where do you want the location bar?", bundle: #bundle,
            comment: "Onboarding, last screen: its title, above the choice between a toolbar and the sidebar."))
        message(Self.changeLater)
        LocationBarPicker(showsToolbar: Self.showsToolbar(of: model))
          .frame(width: Self.pickerWidth)
          .frame(maxWidth: .infinity)
          .padding(.top, 28)
      }
    }
  }

  /// The picker's binding: the model's choice, which writes the setting.
  static func showsToolbar(of model: OnboardingModel) -> Binding<Bool> {
    Binding(get: { model.showsToolbar }, set: { model.showsToolbar = $0 })
  }

  private func title(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 18, weight: .semibold))
      .lineSpacing(1.5)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityAddTraits(.isHeader)
      .accessibilityIdentifier("clair.onboarding.title")
  }

  private func message(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 14))
      .foregroundStyle(Color(nsColor: ClairDialogView.secondaryTextColor))
      .fixedSize(horizontal: false, vertical: true)
      .padding(.top, 8)
  }

  private func items(_ items: [OnboardingButtons.Item]) -> some View {
    // By identifier, not place: a button that went on from the last screen's
    // disabled one, which has no key, never got its own.
    ForEach(items, id: \.identifier) { item in
      ClairDialogButtonView(button: item.button, isLeading: item.kind != .keyed, identifier: item.identifier) {
        item.press()
      }
    }
  }
}

/// Settings › Privacy's card on onboarding's own background, which a grouped
/// form would cover.
private struct PrivacyCard: View {
  let model: ContentBlockingModel
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    VStack(spacing: 0) {
      ForEach(ContentBlockingCategory.allCases, id: \.self) { category in
        if category != ContentBlockingCategory.allCases.first {
          Divider().padding(.horizontal, 12)
        }
        ContentBlockingRow(category: category, model: model)
          .font(.system(size: 13))
          .padding(.horizontal, 12)
          .frame(height: 44)
      }
    }
    .background(
      RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ClairDialogView.listBackground(colorScheme)))
    .accessibilityElement(children: .contain)
  }
}
