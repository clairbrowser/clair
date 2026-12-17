// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Observation
import SwiftUI

/// A button in a dialog's row (add-clair-dialogs D1). Its role decides its
/// look, its key and how it answers.
struct ClairDialogButton {
  enum Role {
    /// Esc; answers `.cancelled`.
    case cancel
    /// Return, filled with the accent colour; answers `.accepted`.
    case `default`
    /// Return, filled with red, for one that destroys something; answers
    /// `.accepted`.
    case destructive
    /// Filled with red, for an action too costly to choose by accident
    /// (add-data-reset D7): it's no default button, so it shows no key and
    /// Return doesn't choose it. Only a click does, or Space once Tab has
    /// moved the focus to it. Answers `.accepted`.
    case destructiveClickOnly
  }

  var title: String
  var role: Role
  var isEnabled = true
  /// Filled with red: a button of either destructive role, or a cancelling one
  /// that discards something, such as "Discard Changes" (add-link-rules D6).
  /// A destructive cancelling button keeps Esc and answers `.cancelled`.
  var isDestructive: Bool
  /// Runs instead of answering and closing, as a swapped card's buttons do
  /// to go back. Nil answers with the role.
  var action: (@MainActor (ClairDialog) -> Void)?

  init(
    title: String, role: Role, isEnabled: Bool = true, isDestructive: Bool = false,
    action: (@MainActor (ClairDialog) -> Void)? = nil
  ) {
    self.title = title
    self.role = role
    self.isEnabled = isEnabled
    self.isDestructive = isDestructive || role == .destructive || role == .destructiveClickOnly
    self.action = action
  }

  /// Whether Return chooses it.
  var isDefault: Bool { role == .default || role == .destructive }

  /// Whether it answers `.accepted`; the others cancel.
  var isAccepting: Bool { role != .cancel }

  /// Esc for the cancelling button and Return for the default one, unless
  /// it's disabled (D2). None for one that needs a click.
  var shortcut: KeyboardShortcut? {
    switch role {
    case .cancel: .cancelAction
    case .default, .destructive: isEnabled ? .defaultAction : nil
    case .destructiveClickOnly: nil
    }
  }

  /// The key that chooses it as a page's leading button: none (D6).
  func shortcut(isLeading: Bool) -> KeyboardShortcut? {
    isLeading ? nil : shortcut
  }

  /// The key shown in the button's capsule, as Arc's buttons do; nil for a
  /// button no key chooses.
  var keyLabel: String? {
    switch role {
    case .cancel:
      String(
        localized: "ESC", bundle: #bundle,
        comment: """
          Dialogs: the Esc key's name, in a key cap on the button that Esc chooses. Write it as keyboards label it.
          """)
    case .default, .destructive: "↩"
    case .destructiveClickOnly: nil
    }
  }

  /// For the runtime suite.
  var identifier: String {
    switch role {
    case .cancel: "clair.dialogCancel"
    case .default, .destructive: "clair.dialogDefault"
    case .destructiveClickOnly: "clair.dialogDestructive"
    }
  }
}

/// What a dialog's card shows. A dialog can swap it for another and come
/// back (D1).
struct ClairDialogPage {
  var icon: NSImage?
  var title: String
  var message: String?
  /// A field, a list or a later change's larger content, between the
  /// message and the buttons.
  var content: AnyView?
  var buttons: [ClairDialogButton]
  /// A button alone at the bottom leading corner, such as Dia's "Always
  /// quit" (native-quit-confirmation; add-link-rules D6). It shows no key,
  /// neither Esc nor Return chooses it, and it answers only through its
  /// action. It's styled as Cancel, whatever its role.
  var leadingButton: ClairDialogButton?
  /// The card's width, when it isn't `ClairDialogView.width`, as the Link
  /// Rules dialog's 640 pt (add-link-rules D5). The content slot widens with
  /// it.
  var width: CGFloat?
  /// Esc presses the default button when there's no cancelling one, as for
  /// a dialog whose one button is "Done".
  var escapePressesDefault = false
  /// Lays the buttons out as a stepped dialog's (dialogs "Stepped
  /// dialogs"): the cancelling button at the bottom leading corner, and Back,
  /// if any, then the default button at the trailing one.
  var isStepped = false
  /// A stepped dialog's Back, just before the default button. It shows no
  /// key, neither Esc nor Return chooses it, and it answers only through its
  /// action. It's styled as Cancel.
  var backButton: ClairDialogButton?
}

