// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Observation
import SwiftUI

/// The Link Rules dialog: Dia's controls and layout on a Clair dialog. The
/// rows are its content, "Add Rule" its leading button, and Cancel, which
/// turns into "Discard Changes" over unsaved edits, and Done its buttons.
enum LinkRulesDialog {
  static let doneTitle = String(
    localized: "Done", bundle: #bundle, comment: "Button that closes a dialog, keeping its changes.")
  static let cancelTitle = String(
    localized: "Cancel", bundle: #bundle, comment: "Button that closes a dialog without acting.")

  /// Reads the rules from `host` and shows them on `presenter`'s window.
  /// Done saves them all through the host. `completion` says whether it did.
  @discardableResult
  static func show(
    on presenter: ClairDialogPresenter, host: any ClairHost, spaces: SpacesModel,
    completion: @escaping @MainActor (Bool) -> Void = { _ in }
  ) -> (ClairDialog, LinkRulesState) {
    let state = LinkRulesState(host: host, spaces: spaces)
    let dialog = ClairDialog(page(state: state))
    keepButtons(of: dialog, for: state)
    // Return in a row's field chooses Done, as Return elsewhere does.
    state.onSubmit = { [weak dialog] in
      guard let dialog, let done = dialog.page.buttons.first(where: \.isDefault) else { return }
      dialog.press(done)
    }
    presenter.show(dialog) { answer in
      completion(answer == .accepted)
    }
    return (dialog, state)
  }

  static func page(state: LinkRulesState) -> ClairDialogPage {
    ClairDialogPage(
      title: LinkRulesState.title,
      content: AnyView(
        LinkRulesList(state: state, width: ClairDialogView.contentWidth(forCardWidth: LinkRulesLayout.current.width))),
      buttons: buttons(for: state),
      leadingButton: addRuleButton(for: state),
      width: LinkRulesLayout.current.width)
  }

  /// Cancel, or the red Discard Changes, then Done. Neither answers by
  /// itself: Cancel asks the state first, and Done saves first.
  static func buttons(for state: LinkRulesState) -> [ClairDialogButton] {
    [
      ClairDialogButton(
        title: state.showsDiscard ? LinkRulesState.discardChanges : cancelTitle, role: .cancel,
        isDestructive: state.showsDiscard,
        action: { dialog in
          if state.cancel() {
            dialog.answer(.cancelled)
          }
        }),
      ClairDialogButton(
        title: doneTitle, role: .default,
        action: { dialog in
          if state.save() {
            dialog.answer(.accepted)
          }
        }),
    ]
  }

  static func addRuleButton(for state: LinkRulesState) -> ClairDialogButton {
    ClairDialogButton(
      title: LinkRulesState.addRule, role: .cancel, isEnabled: state.canAddRule,
      action: { _ in state.addRule() })
  }

  /// Keeps the page's buttons following the state: Cancel turning into
  /// Discard Changes and back, and Add Rule as Spaces come and go.
  private static func keepButtons(of dialog: ClairDialog, for state: LinkRulesState) {
    let (buttons, leading) = withObservationTracking {
      (buttons(for: state), addRuleButton(for: state))
    } onChange: { [weak dialog, weak state] in
      Task { @MainActor in
        guard let dialog, let state, dialog.presenter != nil else { return }
        keepButtons(of: dialog, for: state)
      }
    }
    dialog.update { page in
      page.buttons = buttons
      page.leadingButton = leading
    }
  }
}

/// The widths that follow the language: Dia's, or wider when a row's words and
/// menus need more to show whole. Every row has the same, so their controls
/// line up.
struct LinkRulesLayout {
  /// The match menu, as wide as its widest option: Dia's 142 pt at least.
  let matchMenuWidth: CGFloat
  /// The dialog's card, wide enough for a row that shows "Choose a Space":
  /// Dia's 640 pt at least.
  let width: CGFloat

  static let fieldWidth: CGFloat = 186
  static let removeWidth: CGFloat = 22
  static let spacing: CGFloat = 8
  static let padding = EdgeInsets(top: 0, leading: 11, bottom: 0, trailing: 8)
  static let fontSize: CGFloat = 13
  /// What a borderless menu adds to its title: its arrows and the room
  /// around them.
  private static let menuChrome: CGFloat = 20

  /// The rows' own: the language can't change while Clair runs.
  static let current = LinkRulesLayout(
    open: LinkRuleRow.open, matches: LinkRuleMatch.menuOrder.map(\.title), inWord: LinkRuleRow.inWord,
    chooseSpace: LinkRulesState.chooseSpace)

  init(open: String, matches: [String], inWord: String, chooseSpace: String) {
    matchMenuWidth = max(142, (matches.map(Self.textWidth).max() ?? 0) + Self.menuChrome)
    let views = [
      Self.textWidth(open), matchMenuWidth, Self.fieldWidth, Self.textWidth(inWord),
      Self.textWidth(chooseSpace) + Self.menuChrome, Self.removeWidth,
    ]
    let row =
      Self.padding.leading + views.reduce(0, +) + CGFloat(views.count - 1) * Self.spacing + Self.padding.trailing
    width = max(640, row + ClairDialogView.width - ClairDialogView.contentWidth)
  }

  private static func textWidth(_ text: String) -> CGFloat {
    ceil((text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: fontSize)]).width)
  }
}

