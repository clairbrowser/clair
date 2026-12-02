// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// The import dialog (add-browser-import design D9): `ImportFlow`'s steps on
/// a stepped `ClairDialog`, its card the same width on every step.
@MainActor
enum ImportDialog {
  /// Wide enough for the second step's two columns.
  static let width: CGFloat = 560
  static var contentWidth: CGFloat { ClairDialogView.contentWidth(forCardWidth: width) }

  /// Shows the flow on `presenter`'s window. `chooseFile` asks for Safari's
  /// export with a file panel.
  @discardableResult
  static func show(
    _ flow: ImportFlow, on presenter: ClairDialogPresenter, chooseFile: @escaping @MainActor (ImportFlow) -> Void,
    completion: @escaping @MainActor () -> Void = {}
  ) -> ClairDialog {
    let dialog = ClairDialog(page(for: flow, chooseFile: chooseFile))
    follow(flow, in: dialog, chooseFile: chooseFile)
    presenter.show(dialog) { _ in completion() }
    return dialog
  }

  /// Keeps the card's title and buttons following the flow; its content
  /// views follow it themselves.
  private static func follow(
    _ flow: ImportFlow, in dialog: ClairDialog, chooseFile: @escaping @MainActor (ImportFlow) -> Void
  ) {
    withObservationTracking {
      _ = (flow.step, flow.title, flow.defaultButtonTitle, flow.detailsAction, flow.canProceed, flow.sources.count)
    } onChange: { [weak dialog, weak flow] in
      Task { @MainActor in
        guard let dialog, let flow, dialog.presenter != nil else { return }
        let buttonChanged =
          dialog.page.title != flow.title || dialog.page.buttons.last?.title != flow.defaultButtonTitle
        dialog.update { $0 = page(for: flow, chooseFile: chooseFile) }
        // A new step's default button, or a step's new one, as Choose File…
        // turning into Import, takes the keyboard focus, so its ring is
        // drawn around it rather than where the old button was.
        if buttonChanged {
          // Once SwiftUI has laid out the new step's buttons.
          Task { @MainActor in dialog.focusDefaultButton() }
        }
        follow(flow, in: dialog, chooseFile: chooseFile)
      }
    }
  }