/// Where a page's buttons sit in its row.
struct ClairDialogRow {
  enum Kind: Equatable {
    /// A button with its key, if its role has one: Esc for the cancelling
    /// one, Return for the default one.
    case keyed
    /// The page's leading button: no key, styled as Cancel.
    case leading
    /// A stepped dialog's Back: no key, styled as Cancel.
    case back
  }

  struct Item {
    var button: ClairDialogButton
    var kind: Kind
  }

  /// At the bottom leading corner.
  var leading: [Item]
  /// At the bottom trailing corner, the accepting button last.
  var trailing: [Item]

  init(_ page: ClairDialogPage) {
    let cancelling = page.buttons.filter { !$0.isAccepting }.map { Item(button: $0, kind: .keyed) }
    let accepting = page.buttons.filter(\.isAccepting).map { Item(button: $0, kind: .keyed) }
    if page.isStepped {
      leading = cancelling
      trailing = (page.backButton.map { [Item(button: $0, kind: .back)] } ?? []) + accepting
    } else {
      leading = page.leadingButton.map { [Item(button: $0, kind: .leading)] } ?? []
      trailing = cancelling + accepting
    }
  }
}

/// How a dialog was answered.
enum ClairDialogAnswer: Equatable {
  /// The cancelling button, Esc, or the window closing.
  case cancelled
  /// The default button, Return, or a destructive button that needs a click.
  case accepted
}

/// One dialog: its card, with the pages swapped in on top of it.
@MainActor
@Observable
final class ClairDialog {
  private(set) var pages: [ClairDialogPage]
  /// The presenter showing it or holding it in its queue.
  @ObservationIgnored weak var presenter: ClairDialogPresenter?
  /// Bumped to move keyboard focus to the default button when the page's
  /// buttons change under it, as an import's steps do (D2). The sheet's
  /// opening needs none: the default button takes the focus first.
  private(set) var defaultFocusRequests = 0

  init(_ page: ClairDialogPage) {
    pages = [page]
  }

  /// The page on the card.
  var page: ClairDialogPage { pages[pages.count - 1] }

  /// Shows `page` in place of the card's content, for a question asked from
  /// inside the dialog, until `swapBack()`.
  func swap(to page: ClairDialogPage) {
    pages.append(page)
  }

  /// Returns to the page shown before the last `swap(to:)`.
  func swapBack() {
    if pages.count > 1 {
      pages.removeLast()
    }
  }

  /// Changes the page on the card, such as a button's `isEnabled`.
  func update(_ change: (inout ClairDialogPage) -> Void) {
    change(&pages[pages.count - 1])
  }

  /// Closes the dialog with `answer`. Does nothing once it has closed.
  func answer(_ answer: ClairDialogAnswer) {
    presenter?.finish(self, answer: answer)
  }

  func focusDefaultButton() {
    defaultFocusRequests += 1
  }

  /// Runs the leading button's action; it never answers by itself.
  func pressLeading() {
    guard let button = page.leadingButton, button.isEnabled else { return }
    button.action?(self)
  }

  /// Runs a stepped dialog's Back; it never answers by itself.
  func pressBack() {
    guard let button = page.backButton, button.isEnabled else { return }
    button.action?(self)
  }

  func press(_ button: ClairDialogButton) {
    guard button.isEnabled else { return }
    if let action = button.action {
      action(self)
    } else {
      answer(button.isAccepting ? .accepted : .cancelled)
    }
  }
}

/// A window's dialogs (D1): shows one at a time as a sheet, the rest waiting
/// behind it. Each dialog is answered at most once.
@MainActor
final class ClairDialogPresenter {
  /// Shows and hides a dialog; the window's sheets, or a fake in tests.
  struct Host {
    var begin: @MainActor (ClairDialog) -> Void
    var end: @MainActor (ClairDialog) -> Void
  }

  typealias Completion = @MainActor (ClairDialogAnswer) -> Void

  private struct Request {
    let dialog: ClairDialog
    let completion: Completion
  }

  private let host: Host
  private var waiting: [Request] = []
  private var current: Request?

  init(host: Host) {
    self.host = host
  }

  /// Shows dialogs as sheets on `window`.
  convenience init(window: NSWindow) {
    let sheets = ClairDialogSheets(parent: window)
    self.init(host: Host(begin: { sheets.begin($0) }, end: { sheets.end($0) }))
  }

  /// The dialog on the window, if any.
  var showing: ClairDialog? { current?.dialog }