/// The list area: Dia's grey rounded area holding a row per rule, separated
/// by inset hairlines, or the empty state's message, then the error line.
struct LinkRulesList: View {
  let state: LinkRulesState
  let width: CGFloat
  @Environment(\.colorScheme) private var colorScheme
  @FocusState private var focusedField: LinkRulesState.Row.ID?

  /// Dia's rows are about 48.5 pt tall, and its list area at least 146.
  static let rowHeight: CGFloat = 48
  static let minHeight: CGFloat = 146
  /// Beyond this the list scrolls, so the dialog fits on the Settings
  /// window's screen.
  static let maxHeight: CGFloat = 340

  static func listHeight(rows: Int) -> CGFloat {
    min(max(minHeight, CGFloat(rows) * rowHeight), maxHeight)
  }

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
    VStack(alignment: .leading, spacing: 0) {
      Group {
        if let message = state.emptyMessage {
          Text(message)
            .font(.system(size: 13))
            .foregroundStyle(Color(nsColor: ClairDialogView.secondaryTextColor))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 40)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityIdentifier("clair.linkRulesEmpty")
        } else {
          rows
        }
      }
      .frame(width: width, height: Self.listHeight(rows: state.rows.count))
      .background(shape.fill(ClairDialogView.listBackground(colorScheme)))
      .clipShape(shape)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("clair.linkRulesList")
      if let error = state.error {
        Text(error)
          .font(.system(size: 13))
          .foregroundStyle(Color(nsColor: .systemOrange))
          // On as many lines as a longer language needs.
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 9)
          .frame(minHeight: 25, alignment: .bottom)
          .accessibilityIdentifier("clair.linkRulesError")
      }
    }
    .onChange(of: state.focusedRow) { _, row in
      // The new row's field exists only once this update is drawn, so
      // focusing it now would be dropped.
      Task { @MainActor in focusedField = row }
    }
    // Leaving a field rewrites its text as its option keeps it: focus moving
    // to another row's field or away...
    .onChange(of: focusedField) { old, _ in
      if let old {
        Self.afterTheField { state.finishEditing(old) }
      }
    }
    // ...or Tab back into the same field, the only one in the key view loop,
    // which ends its editing without moving focus. Rows already left are in
    // their kept form, so rewriting them all changes only the edited one.
    .onReceive(NotificationCenter.default.publisher(for: NSControl.textDidEndEditingNotification)) { _ in
      Self.afterTheField { state.finishEditing() }
    }
  }

  /// Runs `rewrite` on the next turn of the main actor: the field may still
  /// write its last text into the row as its editing ends, which would undo
  /// a rewrite made now.
  private static func afterTheField(_ rewrite: @escaping @MainActor () -> Void) {
    Task { @MainActor in rewrite() }
  }

  private var rows: some View {
    ScrollViewReader { proxy in
      ScrollView(.vertical) {
        VStack(spacing: 0) {
          ForEach(Array(state.rows.enumerated()), id: \.element.id) { index, row in
            if index > 0 {
              Rectangle()
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.08))
                .frame(height: 1)
                .padding(.horizontal, 12)
            }
            LinkRuleRow(state: state, row: row, focusedField: $focusedField)
              .frame(height: Self.rowHeight - (index > 0 ? 1 : 0))
              .id(row.id)
          }
        }
      }
      .scrollBounceBehavior(.basedOnSize)
      .onChange(of: state.rows.count) { old, new in
        if new > old, let last = state.rows.last {
          proxy.scrollTo(last.id, anchor: .bottom)
        }
      }
    }
  }
}

/// `Open [match ⌃] [text field] in [Space ⌃] ×`, as Dia's row.
private struct LinkRuleRow: View {
  let state: LinkRulesState
  let row: LinkRulesState.Row
  var focusedField: FocusState<LinkRulesState.Row.ID?>.Binding