  static func page(for flow: ImportFlow, chooseFile: @escaping @MainActor (ImportFlow) -> Void) -> ClairDialogPage {
    let cancel = ClairDialogButton(
      title: String(localized: "Cancel", bundle: #bundle, comment: "Button that closes a dialog without acting."),
      role: .cancel)
    switch flow.step {
    case .choose:
      return ClairDialogPage(
        title: flow.title, message: ImportFlow.chooseMessage, content: AnyView(SourceCards(flow: flow)),
        buttons: [
          cancel,
          ClairDialogButton(
            title: flow.defaultButtonTitle
              ?? String(
                localized: "Continue", bundle: #bundle,
                comment: "Import dialog, first step: the button that goes on to the browser's details."),
            role: .default, isEnabled: !flow.sources.isEmpty,
            action: { _ in flow.continueToDetails() }),
        ],
        width: width, isStepped: true)
    case .details, .extensions:
      let isDetails = flow.step == .details
      return ClairDialogPage(
        title: flow.title,
        message: isDetails ? (flow.needsSafariFile ? nil : ImportFlow.profilesMessage) : ImportFlow.extensionsMessage,
        content: isDetails
          ? AnyView(DetailsView(flow: flow, chooseFile: { chooseFile(flow) })) : AnyView(ExtensionsList(flow: flow)),
        buttons: [
          cancel,
          ClairDialogButton(
            title: flow.defaultButtonTitle
              ?? String(
                localized: "Import", bundle: #bundle,
                comment: "Import dialog: the button that starts importing from the other browser."),
            role: .default, isEnabled: flow.canProceed,
            action: { _ in
              if flow.detailsAction == .chooseFile {
                chooseFile(flow)
              } else {
                flow.proceed()
              }
            }),
        ],
        width: width, isStepped: true,
        backButton: ClairDialogButton(
          title: String(
            localized: "Back", bundle: #bundle, comment: "Import dialog: the button that returns to the previous step."),
          role: .cancel, action: { _ in flow.back() }))
    case .importing:
      return ClairDialogPage(title: flow.title, content: AnyView(ProgressStep(flow: flow)), buttons: [], width: width, isStepped: true)
    case .summary:
      return ClairDialogPage(
        title: flow.title, content: AnyView(SummaryView(flow: flow)),
        buttons: [
          ClairDialogButton(
            title: String(
              localized: "Done", bundle: #bundle, comment: "Button that closes a dialog, keeping its changes."),
            role: .default)
        ], width: width, escapePressesDefault: true,
        isStepped: true)
    }
  }

  /// Asks the user to allow access to a protected source's data folder (design
  /// D15), with an open panel on `window` opened on the folder, as Dia does:
  /// choosing it is what macOS takes as the user's consent.
  static func requestAccess(
    to folder: URL, of source: any ImportSource, on window: NSWindow?, done: @escaping @MainActor (Bool) -> Void
  ) {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = false
    panel.canCreateDirectories = false
    panel.directoryURL = folder
    panel.message = accessMessage(for: source)
    panel.prompt = String(
      localized: "Allow Access", bundle: #bundle,
      comment: """
        Import: the button of the folder panel that lets Clair read another browser's data. The panel's message \
        names this button.
        """)
    let finish: (NSApplication.ModalResponse) -> Void = { response in
      MainActor.assumeIsolated { done(response == .OK) }
    }
    if let window = window?.attachedSheet ?? window {
      panel.beginSheetModal(for: window, completionHandler: finish)
    } else {
      panel.begin(completionHandler: finish)
    }
  }

  /// The access panel's message (browser-import "Access to protected data").
  static func accessMessage(for source: any ImportSource) -> String {
    let name = source.id == "chrome" ? "Google Chrome" : source.name
    return String(
      localized: "Select “Allow Access” to let Clair access your \(name) data.", bundle: #bundle,
      comment: """
        Import: the message of the folder panel that lets Clair read another browser's data. The placeholder is \
        the browser's name, such as Google Chrome. “Allow Access” is the panel's button: use its translation.
        """)
  }

  /// Asks for Safari's export with an open panel on `window`.
  static func chooseSafariFile(for flow: ImportFlow, on window: NSWindow?) {
    let panel = NSOpenPanel()
    panel.canChooseFiles = true
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = false
    panel.allowedContentTypes = [.zip, .folder]
    panel.message = String(
      localized: "Choose the .zip Safari exported, or the folder it unpacks to.", bundle: #bundle,
      comment: "Import from Safari: the message of the file panel that picks Safari's exported browsing data.")
    let done: (NSApplication.ModalResponse) -> Void = { response in
      if response == .OK, let url = panel.url {
        flow.chooseSafariFile(url)
      }
    }
    if let window = window?.attachedSheet ?? window {
      panel.beginSheetModal(for: window, completionHandler: done)
    } else {
      panel.begin(completionHandler: done)
    }
  }
}

// MARK: Step 1: choosing a browser

/// The browser cards, two per row (design D9): the app icon at 40 pt, its name
/// and a trailing radio; the selected card's border in the accent colour.
private struct SourceCards: View {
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

private struct DetailsView: View {
  @Bindable var flow: ImportFlow
  let chooseFile: @MainActor () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      if flow.needsSafariFile {
        SafariInstructions(flow: flow, chooseFile: chooseFile)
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
          ItemsList(kinds: flow.source.items)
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
/// nothing to leave out.
private struct ItemsList: View {
  let kinds: [ImportItemKind]
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      ForEach(kinds, id: \.self) { kind in
        ItemLabel(text: kind.title, symbol: kind.symbol, identifier: "clair.importItem.\(kind.rawValue)")
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(12)
    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ClairDialogView.listBackground(colorScheme)))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("clair.importItems")
  }
}

/// An item with its symbol in a fixed-width column, so the texts line up.
private struct ItemLabel: View {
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
private struct ProfileChecklist: View {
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

/// The ticked profiles' store extensions, each with a checkbox, unticked
/// (browser-import "Choosing extensions").
private struct ExtensionsList: View {
  @Bindable var flow: ImportFlow
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          ForEach(Array(flow.extensionRows.enumerated()), id: \.offset) { index, row in
            Toggle(
              isOn: Binding(
                get: { flow.extensionRows[index].isTicked }, set: { flow.setTicked($0, extensionAt: index) })
            ) {
              Text(row.extensionInfo.name)
                .font(.system(size: 13))
                .lineLimit(1)
            }
            .toggleStyle(.checkbox)
            .accessibilityIdentifier("clair.importExtension.\(row.extensionInfo.id)")
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
      }
      .frame(maxHeight: 220)
      .fixedSize(horizontal: false, vertical: true)
      .background(
        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ClairDialogView.listBackground(colorScheme)))
      if let notice = flow.quitNotice {
        Label(notice, systemImage: "exclamationmark.circle")
          .font(.system(size: 13, weight: .medium))
          .accessibilityIdentifier("clair.importQuitNotice")
      }
    }
    .padding(.top, 4)
  }
}

/// Safari's export steps and the area that takes the file (design D6; Dia's
/// steps, in Clair's words).
private struct SafariInstructions: View {
  @Bindable var flow: ImportFlow
  let chooseFile: @MainActor () -> Void
  @State private var isTargeted = false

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

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(Self.intro)
        .font(.system(size: 13))
        .foregroundStyle(Color(nsColor: ClairDialogView.secondaryTextColor))
        .fixedSize(horizontal: false, vertical: true)
      VStack(alignment: .leading, spacing: 6) {
        ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(
              "\(index + 1).", bundle: #bundle,
              comment:
                "Import from Safari: the number in front of each export step. The placeholder is the step's number."
            )
            .monospacedDigit()
            .foregroundStyle(.secondary)
            Text(step)
          }
          .font(.system(size: 13))
        }
      }
      let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
      VStack(spacing: 6) {
        Image(systemName: "square.and.arrow.down")
          .font(.system(size: 22))
          .foregroundStyle(.secondary)
        Text(
          "Choose .zip file or drag it here", bundle: #bundle,
          comment: "Import from Safari: the area that takes Safari's exported data, by a click or a dropped file."
        )
        .font(.system(size: 13, weight: .medium))
        if let error = flow.safariError {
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
          Task { @MainActor in flow.chooseSafariFile(url) }
        }
        return true
      }
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("clair.importDropArea")
    }
  }
}