  /// Whether a dialog showing or waiting matches `predicate`.
  func contains(where predicate: (ClairDialog) -> Bool) -> Bool {
    ((current.map { [$0] } ?? []) + waiting).contains { predicate($0.dialog) }
  }

  /// Shows `dialog` once the window's other dialogs are answered.
  func show(_ dialog: ClairDialog, completion: @escaping Completion) {
    dialog.presenter = self
    waiting.append(Request(dialog: dialog, completion: completion))
    showNext()
  }

  /// Closes `dialog`, or takes it out of the queue, without answering it.
  func dismiss(_ dialog: ClairDialog) {
    waiting.removeAll { $0.dialog === dialog }
    dialog.presenter = nil
    guard current?.dialog === dialog else { return }
    current = nil
    host.end(dialog)
    showNext()
  }

  /// The window is closing: every dialog shown or waiting is cancelled.
  func cancelAll() {
    let pending = (current.map { [$0] } ?? []) + waiting
    if let current {
      host.end(current.dialog)
    }
    current = nil
    waiting = []
    for request in pending {
      request.dialog.presenter = nil
      request.completion(.cancelled)
    }
  }

  fileprivate func finish(_ dialog: ClairDialog, answer: ClairDialogAnswer) {
    guard let request = current, request.dialog === dialog else { return }
    current = nil
    dialog.presenter = nil
    host.end(dialog)
    request.completion(answer)
    showNext()
  }

  private func showNext() {
    guard current == nil, !waiting.isEmpty else { return }
    let next = waiting.removeFirst()
    current = next
    host.begin(next.dialog)
  }
}

/// Shows dialogs as sheets on a window: AppKit centres and dims, makes the
/// sheet modal to its window and keeps Tab inside it (D1).
@MainActor
private final class ClairDialogSheets {
  private weak var parent: NSWindow?
  private var sheets: [ObjectIdentifier: (window: ClairDialogWindow, responder: Weak<NSResponder>)] = [:]

  init(parent: NSWindow) {
    self.parent = parent
  }

  func begin(_ dialog: ClairDialog) {
    guard let parent else { return }
    let sheet = ClairDialogWindow(dialog: dialog)
    sheets[ObjectIdentifier(dialog)] = (sheet, Weak(parent.firstResponder))
    parent.beginSheet(sheet)
    sheet.focusFirstField()
  }

  func end(_ dialog: ClairDialog) {
    guard let (sheet, responder) = sheets.removeValue(forKey: ObjectIdentifier(dialog)) else { return }
    guard let parent else { return }
    parent.endSheet(sheet)
    sheet.orderOut(nil)
    // Focus goes back where it was, as the command bar returns it to the
    // page (D2).
    if let responder = responder.value, parent.firstResponder !== responder,
      (responder as? NSView)?.window === parent
    {
      parent.makeFirstResponder(responder)
    }
  }
}

private struct Weak<T: AnyObject> {
  weak var value: T?
  init(_ value: T?) { self.value = value }
}

/// The sheet: a clear, borderless window holding only the card, so nothing of
/// macOS's sheet shows around it.
final class ClairDialogWindow: NSWindow {
  let dialog: ClairDialog

