// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI
import UniformTypeIdentifiers

// The import's step views, which the import dialog and onboarding both draw.

// MARK: Step 1: choosing a browser

/// The browser cards, two per row: the app icon at 40 pt, its name and a
/// trailing radio; the selected card's border in the accent colour.
struct SourceCards: View {
  @Bindable var flow: ImportFlow
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    LazyVGrid(columns: columns, spacing: 10) {
      ForEach(Array(flow.sources.enumerated()), id: \.offset) { index, source in
        card(source, selected: index == flow.selectedIndex)
          .contentShape(Rectangle())
          .onTapGesture { flow.selectedIndex = index }
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(source.name)
          .accessibilityAddTraits(.isButton)
          .accessibilityAddTraits(index == flow.selectedIndex ? .isSelected : [])
          .accessibilityIdentifier("clair.importSource.\(source.id)")
          .accessibilityAction { flow.selectedIndex = index }
      }
    }
    .padding(.top, 8)
  }

  private func card(_ source: any ImportSource, selected: Bool) -> some View {
    let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
    return HStack(spacing: 12) {
      Image(nsImage: source.icon)
        .resizable()
        .interpolation(.high)
        .frame(width: 40, height: 40)
      Text(source.name)
        .font(.system(size: 14, weight: .medium))
      Spacer(minLength: 4)
      Image(systemName: selected ? "largecircle.fill.circle" : "circle")
        .font(.system(size: 15))
        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
    }
    .padding(.horizontal, 14)
    .frame(height: 64)
    .background(shape.fill(ClairDialogView.listBackground(colorScheme)))
    .overlay(
      shape.strokeBorder(
        selected ? Color.accentColor : (colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.1)),
        lineWidth: selected ? 2 : 1))
  }
}

// MARK: Step 2: what comes over, and where

struct DetailsView: View {
  @Bindable var flow: ImportFlow
  let chooseFile: @MainActor () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      if flow.needsFile {
        FileInstructions(flow: flow, chooseFile: chooseFile)
      } else {
        if let note = flow.privacyNote {
          Text(note)
            .font(.system(size: 13))
            .foregroundStyle(Color(nsColor: ClairDialogView.secondaryTextColor))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("clair.importPrivacyNote")
        }
        // What comes over on the left, the profiles to import on the right.
        HStack(alignment: .top, spacing: 16) {
          ItemsList(flow: flow)
            .frame(width: 180, alignment: .leading)
          ProfileChecklist(flow: flow)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        if let notice = flow.quitNotice {
          Label(notice, systemImage: "exclamationmark.circle")
            .font(.system(size: 13, weight: .medium))
            .accessibilityIdentifier("clair.importQuitNotice")
        }
      }
    }
    .padding(.top, 4)
  }
}

/// What the source brings, one per line with its icon, with no counts and
/// nothing to leave out but Clair's settings.
struct ItemsList: View {
  @Bindable var flow: ImportFlow
  @Environment(\.colorScheme) private var colorScheme

  static let replacesSettings = String(
    localized: "Replaces your current settings", bundle: #bundle,
    comment: """
      The import dialog, importing a file Clair exported: under the Settings checkbox, what ticking it does. No full \
      stop.
      """)

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      ForEach(flow.source.items, id: \.self) { kind in
        if kind == .settings {
          settings
        } else {
          ItemLabel(text: kind.title, symbol: kind.symbol, identifier: "clair.importItem.\(kind.rawValue)")
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(12)
    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ClairDialogView.listBackground(colorScheme)))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("clair.importItems")
  }

  private var settings: some View {
    VStack(alignment: .leading, spacing: 2) {
      Toggle(isOn: $flow.importsSettings) {
        // In line with the other items' texts, whose symbols are wider than
        // the checkbox.
        Text(ImportItemKind.settings.title)
          .font(.system(size: 13))
          .padding(.leading, 4)
      }
      .toggleStyle(.checkbox)
      .accessibilityHint(flow.saysSettingsAreReplaced ? Self.replacesSettings : "")
      .accessibilityIdentifier("clair.importItem.settings")
      if flow.saysSettingsAreReplaced {
        Text(Self.replacesSettings)
          .font(.system(size: 11))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.leading, 26)
          .accessibilityHidden(true)
      }
    }
  }
}