// MARK: Importing and the summary

private struct ProgressStep: View {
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

/// Each count with its item's icon; what wasn't imported isn't listed, since
/// the second step showed what comes over (browser-import "Importing and its
/// summary").
private struct SummaryView: View {
  let flow: ImportFlow

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      ForEach(Array(flow.summaryRows.enumerated()), id: \.offset) { _, row in
        ItemLabel(text: row.text, symbol: row.symbol, identifier: "clair.importCount")
      }
    }
    .padding(.top, 4)
  }
}

// MARK: The menu item

/// Clair › Import from Another Browser… (browser-import "Import menu item"):
/// the dialog on the frontmost window, on a new window when none is open,
/// and one dialog at a time.
@MainActor
final class ImportMenu: NSObject {
  static let title = String(
    localized: "Import from Another Browser…", bundle: #bundle,
    comment: "Application menu item that opens the dialog importing bookmarks, history and more from another browser.")

  let item = NSMenuItem(title: ImportMenu.title, action: #selector(choose), keyEquivalent: "")
  private let host: any ClairHost
  private let environment: () -> ImportEnvironment
  /// The dialog showing, and the window it shows on.
  private(set) weak var dialog: ClairDialog?
  private weak var dialogWindow: NSWindow?
  /// Set while a new window opens for the dialog.
  private var waitingForWindow = false

  init(host: any ClairHost, environment: @escaping () -> ImportEnvironment = { .current }) {
    self.host = host
    self.environment = environment
    super.init()
    item.target = self
  }

  /// Adds the item to the Clair menu where Chromium's "Import Bookmarks and
  /// Settings…" stood, after Clear Browsing Data…, or else after Settings….
  func install(in mainMenu: NSMenu?) {
    guard let appMenu = mainMenu?.items.first?.submenu, appMenu.index(of: item) < 0 else { return }
    appMenu.insertItem(item, at: Self.insertionIndex(in: appMenu))
  }

  /// Chromium's IDC_IMPORT_SETTINGS and IDC_CLEAR_BROWSING_DATA. The items
  /// are found by their command tags, since their titles are in Chromium's
  /// language (add-localization-support D9).
  static let importSettingsTag = 40014
  static let clearBrowsingDataTag = 40013

  static func insertionIndex(in appMenu: NSMenu) -> Int {
    for tag in [importSettingsTag, clearBrowsingDataTag, SettingsWindowController.menuTag] {
      if let index = appMenu.items.firstIndex(where: { $0.tag == tag }) {
        return index + 1
      }
    }
    return min(1, appMenu.numberOfItems)
  }

  @objc func choose() {
    if let dialog, dialog.presenter != nil, let window = dialogWindow {
      window.makeKeyAndOrderFront(nil)
      return
    }
    if let controller = BrowserWindowController.main {
      show(on: controller)
    } else if !waitingForWindow {
      waitingForWindow = true
      BrowserWindowController.whenNextOpens { [weak self] controller in
        guard let self else { return }
        waitingForWindow = false
        show(on: controller)
      }
      // Chromium's File › New Window, which opens a window with no other one
      // open.
      let newWindow = NSMenuItem()
      newWindow.tag = Self.newWindowCommand
      NSApp.sendAction(NSSelectorFromString("commandDispatch:"), to: nil, from: newWindow)
    }
  }

  /// Chromium's IDC_NEW_WINDOW.
  static let newWindowCommand = 34000

  func show(on controller: BrowserWindowController) {
    guard dialog?.presenter == nil else { return }
    let flow = ImportFlow(host: host, environment: environment())
    let window = controller.window
    flow.requestAccess = { folder, source, done in
      ImportDialog.requestAccess(to: folder, of: source, on: window, done: done)
    }
    dialog = ImportDialog.show(flow, on: controller.dialogs) { flow in
      ImportDialog.chooseSafariFile(for: flow, on: window)
    }
    dialogWindow = window
  }
}