  init(dialog: ClairDialog) {
    self.dialog = dialog
    super.init(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    isReleasedWhenClosed = false
    identifier = NSUserInterfaceItemIdentifier("clair.dialog")
    setAccessibilityIdentifier("clair.dialog")
    let host = NSHostingView(rootView: ClairDialogView(dialog: dialog))
    contentView = host
    setContentSize(host.fittingSize)
    observePage()
  }

  override var canBecomeKey: Bool { true }

  /// Without a field, the card's default button is the first to take the
  /// keyboard focus (D2); its ring only shows with keyboard navigation on.
  /// As the sheet orders in, AppKit gives the focus to the window's initial
  /// first responder. Unset, it sets it to the card, which takes no focus,
  /// so the card's first control takes it instead: Cancel or a leading
  /// button, which would hold it until the default button took it. SwiftUI
  /// adds each control's key view only as the sheet orders in, so the
  /// default button's is found when AppKit asks, ahead of the stored value.
  /// With a destructive button that needs a click, the focus starts on Cancel
  /// instead (add-data-reset D7).
  override var initialFirstResponder: NSView? {
    get { contentView.flatMap { Self.firstKeyView(in: $0, page: dialog.page) } ?? super.initialFirstResponder }
    set { super.initialFirstResponder = newValue }
  }

  /// Esc when the card's own key equivalent didn't take it.
  override func cancelOperation(_ sender: Any?) {
    if let cancel = dialog.page.buttons.first(where: { $0.role == .cancel }) {
      dialog.press(cancel)
    } else if dialog.page.escapePressesDefault, let done = dialog.page.buttons.first(where: \.isDefault) {
      dialog.press(done)
    }
  }

  /// Gives keyboard focus to the card's first field (D2).
  func focusFirstField() {
    if let field = contentView.flatMap(Self.firstField(in:)) {
      makeFirstResponder(field)
    }
  }

  /// The key view in `card` that takes the focus first: the default button's,
  /// or Cancel's beside a destructive button that needs a click.
  static func firstKeyView(in card: NSView, page: ClairDialogPage) -> NSView? {
    defaultKeyView(in: card, page: page) ?? cancelKeyView(in: card, page: page)
  }

  /// Cancel's key view in `card`, when `page` has no field and an enabled
  /// destructive button that needs a click: the one before that button's,
  /// which is the card's last.
  static func cancelKeyView(in card: NSView, page: ClairDialogPage) -> NSView? {
    guard page.buttons.contains(where: { $0.role == .destructiveClickOnly && $0.isEnabled }),
      page.buttons.contains(where: { $0.role == .cancel }), firstField(in: card) == nil
    else { return nil }
    return keyViews(in: card).dropLast().last
  }

  /// The default button's key view in `card`, when `page` has no field and
  /// its default button is enabled: the last key view, since SwiftUI puts
  /// the controls in the key view loop in reading order and the default
  /// button is the card's last (`ClairDialogRow`).
  static func defaultKeyView(in card: NSView, page: ClairDialogPage) -> NSView? {
    guard page.buttons.contains(where: { $0.isDefault && $0.isEnabled }), firstField(in: card) == nil else {
      return nil
    }
    return lastKeyView(in: card)
  }

  /// The last control in `card`'s key view loop.
  static func lastKeyView(in card: NSView) -> NSView? {
    keyViews(in: card).last
  }

  /// The controls in `card`'s key view loop, in order.
  private static func keyViews(in card: NSView) -> [NSView] {
    var views: [NSView] = []
    var seen: Set<ObjectIdentifier> = [ObjectIdentifier(card)]
    var view = card.nextValidKeyView
    while let current = view, current.isDescendant(of: card), seen.insert(ObjectIdentifier(current)).inserted {
      views.append(current)
      view = current.nextValidKeyView
    }
    return views
  }

  private static func firstField(in view: NSView) -> NSTextField? {
    if let field = view as? NSTextField, field.isEditable, !field.isHidden {
      return field
    }
    for subview in view.subviews {
      if let field = firstField(in: subview) {
        return field
      }
    }
    return nil
  }

  /// Keeps the window's title, which VoiceOver reads, and its shadow, which
  /// follows the card's shape, up to date as pages swap.
  private func observePage() {
    withObservationTracking {
      title = dialog.page.title
      // A borderless window doesn't expose its title; VoiceOver reads this.
      setAccessibilityTitle(dialog.page.title)
    } onChange: { [weak self] in
      Task { @MainActor in
        guard let self else { return }
        self.observePage()
        self.invalidateShadow()
      }
    }
  }
}

/// The card (D1): an optional icon, a title, a message, the page's content
/// and the button row, the default button last and the leading button, if
/// any, alone at the leading edge. Its metrics are Arc's,
/// measured from its extension dialogs: 450 pt wide, 38 pt in at the top and
/// leading edge, 28 pt at the trailing edge and 26 pt at the bottom, a 62 pt
/// icon and an 18 pt title.
struct ClairDialogView: View {
  let dialog: ClairDialog
  @FocusState private var focusedButton: ClairDialogButton.Role?
  @Environment(\.colorScheme) private var colorScheme

  static let width: CGFloat = 450
  static let insets = EdgeInsets(top: 38, leading: 38, bottom: 26, trailing: 28)
  static let cornerRadius: CGFloat = 16
  static let iconSize: CGFloat = 62
  /// Arc wraps its titles well short of the card's edge.
  static let titleWidth: CGFloat = 330
  /// The width the content slot gets.
  static let contentWidth = width - insets.leading - insets.trailing

  /// The content slot's width on a card `width` wide.
  static func contentWidth(forCardWidth width: CGFloat) -> CGFloat {
    width - insets.leading - insets.trailing
  }