/// An item with its symbol in a fixed-width column, so the texts line up.
struct ItemLabel: View {
  let text: String
  let symbol: String
  var identifier = ""

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: symbol)
        .frame(width: 18)
        .accessibilityHidden(true)
      Text(text)
        .accessibilityIdentifier(identifier)
    }
    .font(.system(size: 13))
  }
}

/// The source's profiles, each with a checkbox (browser-import "Choosing
/// profiles"); a long name wraps.
struct ProfileChecklist: View {
  @Bindable var flow: ImportFlow

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ForEach(Array(flow.rows.enumerated()), id: \.offset) { index, row in
        Toggle(
          isOn: Binding(get: { flow.rows[index].isTicked }, set: { flow.setTicked($0, profileAt: index) })
        ) {
          Text(row.profile.name)
            .font(.system(size: 13, weight: .medium))
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(.checkbox)
        .accessibilityIdentifier("clair.importProfile.\(index)")
      }
    }
  }
}

/// The ticked profiles' store extensions, each with a checkbox, ticked unless
/// it blocks ads, which a triangle says (browser-import "Choosing extensions"
/// and "Ad blocking extensions").
struct ExtensionsList: View {
  @Bindable var flow: ImportFlow
  @FocusState private var focusedID: String?
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ScrollViewReader { scroller in
        ScrollView {
          VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(flow.extensionRows.enumerated()), id: \.offset) { index, row in
              HStack(spacing: 6) {
                Toggle(
                  isOn: Binding(
                    get: { flow.extensionRows[index].isTicked }, set: { flow.setTicked($0, extensionAt: index) })
                ) {
                  Text(row.extensionInfo.name)
                    .font(.system(size: 13))
                    .lineLimit(1)
                }
                .toggleStyle(.checkbox)
                .focused($focusedID, equals: row.extensionInfo.id)
                .accessibilityIdentifier("clair.importExtension.\(row.extensionInfo.id)")
                if row.isAdBlocker {
                  Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .help(AdBlockerQuestion.title)
                    .accessibilityLabel(AdBlockerQuestion.title)
                    .accessibilityIdentifier("clair.importAdBlocker.\(row.extensionInfo.id)")
                }
              }
              .id(row.extensionInfo.id)
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(12)
        }
        .frame(maxHeight: 220)
        .fixedSize(horizontal: false, vertical: true)
        .background(
          RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ClairDialogView.listBackground(colorScheme)))
        // Back from the question about an ad blocker, to its row.
        .onAppear {
          guard let id = flow.askedExtensionID else { return }
          scroller.scrollTo(id, anchor: .center)
          // Once the card has laid the list out, as its default button's focus.
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { focusedID = id }
        }
      }
      if let notice = flow.quitNotice {
        Label(notice, systemImage: "exclamationmark.circle")
          .font(.system(size: 13, weight: .medium))
          .accessibilityIdentifier("clair.importQuitNotice")
      }
    }
    .padding(.top, 4)
  }
}

/// How to export Safari's data (Dia's steps, in Clair's words).
nonisolated enum SafariInstructions {
  static let intro = String(
    localized: "Open Safari and follow these steps to import your bookmarks and history.", bundle: #bundle,
    comment: "Import from Safari: the text above the numbered steps for exporting Safari's data.")
  static let steps = [
    String(
      localized: "Open Safari.", bundle: #bundle,
      comment: "Import from Safari: step 1 of exporting Safari's data."),
    String(
      localized: "Choose File › Export Browsing Data to File…", bundle: #bundle,
      comment: "Import from Safari: step 2 of exporting Safari's data. Use Safari's own menu names in your language."),
    String(
      localized: "Click Download and save the file.", bundle: #bundle,
      comment:
        "Import from Safari: step 3 of exporting Safari's data. Use the name of Safari's button in your language."),
    String(
      localized: "Upload the .zip file to Clair.", bundle: #bundle,
      comment: "Import from Safari: step 4 of exporting Safari's data, using the drop area below the steps."),
  ]
  static let panelMessage = String(
    localized: "Choose the .zip Safari exported, or the folder it unpacks to.", bundle: #bundle,
    comment: "Import from Safari: the message of the file panel that picks Safari's exported browsing data.")
}

