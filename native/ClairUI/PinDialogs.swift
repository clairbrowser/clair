// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// The favorite's "Rename Tab…" dialog and Edit Pinned URL, as `ClairDialog`s
/// worded as Arc's sheets.
@MainActor
enum PinDialogs {
  // MARK: Wording

  static let renameTitle = String(
    localized: "Rename Tab…", bundle: #bundle, comment: "Title of the dialog that names a favorite.")
  static let renameSplitTitle = String(
    localized: "Rename Split View…", bundle: #bundle,
    comment: "Title of the dialog that names a favorited split view, two favorites shown side by side.")
  static let renamePlaceholder = String(
    localized: "Keep it short and sweet!", bundle: #bundle,
    comment: "Placeholder of the name field in the dialog that names a favorite.")
  static let renameButton = String(
    localized: "Rename", bundle: #bundle, comment: "Button in the dialog that names a favorite. Keeps the name.")

  static let editTitle = String(
    localized: "Edit Pinned URL", bundle: #bundle,
    comment: "Title of the dialog that changes the address a pinned tab or favorite opens.")
  static let editMessage = String(
    localized: "This is what opens first when you click this tab or its favicon.", bundle: #bundle,
    comment: "Message of the Edit Pinned URL dialog.")
  static let editPlaceholder = String(
    localized: "Enter a URL…", bundle: #bundle,
    comment: "Placeholder of the address field in the Edit Pinned URL dialog.")
  static let editButton = String(localized: "Save", bundle: #bundle, comment: "Button that saves a dialog's changes.")

  private static let cancel = String(
    localized: "Cancel", bundle: #bundle, comment: "Button that closes a dialog without acting.")

  // MARK: Pages

  static func renamePage(state: ProfileNameState, title: String = renameTitle) -> ClairDialogPage {
    ClairDialogPage(
      title: title,
      content: AnyView(
        PinTextField(state: state, placeholder: renamePlaceholder, identifier: "clair.renameFavoriteField")),
      buttons: [
        ClairDialogButton(title: cancel, role: .cancel),
        ClairDialogButton(title: renameButton, role: .default),
      ])
  }

  static func editPage(state: ProfileNameState, icon: NSImage?) -> ClairDialogPage {
    ClairDialogPage(
      icon: icon, title: editTitle, message: editMessage,
      content: AnyView(PinTextField(state: state, placeholder: editPlaceholder, identifier: "clair.pinnedURLField")),
      buttons: [
        ClairDialogButton(title: cancel, role: .cancel),
        ClairDialogButton(title: editButton, role: .default, isEnabled: canSave(state.text)),
      ])
  }

  /// Tabs › New Folder…'s dialog, worded as Arc's.
  static func newFolderPage(state: ProfileNameState) -> ClairDialogPage {
    ClairDialogPage(
      title: PinsLogic.newFolderDialogTitle,
      content: AnyView(
        PinTextField(
          state: state, placeholder: PinsLogic.newFolderDialogPlaceholder, identifier: "clair.newFolderField")),
      buttons: [
        ClairDialogButton(title: cancel, role: .cancel),
        ClairDialogButton(
          title: PinsLogic.newFolderDialogButton, role: .default, isEnabled: PinsLogic.canCreateFolder(state.text)),
      ])
  }

  /// Delete on a folder with tabs.
  static func deleteFolderPage(name: String) -> ClairDialogPage {
    ClairDialogPage(
      title: PinsLogic.folderDeletionTitle(name), message: PinsLogic.folderDeletionMessage,
      buttons: [
        ClairDialogButton(title: cancel, role: .cancel),
        ClairDialogButton(title: PinsLogic.folderDeletionButton, role: .destructive),
      ])
  }

  /// Remove on rows selected together, with a folder with tabs among them.
  static func removeRowsPage(count: Int) -> ClairDialogPage {
    ClairDialogPage(
      title: String(
        localized: "Remove \(count) items?", bundle: #bundle,
        comment: """
          Title of the dialog that confirms removing several rows selected together in the sidebar, tabs and folders. \
          The placeholder is how many rows are selected, two or more.
          """),
      message: String(
        localized: "Removing a folder also removes the tabs inside it.", bundle: #bundle,
        comment: """
          Message of the dialog that confirms removing several rows selected together in the sidebar, when a folder \
          with tabs is one of them.
          """),
      buttons: [
        ClairDialogButton(title: cancel, role: .cancel),
        ClairDialogButton(
          title: String(localized: "Remove", bundle: #bundle, comment: "Button that removes the thing it's on."),
          role: .destructive),
      ])
  }

  /// Save needs a URL (pinned-tabs spec, "Editing the pinned URL").
  static func canSave(_ text: String) -> Bool {
    PinsLogic.fixedUpURL(text) != nil
  }

  // MARK: Showing

  /// Asks for a favorite's name; an empty one clears it.
  @discardableResult
  static func showRename(of pin: any ClairPin, on presenter: ClairDialogPresenter, spaces: SpacesModel)
    -> ClairDialog
  {
    let state = ProfileNameState(text: pin.name ?? pin.title)
    let dialog = ClairDialog(renamePage(state: state))
    bind(state, to: dialog, enabled: { _ in true })
    let pinID = pin.pinID
    let current = pin.name
    presenter.show(dialog) { answer in
      guard answer == .accepted else { return }
      switch PinsLogic.nameChange(draft: state.text, current: current) {
      case .unchanged: break
      case .rename(let name): spaces.setName(name, forPin: pinID)
      case .clear: spaces.setName(nil, forPin: pinID)
      }
    }
    return dialog
  }

  /// Asks for a favorited split's name; an empty one clears it.
  @discardableResult
  static func showRename(
    ofSplit split: any ClairPinnedSplit, on presenter: ClairDialogPresenter, spaces: SpacesModel
  ) -> ClairDialog {
    let state = ProfileNameState(text: split.name ?? "")
    let dialog = ClairDialog(renamePage(state: state, title: renameSplitTitle))
    bind(state, to: dialog, enabled: { _ in true })
    let splitID = split.pinnedSplitID
    let current = split.name
    presenter.show(dialog) { answer in
      guard answer == .accepted else { return }
      switch PinsLogic.nameChange(draft: state.text, current: current) {
      case .unchanged: break
      case .rename(let name): spaces.setName(name, forPinnedSplit: splitID)
      case .clear: spaces.setName(nil, forPinnedSplit: splitID)
      }
    }
    return dialog
  }

  /// Asks for a pin's URL, with the current one selected.
  @discardableResult
  static func showEditURL(of pin: any ClairPin, on presenter: ClairDialogPresenter, spaces: SpacesModel)
    -> ClairDialog
  {
    let state = ProfileNameState(text: pin.url.absoluteString)
    let dialog = ClairDialog(editPage(state: state, icon: pin.icon))
    bind(state, to: dialog, enabled: canSave)
    let pinID = pin.pinID
    presenter.show(dialog) { answer in
      if answer == .accepted, let url = PinsLogic.fixedUpURL(state.text) {
        spaces.setPinnedURL(url, forPin: pinID)
      }
    }
    return dialog
  }

  /// Asks for a new folder's name, and adds it with `create`.
  @discardableResult
  static func showNewFolder(on presenter: ClairDialogPresenter, create: @escaping (String) -> Void) -> ClairDialog {
    let state = ProfileNameState()
    let dialog = ClairDialog(newFolderPage(state: state))
    bind(state, to: dialog, enabled: PinsLogic.canCreateFolder)
    presenter.show(dialog) { answer in
      if answer == .accepted, PinsLogic.canCreateFolder(state.text) {
        create(SpacesLogic.cleanName(state.text))
      }
    }
    return dialog
  }

  /// Keeps the default button enabled by `enabled`, and makes Return in the
  /// field press it.
  private static func bind(_ state: ProfileNameState, to dialog: ClairDialog, enabled: @escaping (String) -> Bool) {
    states.setObject(state, forKey: dialog)
    state.onChange = { [weak dialog, weak state] in
      guard let dialog, let state else { return }
      dialog.update { page in
        for index in page.buttons.indices where page.buttons[index].isDefault {
          page.buttons[index].isEnabled = enabled(state.text)
        }
      }
    }
    state.onSubmit = { [weak dialog] in
      guard let dialog, let button = dialog.page.buttons.first(where: \.isDefault) else { return }
      dialog.press(button)
    }
  }

  private static let states = NSMapTable<ClairDialog, ProfileNameState>.weakToStrongObjects()

  /// A dialog's field, for tests.
  static func nameState(of dialog: ClairDialog) -> ProfileNameState? {
    states.object(forKey: dialog)
  }
}

/// A pin dialog's field, its text selected when it appears.
struct PinTextField: View {
  @Bindable var state: ProfileNameState
  let placeholder: String
  let identifier: String

  var body: some View {
    TextField(placeholder, text: $state.text)
      .textFieldStyle(.roundedBorder)
      .font(.system(size: 14))
      .onSubmit { state.onSubmit?() }
      .accessibilityIdentifier(identifier)
  }
}