  /// Arc tints its dialogs with the Space's colour: a near-white card in
  /// Light Mode, a deep navy one in Dark Mode. Clair tints with the accent
  /// colour.
  static func background(_ scheme: ColorScheme) -> Color {
    scheme == .dark
      ? Color(white: 0.07).mix(with: .accentColor, by: 0.14)
      : Color.white.mix(with: .accentColor, by: 0.02)
  }

  /// A list area on the card, such as the Link Rules dialog's: the card's
  /// background a little darker, or lighter in Dark Mode (add-link-rules D5).
  static func listBackground(_ scheme: ColorScheme) -> Color {
    scheme == .dark
      ? background(scheme).mix(with: .white, by: 0.06)
      : background(scheme).mix(with: .black, by: 0.045)
  }

  /// The message's and the list's slate grey, a little tinted in Light Mode.
  /// It follows the appearance as it's drawn, for AppKit's text as well.
  static let secondaryTextColor = NSColor(name: nil) { appearance in
    appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
      ? NSColor(white: 1, alpha: 0.72)
      : (NSColor.black.blended(withFraction: 0.12, of: .controlAccentColor) ?? .black).withAlphaComponent(0.75)
  }

  var body: some View {
    let page = dialog.page
    let row = ClairDialogRow(page)
    let shape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
    CardStack(minWidth: (page.width ?? Self.width) - Self.insets.leading - Self.insets.trailing) {
      if let icon = page.icon {
        Image(nsImage: icon)
          .resizable()
          .interpolation(.high)
          .aspectRatio(contentMode: .fit)
          .frame(width: Self.iconSize, height: Self.iconSize)
          .padding(.bottom, 17)
          .accessibilityHidden(true)
      }
      Text(page.title)
        .font(.system(size: 18, weight: .semibold))
        .lineSpacing(1.5)
        .frame(maxWidth: Self.titleWidth, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("clair.dialogTitle")
      if let message = page.message {
        Text(message)
          .font(.system(size: 14))
          .foregroundStyle(Color(nsColor: Self.secondaryTextColor))
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 8)
      }
      if let content = page.content {
        content
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.top, 9)
      }
      // Last, as `CardStack` expects: the buttons keep their titles on one
      // line, and the card widens when they need more room.
      HStack(spacing: 8) {
        items(row.leading)
        Spacer(minLength: row.leading.isEmpty ? 0 : 16)
        items(row.trailing)
      }
      // Arc leaves more room under a title alone than under a list.
      .padding(.top, page.message == nil && page.content == nil ? 44 : 15)
    }
    .padding(Self.insets)
    .background(shape.fill(Self.background(colorScheme)))
    .overlay(shape.strokeBorder(colorScheme == .dark ? Color.white.opacity(0.1) : Color.black.opacity(0.1), lineWidth: 1))
    .clipShape(shape)
    .onChange(of: dialog.defaultFocusRequests) {
      let role = dialog.page.buttons.last { $0.isDefault }?.role
      // Cleared first, so asking again after a page change, when AppKit has
      // moved the focus on its own, moves it back.
      focusedButton = nil
      // A beat later, or SwiftUI folds the two into no change while AppKit
      // has already moved the ring.
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { focusedButton = role }
    }
    .accessibilityElement(children: .contain)
  }

  private func items(_ items: [ClairDialogRow.Item]) -> some View {
    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
      itemView(item)
    }
  }

  @ViewBuilder
  private func itemView(_ item: ClairDialogRow.Item) -> some View {
    switch item.kind {
    case .keyed:
      ClairDialogButtonView(button: item.button) { dialog.press(item.button) }
        .focused($focusedButton, equals: item.button.role)
    case .leading:
      ClairDialogButtonView(button: item.button, isLeading: true) { dialog.pressLeading() }
    case .back:
      ClairDialogButtonView(button: item.button, isLeading: true, identifier: "clair.dialogBack") { dialog.pressBack() }
    }
  }
}

/// The card's contents, one under the other at the leading edge: as wide
/// as `minWidth`, Arc's, or as the button row, the last, needs to show its
/// buttons' titles whole, as in a longer language. The width is worked out
/// in the same pass, so the window takes it from its first fitting size.
private struct CardStack: Layout {
  let minWidth: CGFloat