/// How to get the file the source needs, and the area that takes it.
struct FileInstructions: View {
  @Bindable var flow: ImportFlow
  let chooseFile: @MainActor () -> Void
  @State private var isTargeted = false

  private var words: ImportFileWords { flow.source.fileWords ?? ImportFileWords(intro: "", panelMessage: "") }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(words.intro)
        .font(.system(size: 13))
        .foregroundStyle(Color(nsColor: ClairDialogView.secondaryTextColor))
        .fixedSize(horizontal: false, vertical: true)
      if !words.steps.isEmpty {
        VStack(alignment: .leading, spacing: 6) {
          ForEach(Array(words.steps.enumerated()), id: \.offset) { index, step in
            HStack(alignment: .firstTextBaseline, spacing: 8) {
              Text(
                "\(index + 1).", bundle: #bundle,
                comment:
                  "Import from Safari or Clair: the number in front of each export step. The placeholder is the step's number."
              )
              .monospacedDigit()
              .foregroundStyle(.secondary)
              Text(step)
            }
            .font(.system(size: 13))
          }
        }
      }
      let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
      VStack(spacing: 6) {
        Image(systemName: "square.and.arrow.down")
          .font(.system(size: 22))
          .foregroundStyle(.secondary)
        Text(
          "Choose .zip file or drag it here", bundle: #bundle,
          comment: "Import from Safari or from Clair's own export: the area that takes the file, by a click or a drop."
        )
        .font(.system(size: 13, weight: .medium))
        if let error = flow.fileError {
          Text(error)
            .font(.system(size: 12))
            .foregroundStyle(Color(nsColor: .systemRed))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("clair.importFileError")
        }
      }
      .padding(16)
      .frame(maxWidth: .infinity, minHeight: 96)
      .background(shape.fill(isTargeted ? Color.accentColor.opacity(0.12) : Color.clear))
      .overlay(shape.strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])).foregroundStyle(.secondary))
      // Clicking it chooses the file, as Choose File… does.
      .contentShape(shape)
      .onTapGesture { chooseFile() }
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { chooseFile() }
      .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
        guard let provider = providers.first else { return false }
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
          guard let url else { return }
          Task { @MainActor in flow.chooseFile(url) }
        }
        return true
      }
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("clair.importDropArea")
    }
  }
}

// MARK: Importing and the summary

struct ProgressStep: View {
  let flow: ImportFlow

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      ProgressView(value: flow.progress)
        .progressViewStyle(.linear)
        .accessibilityIdentifier("clair.importProgress")
      Text(flow.phaseText)
        .font(.system(size: 13))
        .foregroundStyle(Color(nsColor: ClairDialogView.secondaryTextColor))
    }
    .padding(.top, 8)
  }
}

/// Each count with its item's icon, or a dash for a kind that failed whole,
/// then a list of what failed (browser-import "What failed to come over").
struct SummaryView: View {
  let flow: ImportFlow
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      VStack(alignment: .leading, spacing: 8) {
        ForEach(Array(flow.summaryRows.enumerated()), id: \.offset) { _, row in
          ItemLabel(text: row.text, symbol: row.symbol, identifier: "clair.importCount")
        }
      }
      if !flow.failureRows.isEmpty {
        VStack(alignment: .leading, spacing: 6) {
          Text(ImportFlow.failuresTitle)
            .font(.system(size: 13, weight: .medium))
          // Scrolls only when it has to, and leaves the counts their room in
          // onboarding's window.
          ViewThatFits(in: .vertical) {
            failures
            ScrollView { failures }
          }
          .frame(maxHeight: 110)
          .fixedSize(horizontal: false, vertical: true)
          .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ClairDialogView.listBackground(colorScheme)))
        }
      }
    }
    .padding(.top, 4)
  }

  private var failures: some View {
    VStack(alignment: .leading, spacing: 6) {
      ForEach(Array(flow.failureRows.enumerated()), id: \.offset) { _, row in
        ItemLabel(text: row.text, symbol: row.symbol, identifier: "clair.importFailure")
          .lineLimit(1)
          .truncationMode(.middle)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
  }
}