  // The row reads as one sentence around its controls. "Open" has its own
  // key: as a folder's state, VoiceOver reads the same English.
  static let open = String(
    localized: "Link rule row: Open", defaultValue: "Open", bundle: #bundle,
    comment: """
      Link Rules dialog: the word that starts each rule's row, which reads “Open [URLs containing] \
      [example.com] in [Space]”, the brackets being a menu, a field and a menu. A verb.
      """)
  static let inWord = String(
    localized: "in", bundle: #bundle,
    comment: """
      Link Rules dialog: the word between a rule's field and its Space menu, in a row that reads “Open \
      [URLs containing] [example.com] in [Space]”.
      """)

  var body: some View {
    HStack(spacing: LinkRulesLayout.spacing) {
      word(Self.open)
      Picker(
        String(
          localized: "Match", bundle: #bundle,
          comment: "Link Rules dialog: what VoiceOver reads for a rule's menu that picks how its text matches links."),
        selection: Binding(get: { row.match }, set: { state.setMatch($0, of: row.id) })
      ) {
        ForEach(LinkRuleMatch.menuOrder, id: \.self) { match in
          Text(match.title).tag(match)
        }
      }
      .labelsHidden()
      .pickerStyle(.menu)
      .buttonStyle(.borderless)
      .frame(width: LinkRulesLayout.current.matchMenuWidth, alignment: .leading)
      .accessibilityIdentifier("clair.linkRuleMatch")
      TextField(
        row.match.placeholder ?? "",
        text: Binding(get: { row.text }, set: { state.setText($0, of: row.id) })
      )
      .textFieldStyle(.roundedBorder)
      .frame(width: LinkRulesLayout.fieldWidth)
      .focused(focusedField, equals: row.id)
      .onSubmit {
        state.finishEditing(row.id)
        state.onSubmit?()
      }
      .accessibilityLabel(
        String(
          localized: "Domain or URL", bundle: #bundle,
          comment: "Link Rules dialog: what VoiceOver reads for a rule's field, which holds a domain or address.")
      )
      .accessibilityIdentifier("clair.linkRuleText")
      word(Self.inWord)
      // In the room that's left, where a Space's name too long for it is
      // truncated.
      spacePicker
        .frame(maxWidth: .infinity, alignment: .trailing)
      Button {
        state.remove(row.id)
      } label: {
        Image(systemName: "xmark")
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(.secondary)
          .frame(width: LinkRulesLayout.removeWidth, height: 22)
          .contentShape(Rectangle())
      }
      .buttonStyle(.borderless)
      .help(LinkRulesState.removeLabel)
      .accessibilityLabel(LinkRulesState.removeLabel)
      .accessibilityIdentifier("clair.linkRuleRemove")
    }
    .font(.system(size: LinkRulesLayout.fontSize))
    .padding(LinkRulesLayout.padding)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("clair.linkRule")
  }

  private func word(_ text: String) -> some View {
    Text(text)
      .foregroundStyle(Color(nsColor: ClairDialogView.secondaryTextColor))
      .fixedSize()
  }

  /// The Spaces, under their profiles' names when there's more than one
  /// profile. A row whose Space was deleted while the dialog is open shows
  /// "Choose a Space".
  private var spacePicker: some View {
    let current = state.space(of: row)?.spaceID ?? ""
    return Picker(
      String(
        localized: "Space", bundle: #bundle,
        comment: "Link Rules dialog: what VoiceOver reads for a rule's menu of Spaces, Clair's groups of tabs."),
      selection: Binding(
        get: { current },
        set: { spaceID in
          if !spaceID.isEmpty {
            state.setSpace(spaceID, of: row.id)
          }
        })
    ) {
      if current.isEmpty {
        Text(LinkRulesState.chooseSpace).tag("")
      }
      ForEach(Array(state.spaceSections.enumerated()), id: \.offset) { _, section in
        if let title = section.title {
          Section(title) {
            spaceItems(section.spaces)
          }
        } else {
          spaceItems(section.spaces)
        }
      }
    }
    .labelsHidden()
    .pickerStyle(.menu)
    .buttonStyle(.borderless)
    .accessibilityIdentifier("clair.linkRuleSpace")
  }

  private func spaceItems(_ spaces: [any ClairSpace]) -> some View {
    ForEach(spaces, id: \.spaceID) { space in
      Text(space.icon.map { "\($0)  \(space.name)" } ?? space.name).tag(space.spaceID)
    }
  }
}