  private func width(_ subviews: Subviews) -> CGFloat {
    max(minWidth, subviews.last?.sizeThatFits(.unspecified).width ?? 0)
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = width(subviews)
    let height = subviews.reduce(0) { $0 + $1.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
    return CGSize(width: width, height: height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let proposal = ProposedViewSize(width: width(subviews), height: nil)
    var y = bounds.minY
    for subview in subviews {
      let size = subview.sizeThatFits(proposal)
      subview.place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(size))
      y += size.height
    }
  }
}

/// A row button with its key, if it has one, after its title, as in Arc.
struct ClairDialogButtonView: View {
  let button: ClairDialogButton
  /// The page's leading button or a stepped dialog's Back: no key, no
  /// shortcut, styled as Cancel.
  var isLeading = false
  var identifier: String?
  let press: () -> Void

  var body: some View {
    Button(action: press) {
      HStack(spacing: 12) {
        Text(button.title)
          .lineLimit(1)
          .fixedSize()
        if !isLeading, let keyLabel = button.keyLabel {
          DialogKeyCap(role: button.role, isFilled: button.isDestructive, label: keyLabel)
            .accessibilityHidden(true)
        }
      }
    }
    .buttonStyle(ClairDialogButtonStyle(role: isLeading ? .cancel : button.role, isDestructive: button.isDestructive))
    .keyboardShortcut(button.shortcut(isLeading: isLeading))
    .disabled(!button.isEnabled)
    .accessibilityLabel(button.title)
    .accessibilityIdentifier(identifier ?? (isLeading ? "clair.dialogLeading" : button.identifier))
  }
}

/// The key on a button: a grey "ESC" on the cancelling button, an outlined
/// return arrow on the filled one. 20 pt high with 5 pt corners, as Arc's. A
/// red cancelling button's "ESC" is outlined in white, as the arrow is.
private struct DialogKeyCap: View {
  let role: ClairDialogButton.Role
  var isFilled = false
  let label: String
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
    if role == .cancel, isFilled {
      Text(label)
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(Color.white)
        .padding(.horizontal, 6)
        .frame(height: 20)
        .background(shape.fill(Color.white.opacity(0.15)))
        .overlay(shape.strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
    } else if role == .cancel {
      Text(label)
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(
          colorScheme == .dark ? Color.white.mix(with: .accentColor, by: 0.12).opacity(0.85) : Color.black.opacity(0.55)
        )
        .padding(.horizontal, 6)
        .frame(height: 20)
        .background(
          shape.fill(colorScheme == .dark ? Color(white: 0.3).mix(with: .accentColor, by: 0.2) : Color.black.opacity(0.1)))
    } else {
      Image(systemName: "arrow.turn.down.left")
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(Color.white)
        .frame(width: 28, height: 20)
        .background(shape.fill(Color.white.opacity(0.15)))
        .overlay(shape.strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
    }
  }
}

/// Arc's buttons: 38 pt high with 6 pt corners and a darker edge under them
/// for depth. Cancel is white with a hairline border; the default is filled,
/// as is a destructive button of either role, in red.
private struct ClairDialogButtonStyle: ButtonStyle {
  let role: ClairDialogButton.Role
  var isDestructive = false

  func makeBody(configuration: Configuration) -> some View {
    StyledLabel(role: isDestructive ? .destructive : role, configuration: configuration)
  }

  private struct StyledLabel: View {
    let role: ClairDialogButton.Role
    let configuration: Configuration
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
      let filled = role != .cancel
      let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
      configuration.label
        .font(.system(size: 14))
        .foregroundStyle(filled ? Color.white : Color.primary)
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(shape.fill(fill))
        .overlay(shape.strokeBorder(border, lineWidth: 1))
        // The edge under the button.
        .background(shape.fill(edge).offset(y: 1.5))
        .padding(.bottom, 1.5)
        .contentShape(shape)
        .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
    }

    private var isDark: Bool { colorScheme == .dark }

    /// In Dark Mode, Arc tints Cancel with the Space's colour too.
    private var fill: Color {
      switch role {
      case .cancel: isDark ? Color(white: 0.16).mix(with: .accentColor, by: 0.25) : Color.white
      case .default: Color.accentColor
      case .destructive, .destructiveClickOnly: Color(nsColor: .systemRed)
      }
    }

    private var border: Color {
      guard role == .cancel else { return .clear }
      return isDark ? Color(white: 0.45).mix(with: .accentColor, by: 0.35) : Color.black.opacity(0.14)
    }

    private var edge: Color {
      switch role {
      case .cancel: isDark ? Color.clear : Color.black.opacity(0.1)
      case .default: Color.accentColor.mix(with: .black, by: 0.3)
      case .destructive, .destructiveClickOnly: Color(nsColor: .systemRed).mix(with: .black, by: 0.3)
      }
    }
  }
}
