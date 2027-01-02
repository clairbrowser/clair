// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

// The rows of the tab list: a Today tab, a pinned tab, and the divider with
// "New Tab". A folder's is in `FolderCell.swift`, a split's in
// `SplitCell.swift`. Each is a row inside its pill, placed by constraints: an
// icon, the title, which takes the room the others leave and is cut short
// first, and what stands at the trailing end. Not a stack view: a table adds
// and takes away its rows' views as the list scrolls, which moves all their
// constraints in and out of the window's, and a stack's own made scrolling
// half again as slow.

/// A row with a title, which a rename turns into a field, and what stands at
/// its trailing end: a button while the pointer is over it, and for a tab, its
/// Peek's badge.
class TabListTitleCell: TabListCell {
  /// The title, or the field that edits it in its place, and what a row
  /// shows under it: the room between the row's leading views and its
  /// trailing ones, as tall as the pill.
  let column = NSView()
  /// The title and the line under it, as one block in the column's middle.
  private let block = NSLayoutGuide()
  private var titleToBottom: NSLayoutConstraint!
  let titleLabel: NSTextField
  let button = RowButton()
  private(set) var field: RenameField?
  /// Where the title starts, after the row's leading view.
  private(set) var titleStart: NSLayoutConstraint!
  /// Where the row's leading view starts: further in while the recording dot
  /// shows before it.
  private(set) var leadingStart: NSLayoutConstraint!
  /// Keeps the leading view off the button's glyph while the button shows.
  private var leadingBeforeButton: NSLayoutConstraint!
  /// The recording dot, made the first time the row needs it: most rows
  /// never show it.
  private(set) var recordingDot: RecordingDotView?
  /// The ring of a tab that another page shares, made the same way.
  private(set) var sharedRing: SharedRowRingView?
  /// The outline of the open tab in developer mode, made the same way.
  private(set) var developerOutline: DeveloperRowOutlineView?
  /// The line under the title: the page's host and port in developer mode, or
  /// a pinned tab's Back to Pinned URL, made the same way.
  private(set) var line: NSTextField?
  private var lineEnd: NSLayoutConstraint?
  /// The host and port of the row's page while it's in developer mode.
  private(set) var developerHost: String?
  /// The title's end, by what shows after it.
  private var titleEnds: [Trailing: NSLayoutConstraint] = [:]
  /// The button's end: the pill's, or further in, before the badge.
  private var buttonEnd: NSLayoutConstraint!
  /// The badge at the trailing end, if the row has one by now.
  private(set) var badge: NSView?

  /// How long the speaker takes to come or go, the title making room.
  static let speakerDuration: TimeInterval = 0.25
  /// The room from the icon to the title, with the speaker between them and
  /// without: the speaker's button is as far from the icon's frame as from the
  /// title.
  static let roomWithSpeaker = Metrics.Row.speakerLeading + Metrics.Row.closeSize + Metrics.Row.speakerTrailing
  static let roomWithoutSpeaker = Metrics.Row.titleGap
  /// The row's leading view, its icon.
  private var leadingView: NSView?
  /// The speaker, made the first time a row needs it: most rows don't.
  private(set) var speakerView: SpeakerButtonView?
  private var speakerStart: NSLayoutConstraint?
  private(set) var showsSpeaker = false
  /// Whether the speaker is gone, not fading out.
  private var speakerIsGone = true
  /// Counts the speaker's changes, so an animation that ends after another
  /// change leaves it alone.
  private var speakerChange = 0
  /// What stands between the icon and the speaker or the title, such as a
  /// pinned tab's "/", takes this room; nil for the usual gaps. Set before
  /// `showSpeaker`.
  var iconGap: CGFloat? {
    didSet { if iconGap != oldValue { iconGapChanged = true } }
  }
  private var iconGapChanged = false

  /// The room between the icon and the title now.
  var speakerRoom: CGFloat { titleStart.constant }

  /// What the title ends before.
  private enum Trailing { case badge, button, edge }

  required init(frame: NSRect) {
    titleLabel = .label(font: Metrics.Row.titleFont, color: .labelColor, takesClicks: false)
    super.init(frame: frame)
    titleLabel.setContentHuggingPriority(.init(1), for: .horizontal)
    box.addSubview(constrained: column)
    column.addSubview(constrained: titleLabel)
    column.addLayoutGuide(block)
    box.addSubview(constrained: button)
    titleToBottom = titleLabel.bottomAnchor.constraint(equalTo: block.bottomAnchor)
    titleEnds[.button] = column.trailingAnchor.constraint(
      equalTo: button.leadingAnchor, constant: -Metrics.Row.titleBeforeButton)
    titleEnds[.edge] = column.trailingAnchor.constraint(
      equalTo: pill.trailingAnchor, constant: -Metrics.Row.titleTrailing)
    // A pill with no room for the title has none, and its icon keeps its
    // place.
    titleEnds.values.forEach { $0.priority = .defaultHigh }
    buttonEnd = button.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -Metrics.Row.closeTrailing)
    NSLayoutConstraint.activate([
      column.topAnchor.constraint(equalTo: pill.topAnchor), column.bottomAnchor.constraint(equalTo: pill.bottomAnchor),
      block.centerYAnchor.constraint(equalTo: column.centerYAnchor),
      titleLabel.topAnchor.constraint(equalTo: block.topAnchor), titleToBottom,
      titleLabel.leadingAnchor.constraint(equalTo: column.leadingAnchor),
      titleLabel.trailingAnchor.constraint(equalTo: column.trailingAnchor),
      column.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
      buttonEnd, button.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
    ])
    button.isHidden = true
    updateTrailing()
  }

  /// Between the title and a line under it.
  static let lineGap: CGFloat = 1

  /// Places the row's leading view, its icon, `inset` from the pill's
  /// leading edge, in its middle, and the title `gap` after it. In a pill
  /// too narrow for it and what's at the trailing end, the icon moves towards
  /// the leading edge, past the pill's if need be, whole.
  final func placeLeading(_ view: NSView, inset: CGFloat = Metrics.Row.horizontalPadding, gap: CGFloat) {
    box.addSubview(constrained: view, positioned: .below, relativeTo: column)
    titleStart = column.leadingAnchor.constraint(equalTo: view.trailingAnchor, constant: gap)
    leadingStart = view.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: inset)
    leadingStart.priority = .init(NSLayoutConstraint.Priority.control.rawValue - 1)
    leadingBeforeButton = view.trailingAnchor.constraint(
      lessThanOrEqualTo: button.leadingAnchor, constant: Metrics.Row.iconOverButton)
    leadingBeforeButton.priority = .control
    let leadingEnd = view.trailingAnchor.constraint(
      lessThanOrEqualTo: pill.trailingAnchor, constant: -Metrics.Row.iconTrailing)
    leadingEnd.priority = .control
    NSLayoutConstraint.activate([
      leadingStart, leadingEnd, view.centerYAnchor.constraint(equalTo: pill.centerYAnchor), titleStart,
    ])
    leadingView = view
    // Its part of the button's place is the icon's, which selects the row.
    button.coveredBy = view
    box.onLaidOut = { [weak self] in self?.button.updateCovered() }
  }

  /// Shows the recording dot where the leading view starts, and the leading
  /// view and all after it 14 points further in, at once, without sliding,
  /// as in Arc; or hides it. Called from the row's layout, which reads
  /// whether its tab records. A tab that another page shares shows a ring
  /// along the row's fill instead, or both.
  final func showRecording(_ indicators: TabIndicators) {
    showSharedRing(indicators.contains(.shared))
    let shows = indicators.usesCameraOrMicrophone
    guard shows || recordingDot != nil else { return }
    let dot = recordingDot ?? makeRecordingDot()
    if dot.isHidden == shows { dot.isHidden = !shows }
    let start = Metrics.Row.iconStart(isRecording: shows)
    guard leadingStart.constant != start else { return }
    leadingStart.constant = start
    // The icon leaves the badge and the button another room.
    updateTrailing()
  }

  private func showSharedRing(_ shows: Bool) {
    guard shows || sharedRing != nil else { return }
    let ring = sharedRing ?? makeSharedRing()
    ring.setHidden(!shows)
  }

  /// Takes the host and port of the page at `url`, if `model` has it in
  /// developer mode. Called from the row's layout, which reads both.
  final func readDeveloperMode(_ model: DeveloperModeModel?, url: URL?, displayHost: String?) {
    let isOn = model?.isOn(for: url) == true
    developerHost = isOn ? URLDisplay.hostAndPort(url: url, displayHost: displayHost) : nil
    updateDeveloperOutline()
  }

  /// Shows the outline on the row drawn as the open tab, unless the shared
  /// tab's ring is in its place.
  final func updateDeveloperOutline() {
    let shows = developerHost != nil && showsActive && sharedRing?.isHidden != false
    guard shows || developerOutline != nil else { return }
    let outline = developerOutline ?? makeOnFill(DeveloperRowOutlineView())
    developerOutline = outline
    outline.setHidden(!shows)
  }

  private func makeSharedRing() -> SharedRowRingView {
    let ring = makeOnFill(SharedRowRingView(cornerRadius: Metrics.Row.cornerRadius))
    sharedRing = ring
    return ring
  }

  /// Puts `ring` on the row's fills and under what it holds.
  private func makeOnFill<Ring: NSView>(_ ring: Ring) -> Ring {
    box.addSubview(constrained: ring, positioned: .below, relativeTo: leadingView ?? column)
    NSLayoutConstraint.activate([
      ring.leadingAnchor.constraint(equalTo: pill.leadingAnchor), ring.trailingAnchor.constraint(equalTo: pill.trailingAnchor),
      ring.topAnchor.constraint(equalTo: pill.topAnchor), ring.bottomAnchor.constraint(equalTo: pill.bottomAnchor),
    ])
    return ring
  }

  /// The dot, before the leading view, where that starts without it, in the
  /// pill's middle.
  private func makeRecordingDot() -> RecordingDotView {
    let dot = RecordingDotView()
    dot.isHidden = true
    box.addSubview(constrained: dot, positioned: .below, relativeTo: column)
    NSLayoutConstraint.activate([
      dot.trailingAnchor.constraint(
        equalTo: leadingView?.leadingAnchor ?? pill.leadingAnchor, constant: -Metrics.Row.recordingDotGap),
      dot.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
    ])
    recordingDot = dot
    return dot
  }

  /// The speaker, in the room after the icon.
  private var speaker: SpeakerButtonView {
    if let speakerView { return speakerView }
    let speaker = SpeakerButtonView()
    speaker.isHidden = true
    box.addSubview(constrained: speaker, positioned: .above, relativeTo: column)
    let start = speaker.leadingAnchor.constraint(
      equalTo: leadingView?.trailingAnchor ?? pill.leadingAnchor, constant: iconGap ?? Metrics.Row.speakerLeading)
    NSLayoutConstraint.activate([start, speaker.centerYAnchor.constraint(equalTo: pill.centerYAnchor)])
    speakerStart = start
    speakerView = speaker
    return speaker
  }

  /// Shows `tab`'s speaker between the icon and the title while the tab
  /// plays sound or is muted, as in Arc, with what a click on it does; or
  /// hides it. `animated` is false for a cell given another row's content.
  final func showSpeaker(of tab: (any ClairTab)?, animated: Bool, onClick: @escaping (any ClairTab) -> Void) {
    let shows = PinsLogic.Sound(of: tab) != .none
    if shows || speakerView != nil {
      // With another gap, all that follows the icon takes its place at once.
      setShowsSpeaker(shows, animated: animated && !iconGapChanged && !reducesMotion())
      iconGapChanged = false
      let start = iconGap ?? Metrics.Row.speakerLeading
      if speakerStart?.constant != start { speakerStart?.constant = start }
      if let tab {
        speaker.setMuted(tab.isMuted, animated: animated)
        speaker.onClick = { onClick(tab) }
      }
    } else if titleStart.constant != room(withSpeaker: false) {
      titleStart.constant = room(withSpeaker: false)
    }
  }

  private func room(withSpeaker shows: Bool) -> CGFloat {
    shows
      ? (iconGap ?? Metrics.Row.speakerLeading) + Metrics.Row.closeSize + Metrics.Row.speakerTrailing
      : iconGap ?? Self.roomWithoutSpeaker
  }

  /// Shows or hides the speaker, the title sliding to make room or take it
  /// back while the speaker fades, in an animation group. Without animation
  /// it ends one under way too, as for a reused cell.
  private func setShowsSpeaker(_ shows: Bool, animated: Bool) {
    guard shows != showsSpeaker || !animated else { return }
    showsSpeaker = shows
    speakerChange += 1
    let change = speakerChange
    let room = room(withSpeaker: shows)
    // Going, it acts no more at once: no click, no VoiceOver, no keyboard.
    speaker.isActive = shows
    guard animated else {
      titleStart.constant = room
      speaker.alphaValue = 1
      speakerIsGone = !shows
      hideWithoutRoom()
      return
    }
    // What else the tab changed, as the recording dot, takes its place at
    // once, outside the animation.
    box.layoutSubtreeIfNeeded()
    if shows && speakerIsGone {
      speaker.alphaValue = 0
      speakerIsGone = false
      hideWithoutRoom()
    }
    WindowMotion.run({ [self] context in
      context.duration = Self.speakerDuration
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      context.allowsImplicitAnimation = true
      titleStart.animator().constant = room
      speaker.animator().alphaValue = shows ? 1 : 0
      box.layoutSubtreeIfNeeded()
    }) { [weak self] in
      guard let self, self.speakerChange == change, !self.showsSpeaker else { return }
      self.speakerIsGone = true
      self.hideWithoutRoom()
      self.speaker.alphaValue = 1
    }
  }

  /// Where the row's icon ends in a pill with room for it.
  private var iconEnd: CGFloat {
    // Not placed yet while the cell is made.
    (leadingStart?.constant ?? Metrics.Row.horizontalPadding) + Metrics.Row.iconSize
  }

  /// Hides the speaker and the badge in a pill with no room for them beside
  /// the icon and the button, as deep in folders in a narrow sidebar.
  private func hideWithoutRoom() {
    // A box not laid out yet has no width.
    let width = box.bounds.width
    guard width > 0 || speakerView != nil else { return }
    let room = width - (button.isHidden ? 0 : -buttonEnd.constant + button.buttonSize.width)
    if let speakerView {
      let end = iconEnd + (speakerStart?.constant ?? 0) + Metrics.Row.closeSize
      speakerView.setHidden(speakerIsGone || width > 0 && end > room)
    }
    // Clear rather than hidden, which says whether the tab has a Peek.
    if let badge, !badge.isHidden {
      let hasRoom =
        button.isHidden
        ? iconEnd + Metrics.PeekBadge.size + Metrics.PeekBadge.trailing <= width
        : -buttonEnd.constant > Metrics.Row.closeTrailing
      let alpha: CGFloat = hasRoom ? 1 : 0
      if badge.alphaValue != alpha { badge.alphaValue = alpha }
    }
  }

  /// Puts `badge` 6 points from the pill's end, where it stays as the button
  /// comes and goes before it, as in Arc.
  final func placeBadge(_ badge: NSView) {
    box.addSubview(constrained: badge, positioned: .below, relativeTo: button)
    NSLayoutConstraint.activate([
      badge.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -Metrics.PeekBadge.trailing),
      badge.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
    ])
    let titleEnd = column.trailingAnchor.constraint(
      equalTo: badge.leadingAnchor, constant: -Metrics.PeekBadge.titleGap)
    titleEnd.priority = .defaultHigh
    titleEnds[.badge] = titleEnd
    self.badge = badge
    updateTrailing()
  }

  /// Places the button before the badge, or at the pill's end, and ends the
  /// title before what shows after it: the button, the badge, or with
  /// neither, the pill's end.
  final func updateTrailing() {
    let showsButton = !button.isHidden
    let showsBadge = badge.map { !$0.isHidden } ?? false
    // A box not laid out yet has no width, and most have room.
    let width = box.bounds.width > 0 ? box.bounds.width : .infinity
    // Placed while hidden too: it can hold the icon's place then.
    let place = Metrics.Row.button(inPill: width, iconEnd: iconEnd, hasPeek: showsBadge)
    button.buttonSize = NSSize(width: place.size, height: place.size)
    if buttonEnd.constant != -place.trailing { buttonEnd.constant = -place.trailing }
    let titleEnd: Trailing = showsButton ? .button : showsBadge ? .badge : .edge
    // Off first, so no two hold at once.
    for (trailing, constraint) in titleEnds where trailing != titleEnd && constraint.isActive {
      constraint.isActive = false
    }
    if titleEnds[titleEnd]?.isActive == false { titleEnds[titleEnd]?.isActive = true }
    let holdsIcon = showsButton || keepsIconPlace
    if let leadingBeforeButton, leadingBeforeButton.isActive != holdsIcon {
      leadingBeforeButton.isActive = holdsIcon
    }
    hideWithoutRoom()
  }

  /// Shows `text` in small secondary text under the title, or no line. Going,
  /// the line keeps its text while it fades.
  final func showLine(_ text: String?, animated: Bool = false) {
    if let text {
      let line = line ?? makeLine()
      if line.stringValue != text { line.stringValue = text }
    }
    guard let line, let lineEnd else { return }
    showLine(line, endingBlock: lineEnd, text != nil, animated: animated)
  }

  private func makeLine() -> NSTextField {
    let line = NSTextField.label(
      font: .systemFont(ofSize: 11), color: .secondaryLabelColor, takesClicks: false)
    line.isHidden = true
    lineEnd = addLine(line)
    self.line = line
    return line
  }

  /// Puts `line` under the title, as wide as the column; while it shows,
  /// the title and the line are centred in the row together. Returns the
  /// constraint that ends the block at the line, for `showLine`.
  private func addLine(_ line: NSView) -> NSLayoutConstraint {
    column.addSubview(constrained: line)
    NSLayoutConstraint.activate([
      line.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: Self.lineGap),
      line.leadingAnchor.constraint(equalTo: column.leadingAnchor),
      line.trailingAnchor.constraint(equalTo: column.trailingAnchor),
    ])
    return line.bottomAnchor.constraint(equalTo: block.bottomAnchor)
  }

  /// Shows the line under the title, or not. Animated, the title slides up
  /// to make its room, or back down, while the line fades, in an animation
  /// group; without animation it ends one under way too.
  private func showLine(_ line: NSView, endingBlock: NSLayoutConstraint, _ shows: Bool, animated: Bool = false) {
    guard showsLine != shows || !animated else { return }
    let changes = showsLine != shows
    showsLine = shows
    lineChange += 1
    let change = lineChange
    // Off first, so the two ends never hold at once.
    func place() {
      guard changes else { return }
      let (off, on) = shows ? (titleToBottom!, endingBlock) : (endingBlock, titleToBottom!)
      off.isActive = false
      on.isActive = true
    }
    guard animated else {
      line.isHidden = !shows
      line.alphaValue = 1
      place()
      return
    }
    if shows && line.isHidden {
      line.alphaValue = 0
      line.isHidden = false
    }
    box.layoutSubtreeIfNeeded()
    WindowMotion.run({ [self] context in
      context.duration = Self.lineDuration
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      context.allowsImplicitAnimation = true
      place()
      line.animator().alphaValue = shows ? 1 : 0
      box.layoutSubtreeIfNeeded()
    }) { [weak self, weak line] in
      guard let self, let line, self.lineChange == change, !self.showsLine else { return }
      line.isHidden = true
      line.alphaValue = 1
    }
  }

  /// Whether the line under the title shows, or is on its way in, and how
  /// many times that changed, for an animation's end to know it's the last.
  private var showsLine = false
  private var lineChange = 0
  /// How long the title takes to slide for the line under it, as measured:
  /// about five frames, slowing down.
  static let lineDuration: TimeInterval = 0.1

  /// Shows the field that edits the title while `rename` is the row's, or
  /// the title.
  final func showRename(_ rename: RenameField.Content?) {
    if let rename, let field, field.content.rename.id == rename.rename.id {
      field.content = rename
    } else {
      if let field {
        field.removeFromSuperview()
        self.field = nil
      }
      if let rename {
        // Over the title, which it hides, its text where the title's was.
        let field = RenameField(rename)
        field.setContentHuggingPriority(.init(1), for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        column.addSubview(constrained: field, positioned: .below, relativeTo: titleLabel)
        NSLayoutConstraint.activate([
          field.leadingAnchor.constraint(equalTo: column.leadingAnchor),
          field.trailingAnchor.constraint(equalTo: column.trailingAnchor),
          field.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
        ])
        self.field = field
      }
    }
    titleLabel.setHidden(field != nil)
    box.setAccessibilityFocused(field != nil)
  }

  /// Over the row's icon, while the user chooses it.
  private(set) var iconPicker: TabIconPicker?

  /// Opens the emoji picker at the row's icon while `edit` is the row's, or
  /// puts it away.
  final func showIconPicker(_ edit: TabIconEdit?) {
    iconPicker = TabIconPicker.show(edit, in: iconPicker) { picker in
      guard let leadingView else { return }
      box.addSubview(constrained: picker, positioned: .above, relativeTo: leadingView)
      picker.centre(on: leadingView)
    }
  }

  /// Sets the title's text, when it changes, and the row's tooltip.
  final func showTitle(_ title: String, hint: TitleTooltip.Hint = .none, hasTooltip: Bool = true) {
    if titleLabel.stringValue != title { titleLabel.stringValue = title }
    box.titleTooltip = hasTooltip ? TitleTooltip(title: title, hint: hint) : nil
  }

  /// Shows or hides the button at the trailing end.
  final func setButtonHidden(_ hidden: Bool, keepingIconPlace: Bool = false) {
    button.setHidden(hidden)
    keepsIconPlace = hidden && keepingIconPlace
    updateTrailing()
  }

  /// Whether the icon stays where the button, hidden, had put it in a pill
  /// with no room for both: under Back to Pinned URL, which hides the button
  /// and would otherwise move from under the pointer with its icon, show the
  /// button again, and so on for as long as the pointer rests there.
  private var keepsIconPlace = false

  /// The speaker and the badge show where the row has room for them, and the
  /// button before the badge, which the row's width and the button say.
  override func layout() {
    super.layout()
    updateTrailing()
  }
}

/// The × or − at a row's trailing end: 26 pt with a small bold glyph, or 24 pt
/// before a Peek's badge, as in Arc.
final class RowButton: IconButton {
  private let strokes = RowButtonStrokes()
  /// The row's icon, beside the button: where the two overlap, in a pill with
  /// no room for both, a press is the icon's.
  weak var coveredBy: NSView?

  /// Leaves the part the icon covers to it, once the row is laid out.
  func updateCovered() {
    hover.coveredLeading = isHidden ? 0 : max(0, (coveredBy?.frame.maxX ?? 0) - frame.minX)
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    if hover.coveredLeading > 0, point.x < frame.minX + hover.coveredLeading { return nil }
    return super.hitTest(point)
  }

  init() {
    super.init(
      glyph: .view(strokes), size: NSSize(width: Metrics.Row.closeSize, height: Metrics.Row.closeSize))
    // The row has its own look in a window that isn't key.
    dimsWhenInactive = false
  }

  /// Shows `systemImage`, "xmark" or "minus". `animated`, for the same row as
  /// before, turns one into the other while the button shows.
  func show(
    _ systemImage: String, help: String, shortcut: [String] = [], identifier: String, animated: Bool = false
  ) {
    let animates =
      animated && !isHidden && window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    strokes.show(minus: systemImage == "minus", animated: animates)
    self.help = help
    self.shortcut = shortcut
    if accessibilityIdentifier() != identifier { setAccessibilityIdentifier(identifier) }
  }
}

// MARK: A Today tab

/// A Today tab: favicon, title, the speaker while it plays or is muted, and
/// the close button on hover.
final class TabCell: TabListTitleCell {
  struct Content {
    let tab: any ClairTab
    let isActive: Bool
    var isIncognito = false
    /// Whether it can be renamed and its menu offers the pin items: not in
    /// incognito and guest windows.
    var canPin = false
    /// The tab's Peek, whose favicon the row shows as a badge.
    var peek: (any ClairTab)?
    /// The Spaces Move to › lists: every other one, or none with one
    /// Space.
    var moveTargets: [any ClairSpace] = []
    /// The rename in progress on this row, if any (tab-names spec).
    var rename: RowRename?
    /// While the user chooses its icon.
    var iconEdit: TabIconEdit?
    weak var actions: (any WindowActions)?
    /// The tab and its Peek as they change, which the row reads as it lays
    /// out; without them, `tab` and `peek` as given.
    var state: TabRowState?
    var peekState: TabRowState?
    /// Which websites are in developer mode, which the row reads too.
    var developerMode: DeveloperModeModel?

    /// The tab as it is now.
    var currentTab: any ClairTab { state?.tab ?? tab }
    var currentPeek: (any ClairTab)? { peekState?.tab ?? peek }

    /// What the row reads for `tab`: its custom name, or its title.
    static func shownTitle(of tab: any ClairTab) -> String {
      tab.name.flatMap { $0.isEmpty ? nil : $0 } ?? tab.title
    }
  }

  private var content: Content?
  override var isActiveRow: Bool { content?.isActive ?? false }
  private let icon = PageIconView()
  /// The Peek's badge, made the first time a row needs it: most rows don't.
  private var peekBadgeView: PeekBadgeView?

  required init(frame: NSRect) {
    super.init(frame: frame)
    NSLayoutConstraint.activate([
      icon.widthAnchor.constraint(equalToConstant: Metrics.Row.iconSize),
      icon.heightAnchor.constraint(equalToConstant: Metrics.Row.iconSize),
    ])
    placeLeading(icon, gap: Self.roomWithoutSpeaker)
    titleLabel.setAccessibilityIdentifier("clair.tabTitle")
    box.setAccessibilityIdentifier("clair.tabRow")
    box.elementOrder = { [unowned self] in
      [sharedRing, recordingDot, icon, iconPicker?.picker, speakerView, field, titleLabel, line, button, peekBadgeView]
    }
    button.show(
      "xmark",
      help: String(localized: "Close tab", bundle: #bundle, comment: "Tooltip of the × on a tab's row in the sidebar."),
      shortcut: ["⌘", "W"], identifier: "clair.tabClose")
  }

  /// The Peek's badge, at the trailing end.
  private var peekBadge: PeekBadgeView {
    if let peekBadgeView { return peekBadgeView }
    let badge = PeekBadgeView()
    badge.isHidden = true
    placeBadge(badge)
    peekBadgeView = badge
    return badge
  }

  override func show(_ content: TabListContent, isSameRow: Bool) {
    guard case .tab(let content) = content else { return }
    let previous = self.content
    self.content = content
    let tab = content.tab, tabID = tab.tabID
    let actions = content.actions
    // Another row's, or another tab to read: what it shows of its tab is
    // read again. A row given its tab's observable follows it from there.
    if !isSameRow || previous?.state !== content.state || previous?.peekState !== content.peekState
      || content.state == nil && previous?.tab !== content.tab
      || content.peekState == nil && previous?.peek !== content.peek
    {
      box.needsLayout = true
    }
    if let rename = content.rename {
      let title = Content.shownTitle(of: tab)
      showRename(
        RenameField.Content(rename: rename, text: title, placeholder: tab.title, current: tab.name) { [weak actions] change in
          actions?.endRenaming(.tab(tabID), change: change)
        })
    } else {
      showRename(nil)
    }
    showIconPicker(content.iconEdit)
    // The speaker comes and goes with the sound, the title making room.
    // Animated only for the same row in a window that shows: a cell given
    // another row's content shows it as it is. A field takes the room of the
    // speaker and the badge at once.
    let isRenamed = content.rename != nil
    showSpeaker(
      of: isRenamed ? nil : tab,
      animated: isSameRow && isRenamed == (previous?.rename != nil) && window?.isVisible == true
    ) { [weak actions] tab in
      actions?.setMuted(!tab.isMuted, tab: tabID)
    }
    if content.peek != nil || peekBadgeView != nil {
      peekBadge.setHidden(content.peek == nil || isRenamed)
      updateTrailing()
    }
    button.onClick = { [weak actions] in actions?.close(tab: tabID) }
    updateAccessibilitySelected()
    box.onAccessibilityPress = { [weak actions] in actions?.activate(tab: tabID) }
    hoverChanged()
  }

  /// Reads the tab as it is now.
  override func layoutRow() {
    guard let content else { return }
    let tab = content.currentTab
    icon.icon =
      if content.isIncognito && tab.isNewTabPage && !(tab.isLoading && tab.favicon == nil) {
        // Chromium gives the incognito new tab its goggles as a favicon.
        .incognito
      } else {
        .row(PinsLogic.icon(of: tab), isLoading: tab.isLoading)
      }
    showRecording(tab.indicators)
    let title = Content.shownTitle(of: tab)
    showTitle(title, hint: content.canPin ? .rename : .none)
    if box.accessibilityLabel() != title { box.setAccessibilityLabel(title) }
    readDeveloperMode(content.developerMode, url: tab.url, displayHost: tab.displayHost)
    showLine(developerHost)
    // The badge is made as the row's content needs it, never in a layout.
    if let peek = content.currentPeek { peekBadgeView?.show(peek) }
  }

  override func hoverChanged() {
    guard let content else { return }
    pill.showRow(isActive: showsActive, isHovered: box.isHovered, isSelected: isSelected)
    updateDeveloperOutline()
    // A field takes the button's room.
    setButtonHidden(!box.isHovered || content.rename != nil)
  }

  // MARK: Clicks

  /// tab-names: a double-click renames.
  override func doubleClick(at point: NSPoint, after interval: TimeInterval?) {
    guard let content, content.canPin, box.frame.contains(point) else { return }
    content.actions?.beginRenaming(RowRename(row: .tab(content.tab.tabID)))
  }

  override func middleClickAction(at point: NSPoint) -> (() -> Void)? {
    guard let content, box.frame.contains(point) else { return nil }
    let tabID = content.tab.tabID
    return { [weak actions = content.actions] in actions?.close(tab: tabID) }
  }

  override func menuEntries(at point: NSPoint) -> [MenuBuilder.Entry]? {
    guard let content, box.frame.contains(point) else { return nil }
    return TabMenus.items(
      tab: content.tab, canPin: content.canPin, moveTargets: content.moveTargets, actions: content.actions)
  }
}

/// An icon button that fades in and out, and doesn't act while it goes or
/// is gone: clicks pass through it, VoiceOver doesn't list it, the keyboard
/// skips it. It isn't disabled, which would halve it as it fades.
class FadingIconButton: IconButton {
  /// Whether it acts.
  var isActive = true {
    didSet { ignoresClicks = !isActive }
  }

  override var acceptsFirstResponder: Bool { isActive && super.acceptsFirstResponder }
  override func isAccessibilityElement() -> Bool { isActive }
  override func accessibilityPerformPress() -> Bool { isActive && super.accessibilityPerformPress() }

  override func performClick(_ sender: Any?) {
    if isActive { super.performClick(sender) }
  }

  /// Counts its changes, so a fade that ends after another change leaves it
  /// alone.
  private var change = 0

  /// Shows it or puts it away, fading, with `alongside` in the same
  /// animation group; at once when not `animated`, or with Reduce Motion.
  /// `alongside` hears which.
  func setShown(_ shows: Bool, animated: Bool, alongside: (_ isAnimated: Bool) -> Void = { _ in }) {
    change += 1
    let change = self.change
    // It acts no more from the start of its fade out, without the dimming of
    // a disabled button, which would halve it before it fades.
    isActive = shows
    guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
      alongside(false)
      isHidden = !shows
      alphaValue = 1
      return
    }
    // From where it is, mid-fade too. The fade is the layer's own: a view
    // shown in the same turn as its animator's fade starts would show at
    // once, its layer not yet at the opacity the fade begins from.
    let from = isHidden ? 0 : layer?.presentation()?.opacity ?? Float(alphaValue)
    isHidden = false
    WindowMotion.run({ context in
      context.duration = IconButton.hoverFade
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      context.allowsImplicitAnimation = true
      alongside(true)
    }) { [weak self] in
      guard let self, self.change == change, !self.isActive else { return }
      self.isHidden = true
      self.alphaValue = 1
    }
    alphaValue = shows ? 1 : 0
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = from
    fade.toValue = Float(shows ? 1 : 0)
    fade.duration = IconButton.hoverFade
    fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
    layer?.add(fade, forKey: "opacity")
  }
}

/// The tab's speaker, as in Arc: the outline speaker with three waves, or
/// crossed out while muted, 17.5 pt wide in mid-grey on a 26 pt button with a
/// hover background. As it changes, one glyph shrinks and fades out while the
/// other grows and fades in over it.
final class SpeakerButtonView: FadingIconButton {
  /// How long the glyphs take to change, and the size the one that isn't
  /// shown goes to and comes from.
  static let swapDuration: CFTimeInterval = 0.15
  static let swapScale: CGFloat = 0.7

  private let glyphs = Glyphs()
  private var isMuted: Bool?

  init() {
    super.init(glyph: .view(glyphs), size: NSSize(width: Metrics.Row.closeSize, height: Metrics.Row.closeSize))
    // Arc's grey, which measures about 125 on the light pill.
    foreground = .primary(opacity: 0.68)
    dimsWhenInactive = false
    setAccessibilityIdentifier("clair.tabSpeaker")
  }

  /// The speaker's tooltip, on a row and on a media player's card.
  static func help(muted: Bool) -> String {
    muted
      ? String(
        localized: "Unmute this tab", bundle: #bundle,
        comment: """
          Tooltip of the crossed-out speaker on a muted tab's row in the sidebar, and on the tab's media player \
          card at the bottom of the sidebar.
          """)
      : String(
        localized: "Mute this tab", bundle: #bundle,
        comment: """
          Tooltip of the speaker on the row of a tab playing sound, in the sidebar, and on the tab's media player \
          card at the bottom of the sidebar.
          """)
  }

  func setMuted(_ muted: Bool, animated: Bool) {
    guard muted != isMuted else { return }
    let isFirst = isMuted == nil
    isMuted = muted
    help = Self.help(muted: muted)
    glyphs.show(muted: muted, animated: animated && !isFirst && animatesPress)
  }

  /// The two glyphs, one on top of the other, in the middle of the button.
  private final class Glyphs: NSView, TintedGlyph {
    private static let swapKey = "clair.swap"
    private let waves = Glyphs.symbol("speaker.wave.3")
    private let slash = Glyphs.symbol("speaker.slash")

    var tint = NSColor.labelColor {
      didSet { for glyph in [waves, slash] { glyph.contentTintColor = tint } }
    }

    private static func symbol(_ name: String) -> NSImageView {
      let view = NSImageView()
      view.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium))
      view.imageScaling = .scaleNone
      view.imageAlignment = .alignCenter
      view.wantsLayer = true
      return view
    }

    init() {
      super.init(frame: .zero)
      wantsLayer = true
      for glyph in [waves, slash] {
        addSubview(constrained: glyph)
        NSLayoutConstraint.activate(PageCardView.pin(glyph, to: self))
      }
      slash.alphaValue = 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(muted: Bool, animated: Bool) {
      swap(slash, isShown: muted, animated: animated)
      swap(waves, isShown: !muted, animated: animated)
    }

    /// Brings `glyph` in or takes it out, from where it is when that turns
    /// back a change under way.
    private func swap(_ glyph: NSImageView, isShown: Bool, animated: Bool) {
      let shown = glyph.layer.flatMap { $0.animation(forKey: Self.swapKey) == nil ? nil : $0.presentation() }
      glyph.alphaValue = isShown ? 1 : 0
      guard let layer = glyph.layer else { return }
      guard animated else {
        layer.removeAnimation(forKey: Self.swapKey)
        return
      }
      let small = layer.scaling(
        SpeakerButtonView.swapScale, about: CGPoint(x: layer.bounds.midX, y: layer.bounds.midY))
      let fade = CABasicAnimation(keyPath: "opacity")
      fade.fromValue = shown?.opacity ?? (isShown ? 0 : 1)
      fade.toValue = isShown ? 1 : 0
      let scale = CABasicAnimation(keyPath: "transform")
      scale.fromValue = NSValue(caTransform3D: shown?.transform ?? (isShown ? small : CATransform3DIdentity))
      scale.toValue = NSValue(caTransform3D: isShown ? CATransform3DIdentity : small)
      let group = CAAnimationGroup()
      group.animations = [fade, scale]
      group.duration = SpeakerButtonView.swapDuration
      group.timingFunction = CAMediaTimingFunction(name: .easeOut)
      layer.add(group, forKey: Self.swapKey)
    }
  }
}

/// The favicon of a tab's Peek on a small rounded tile: a faint one at the
/// trailing end of the tab's row, or a white one with a shadow over the corner
/// of a favorite's tile, in Dark Mode too.
final class PeekBadgeView: ElementView {
  enum Place { case row, favorite }

  private let tile = PillView()
  private let icon = PageIconView()
  private let size: CGFloat

  init(_ place: Place = .row) {
    size = place == .row ? Metrics.PeekBadge.size : Metrics.FavoritePeekBadge.size
    super.init(identifier: "clair.peekBadge")
    switch place {
    case .row:
      tile.cornerRadius = 7
      tile.fill = SidebarFill.badgeColor
      icon.faviconSize = Metrics.PeekBadge.faviconSize
    case .favorite:
      tile.cornerRadius = Metrics.FavoritePeekBadge.cornerRadius
      tile.fill = .white
      tile.shadow(color: PinFill.peekBadgeShadowColor, radius: Metrics.FavoritePeekBadge.shadowRadius, y: 1)
      icon.faviconSize = Metrics.FavoritePeekBadge.faviconSize
      // The favicon, or the square that stands for one, is drawn for white.
      appearance = NSAppearance(named: .aqua)
    }
    for view in [tile, icon] {
      addSubview(constrained: view)
      NSLayoutConstraint.activate([
        view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor),
        view.topAnchor.constraint(equalTo: topAnchor), view.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])
    }
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
  }

  override var intrinsicContentSize: NSSize { NSSize(width: size, height: size) }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The title the label was last worded from.
  private var labelTitle: String?

  /// Shows `peek`'s favicon, and words VoiceOver's label again only when
  /// its title changes: a lookup in the catalog costs more than the rest of
  /// a row's layout.
  func show(_ peek: any ClairTab) {
    icon.icon = peek.favicon.map { .favicon($0) } ?? .blank(.peekBadge)
    guard peek.title != labelTitle else { return }
    labelTitle = peek.title
    let label =
      peek.title.isEmpty
      ? String(
        localized: "Peek", bundle: #bundle,
        comment: "What VoiceOver reads for the badge on a tab row while a link from it is open in a Peek preview.")
      : String(
        localized: "Peek: \(peek.title)", bundle: #bundle,
        comment: """
          What VoiceOver reads for the badge on a tab row while a link from it is open in a Peek preview. The \
          placeholder is the previewed page's title.
          """)
    setAccessibilityLabel(label)
  }
}

// MARK: A pinned tab

/// A pinned tab's row: its icon and title, the speaker between them while it
/// plays or is muted, "/" and the current title while
/// navigated away, with its icon turning into Back to Pinned URL under the
/// pointer, and − or × by selection.
final class PinCell: TabListTitleCell {
  struct Content {
    let pin: any ClairPin
    let tab: (any ClairTab)?
    let peek: (any ClairTab)?
    let isActive: Bool
    var moveTargets: [any ClairSpace] = []
    /// The rename in progress on this row, if any.
    var rename: RowRename?
    /// While the user chooses its icon.
    var iconEdit: TabIconEdit?
    weak var actions: (any WindowActions)?
    /// The pin's tab and its Peek as they change, which the row reads as it
    /// lays out.
    var tabState: TabRowState?
    var peekState: TabRowState?
    /// Which websites are in developer mode, which the row reads too.
    var developerMode: DeveloperModeModel?

    var currentTab: (any ClairTab)? { tabState?.tab ?? tab }
    var currentPeek: (any ClairTab)? { peekState?.tab ?? peek }
  }

  private var content: Content?
  override var isActiveRow: Bool { content?.isActive ?? false }
  private let icon = PageIconView()
  /// The "/" after the icon, while navigated away.
  /// 15 points high and 2 across its stroke, 30% darker than the selected
  /// row's pill, as measured: larger and heavier than the title's own "/".
  private let slash = NSTextField.label(
    "/", font: .systemFont(ofSize: 16, weight: .semibold), color: .primary(opacity: 0.36), takesClicks: false)
  /// The fill under the pointer of a row that is away from its pinned URL
  /// and isn't selected: from after the icon to the pill's end.
  private let awayFill = PillView()
  private static let backText = String(
    localized: "Back to Pinned URL", bundle: #bundle,
    comment: "A pinned tab's icon while the tab is away from its pinned page. Returns to that page.")
  /// Back to Pinned URL's place before the icon and its size, smaller while
  /// the recording dot shows, so it never covers the dot.
  private var backLeading: NSLayoutConstraint!
  private var backSize: [NSLayoutConstraint] = []
  private let backFill = PillView()
  private let backButton = BackToPinnedURLButton()
  private let peekBadge = PeekBadgeView()

  required init(frame: NSRect) {
    super.init(frame: frame)
    awayFill.cornerRadius = Metrics.Row.cornerRadius
    NSLayoutConstraint.activate([
      icon.widthAnchor.constraint(equalToConstant: Metrics.Row.iconSize),
      icon.heightAnchor.constraint(equalToConstant: Metrics.Row.iconSize),
    ])
    placeLeading(icon, gap: Metrics.Row.titleGap)
    placeBadge(peekBadge)
    // Behind the icon, which the button covers to take its presses.
    box.addSubview(constrained: backFill, positioned: .below, relativeTo: icon)
    box.addSubview(constrained: awayFill, positioned: .below, relativeTo: icon)
    box.addSubview(constrained: slash)
    box.addSubview(constrained: backButton, positioned: .below, relativeTo: button)
    let size = Metrics.PinnedRow.backButtonSize
    backLeading = backButton.leadingAnchor.constraint(
      equalTo: icon.leadingAnchor, constant: -Metrics.PinnedRow.backButtonLeading)
    backSize = [
      backButton.widthAnchor.constraint(equalToConstant: size), backButton.heightAnchor.constraint(equalToConstant: size),
    ]
    NSLayoutConstraint.activate(backSize + [backLeading] + [
      // The "/" in the middle of its 10 points after the icon.
      slash.centerXAnchor.constraint(equalTo: icon.trailingAnchor, constant: Metrics.PinnedRow.slashWidth / 2),
      // The glyph's own middle is a point below its line's.
      slash.centerYAnchor.constraint(equalTo: pill.centerYAnchor, constant: -1),
      awayFill.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: Metrics.PinnedRow.hoverFillLeading),
      awayFill.trailingAnchor.constraint(equalTo: pill.trailingAnchor),
      awayFill.topAnchor.constraint(equalTo: pill.topAnchor),
      awayFill.bottomAnchor.constraint(equalTo: pill.bottomAnchor),
      // The button: the pill's leading end, from 9 pt before the icon.
      backButton.centerYAnchor.constraint(equalTo: icon.centerYAnchor),
      backFill.leadingAnchor.constraint(equalTo: backButton.leadingAnchor),
      backFill.trailingAnchor.constraint(equalTo: backButton.trailingAnchor),
      backFill.topAnchor.constraint(equalTo: backButton.topAnchor),
      backFill.bottomAnchor.constraint(equalTo: backButton.bottomAnchor),
    ])
    titleLabel.setAccessibilityIdentifier("clair.tabTitle")
    box.setAccessibilityIdentifier("clair.pinRow")
    box.elementOrder = { [unowned self] in
      [
        sharedRing, recordingDot, icon, iconPicker?.picker, slash, speakerView, field, titleLabel, line, backButton,
        button, peekBadge,
      ]
    }
    peekBadge.isHidden = true
    slash.isHidden = true
    backButton.isHidden = true
    backButton.onHover = { [weak self] _ in self?.hoverChanged() }
  }

  override func show(_ content: TabListContent, isSameRow: Bool) {
    guard case .pin(let content) = content else { return }
    let previous = self.content
    self.content = content
    let pin = content.pin, pinID = pin.pinID
    let actions = content.actions
    if !isSameRow || previous?.pin !== pin || previous?.tabState !== content.tabState
      || previous?.peekState !== content.peekState
      || content.tabState == nil && previous?.tab !== content.tab
      || content.peekState == nil && previous?.peek !== content.peek
    {
      box.needsLayout = true
    }
    if let rename = content.rename {
      let title = PinsLogic.title(of: pin, tab: content.currentTab)
      showRename(
        RenameField.Content(rename: rename, text: pin.name ?? title, placeholder: pin.title) { [weak actions] change in
          actions?.endRenaming(.pin(pinID), change: change)
        })
    } else {
      showRename(nil)
    }
    showIconPicker(content.iconEdit)
    let navigated = PinsLogic.isNavigatedAway(pin)
    backButton.setHidden(!navigated)
    // The title, or the speaker, after the "/", or the gap from the icon.
    iconGap = navigated ? Metrics.PinnedRow.slashWidth : nil
    let isRenamed = content.rename != nil
    showSpeaker(
      of: isRenamed ? nil : content.tab,
      animated: isSameRow && isRenamed == (previous?.rename != nil) && window?.isVisible == true
    ) { [weak actions] tab in
      actions?.setMuted(!tab.isMuted, pin: pinID)
    }
    backButton.onClick = { [weak actions] in actions?.returnToPinnedURL(pinID) }
    peekBadge.setHidden(content.peek == nil || isRenamed)
    updateTrailing()
    let button = PinsLogic.rowButton(isSelected: content.isActive)
    self.button.show(
      button.systemImage, help: button.help, shortcut: button.shortcut,
      identifier: button == .closeKeepingPin ? "clair.pinClose" : "clair.pinRemove", animated: isSameRow)
    let click = buttonAction(of: content)
    self.button.onClick = { [weak self] in
      if button == .closeKeepingPin { self?.kick() }
      click()
    }
    updateAccessibilitySelected()
    box.onAccessibilityPress = { [weak actions] in actions?.openPin(pinID) }
    isShowingAnotherRow = !isSameRow
    hoverChanged()
    isShowingAnotherRow = false
  }

  /// What the row's button does, and a middle click: closes the selected
  /// pinned tab's page and keeps the pin, and removes any other pin.
  private func buttonAction(of content: Content) -> () -> Void {
    let pinID = content.pin.pinID
    let button = PinsLogic.rowButton(isSelected: content.isActive)
    return { [weak actions = content.actions] in
      switch button {
      case .closeKeepingPin: actions?.closeKeepingPin(pinID)
      case .removePin: actions?.removePin(pinID)
      }
    }
  }

  /// While `show` gives the cell another row's content.
  private var isShowingAnotherRow = false

  /// Reads the pin's tab as it is now.
  override func layoutRow() {
    guard let content else { return }
    let pin = content.pin, tab = content.currentTab
    let title = PinsLogic.title(of: pin, tab: tab)
    updateIcon()
    let indicators = tab?.indicators ?? []
    showRecording(indicators)
    let back = Metrics.PinnedRow.backButton(isRecording: indicators.usesCameraOrMicrophone)
    if backLeading.constant != -back.leading { backLeading.constant = -back.leading }
    for constraint in backSize where constraint.constant != back.size { constraint.constant = back.size }
    shapeBackFill()
    showTitle(title, hint: .rename)
    backButton.titleTooltip = TitleTooltip(title: title, hint: .backToPinnedURL)
    if box.accessibilityLabel() != title { box.setAccessibilityLabel(title) }
    if let peek = content.currentPeek { peekBadge.show(peek) }
    // A pinned tab that isn't open goes by its pinned URL.
    readDeveloperMode(content.developerMode, url: tab?.url ?? pin.url, displayHost: tab?.displayHost)
    updateLine(animated: false)
  }

  /// The line under the title: Back to Pinned URL under the pointer, or the
  /// page's host and port in developer mode.
  private func updateLine(animated: Bool) {
    let text = isBackHovered ? Self.backText : developerHost
    // A layout pass, whatever it's for, leaves a line on its way be.
    guard animated || text != shownLine else { return }
    shownLine = text
    showLine(text, animated: animated)
  }
  private var shownLine: String?

  /// The page's icon, which turns into the pinned page's under the pointer,
  /// as Back to Pinned URL.
  private func updateIcon() {
    guard let content else { return }
    let pin = content.pin, tab = content.currentTab
    icon.icon =
      isBackHovered
      ? .row(PinsLogic.icon(of: pin, tab: nil), isLoading: false)
      : .row(PinsLogic.rowIcon(of: pin, tab: tab), isLoading: tab?.isLoading == true)
  }

  private var isBackHovered: Bool { !backButton.isHidden && backButton.isHovered }

  override func hoverChanged() {
    guard let content else { return }
    let look = HoverLook(
      isActive: showsActive, isAway: !backButton.isHidden, isHovered: box.isHovered, isBackHovered: isBackHovered)
    pill.showRow(isActive: showsActive, isHovered: look.fillsPill, isSelected: isSelected)
    // A selected row keeps the selection's fill under the pointer, whole.
    awayFill.fill = look.fillsAfterIcon && !isSelected ? SidebarFill.hoverColor : nil
    // A field takes the button's room.
    setButtonHidden(!look.showsButton || content.rename != nil, keepingIconPlace: isBackHovered)
    // The icon turns into Back to Pinned URL under the pointer, covering
    // the "/", and the title moves up for a line under it. The button is the
    // pill's leading end, in the same tint on any row, darker while the mouse
    // is down.
    updateIcon()
    backFill.fill =
      !isBackHovered ? nil : backButton.isPressed ? PinFill.backButtonPressedColor : PinFill.backButtonColor
    shapeBackFill()
    slash.setHidden(!look.showsSlash)
    // A cell given another row shows it at once: the line of the row before
    // doesn't fade out over this one.
    if isShowingAnotherRow {
      shownLine = nil
      showLine(nil)
    }
    updateLine(animated: !isShowingAnotherRow && window?.isVisible == true && !reducesMotion())
    updateDeveloperOutline()
  }

  /// What a pinned tab's row shows under the pointer. Away from its pinned
  /// URL and not selected, the row fills only after its icon, which stays
  /// outside the fill, without its "/"; under Back to Pinned URL nothing
  /// fills but the button, and the row's − or × goes.
  struct HoverLook: Equatable {
    /// The whole pill takes the hovered row's fill.
    let fillsPill: Bool
    /// The fill starts after the icon.
    let fillsAfterIcon: Bool
    let showsSlash: Bool
    /// The row's − or ×.
    let showsButton: Bool

    init(isActive: Bool, isAway: Bool, isHovered: Bool, isBackHovered: Bool) {
      let splits = isAway && !isActive
      fillsPill = isHovered && !splits
      fillsAfterIcon = splits && isHovered && !isBackHovered
      showsSlash = isAway && !isBackHovered && !fillsAfterIcon
      showsButton = isHovered && !isBackHovered
    }
  }

  /// Back to Pinned URL's fill: the pill's leading end, with the pill's
  /// corners there and, on the selected row, a straight edge after the icon;
  /// or a rounded square of its own beside the recording dot.
  private func shapeBackFill() {
    let isFlush = recordingDot?.isHidden != false
    let radius = isFlush ? Metrics.Row.cornerRadius : Metrics.PinnedRow.recordingBackButtonRadius
    if backFill.cornerRadius != radius { backFill.cornerRadius = radius }
    backFill.maskedCorners = isFlush && showsActive ? PillView.leadingCorners : PillView.allCorners
  }

  // MARK: Clicks

  override func doubleClick(at point: NSPoint, after interval: TimeInterval?) {
    guard let content, box.frame.contains(point) else { return }
    content.actions?.beginRenaming(RowRename(row: .pin(content.pin.pinID)))
  }

  override func middleClickAction(at point: NSPoint) -> (() -> Void)? {
    guard let content, box.frame.contains(point) else { return nil }
    return buttonAction(of: content)
  }

  override func menuEntries(at point: NSPoint) -> [MenuBuilder.Entry]? {
    guard let content, box.frame.contains(point) else { return nil }
    return PinMenus.pinnedItems(
      pin: content.pin, tab: content.currentTab, moveTargets: content.moveTargets, actions: content.actions)
  }
}

extension PageIconView.Icon {
  /// A page's icon in a row: its favicon or custom icon, a spinner while it
  /// loads without one, or the faint square.
  static func row(_ icon: TabIcon?, isLoading: Bool) -> Self {
    if let icon { return Self(icon) }
    return isLoading ? .spinner : .blank(.row)
  }

  init(_ icon: TabIcon) {
    switch icon {
    case .favicon(let favicon): self = .favicon(favicon)
    case .emoji(let emoji): self = .emoji(emoji)
    }
  }
}

/// Over a navigated-away pinned tab's icon: Back to Pinned URL, with its own
/// hover and tooltip.
final class BackToPinnedURLButton: TitledElementView {
  var onClick: () -> Void = {}
  private var isTracking = false {
    didSet { if isTracking != oldValue { onHover?(isHovered) } }
  }
  /// Whether the mouse is down on it, which darkens its fill.
  var isPressed: Bool { isTracking }
  init() {
    super.init(.button, identifier: "clair.backToPinnedURL")
    setAccessibilityLabel(
      String(
        localized: "Back to Pinned URL", bundle: #bundle,
        comment: "A pinned tab's icon while the tab is away from its pinned page. Returns to that page."))
    onAccessibilityPress = { [weak self] in self?.onClick() }
  }

  override var mouseDownCanMoveWindow: Bool { false }

  override func mouseDown(with event: NSEvent) {
    isTracking = true
  }

  override func mouseDragged(with event: NSEvent) {}

  override func mouseUp(with event: NSEvent) {
    guard isTracking else { return }
    isTracking = false
    if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick() }
  }
}

// MARK: The divider and "New Tab"

/// The line between the pinned section and "New Tab", with "↓ Clear" at its
/// trailing end while the pointer is over the sidebar, and "New Tab", one
/// above the other.
final class BoundaryCell: TabListCell {
  struct Content {
    let showsDivider: Bool
    let showsClear: Bool
    /// Whether the command bar is open for a new tab.
    let isHighlighted: Bool
    /// The Space header's menu, as in Arc, or nil.
    let menuItems: [MenuBuilder.Entry]?
    weak var actions: (any WindowActions)?
  }

  private var content: Content?
  private let column = NSStackView()
  private let divider = TodayDividerView()
  private let newTab = NewTabRowView()

  required init(frame: NSRect) {
    super.init(frame: frame)
    box.setAccessibilityElement(false)
    pill.isHidden = true
    column.orientation = .vertical
    column.alignment = .leading
    column.distribution = .fill
    column.spacing = 0
    for view in [divider, newTab] {
      column.addArrangedSubview(view)
      view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
    }
    box.addSubview(constrained: column)
    NSLayoutConstraint.activate([
      column.leadingAnchor.constraint(equalTo: box.leadingAnchor),
      column.trailingAnchor.constraint(equalTo: box.trailingAnchor),
      column.topAnchor.constraint(equalTo: box.topAnchor),
      divider.heightAnchor.constraint(equalToConstant: Metrics.Divider.height),
      newTab.heightAnchor.constraint(equalToConstant: Metrics.Row.pitch),
    ])
  }

  override func show(_ content: TabListContent, isSameRow: Bool) {
    guard case .boundary(let content) = content else { return }
    self.content = content
    let actions = content.actions
    divider.setHidden(!content.showsDivider)
    divider.onClear = { [weak actions] in actions?.clearToday() }
    divider.setShowsClear(content.showsClear, animated: isSameRow && window?.isVisible == true)
    newTab.isHighlighted = content.isHighlighted
    newTab.onClick = { [weak actions] in actions?.newTab() }
  }

  /// A press draws "New Tab" smaller, not the divider and Clear above it.
  override func updateScale(animated: Bool) {
    newTab.setShrunk(isPressed, animated: animated && !reducesMotion())
  }

  func isNewTab(at point: NSPoint) -> Bool {
    box.frame.contains(point) && newTab.frame.contains(convert(point, to: column))
  }

  override func updateHover() { newTab.updateHover() }

  override func click(at point: NSPoint) {
    if isNewTab(at: point) { newTab.onClick() }
  }

  override func menuEntries(at point: NSPoint) -> [MenuBuilder.Entry]? {
    isNewTab(at: point) ? content?.menuItems : nil
  }
}

/// The divider, with Clear: the line from its leading inset to its trailing
/// one, or to Clear while Clear shows.
final class TodayDividerView: ElementView {
  /// Between the line and Clear.
  private static let gap: CGFloat = 6
  private static let inset: CGFloat = 10
  private static let thickness: CGFloat = 0.5

  private let line = PillView()
  private let clear = ClearButtonView()
  private var lineToEdge: NSLayoutConstraint!
  private var lineToClear: NSLayoutConstraint!
  private(set) var showsClear = false

  var onClear: () -> Void {
    get { clear.onClick }
    set { clear.onClick = newValue }
  }

  init() {
    super.init(.group, identifier: "clair.todayDivider")
    line.fill = PinFill.dividerColor
    clear.setShown(false, animated: false)
    addSubview(constrained: line)
    addSubview(constrained: clear)
    lineToEdge = line.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.inset)
    lineToClear = line.trailingAnchor.constraint(equalTo: clear.leadingAnchor, constant: -Self.gap)
    // A divider narrower than Clear and its insets cuts the line to nothing
    // before it moves Clear.
    lineToClear.priority = .init(999)
    NSLayoutConstraint.activate([
      line.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.inset),
      line.topAnchor.constraint(equalTo: topAnchor, constant: Metrics.Divider.hairlineY),
      line.heightAnchor.constraint(equalToConstant: Self.thickness),
      lineToEdge,
      clear.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.inset),
      clear.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  /// Shows Clear, fading, with the line making room, in an animation group;
  /// at once when not `animated`.
  func setShowsClear(_ shows: Bool, animated: Bool) {
    guard shows != showsClear || !animated else { return }
    showsClear = shows
    clear.setShown(shows, animated: animated) { [self] isAnimated in
      lineToEdge.isActive = !shows
      lineToClear.isActive = shows
      if isAnimated { layoutSubtreeIfNeeded() }
    }
  }

  // MARK: Accessibility

  /// The line and Clear.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    let frame = showsClear ? line.frame.union(clear.frame) : line.frame
    return window.convertToScreen(convert(frame, to: nil))
  }
}

/// Clear, which closes the unpinned tabs: an `IconButton` whose content, the
/// arrow and the label in a row, gives its size. It fades in and out, and
/// acts only while it shows.
final class ClearButtonView: FadingIconButton {
  /// Where it is, as in Arc.
  enum Place {
    /// On the line above the unpinned tabs: "↓ Clear", a little fainter than
    /// the sidebar's other secondary text, and stronger under the pointer.
    case divider
    /// Beside an incognito window's badge: "Clear" alone, as dim as the
    /// badge's label, in a 28 pt box that fills under the pointer, where the
    /// label is light grey, and white under a press.
    case incognitoBadge
  }

  static let badgeHeight: CGFloat = 28
  static let badgePadding: CGFloat = 10.5
  static let badgeCornerRadius: CGFloat = 8
  private static let gap: CGFloat = 3

  /// The arrow and the label, in the button's colour.
  private final class Content: NSStackView, TintedGlyph {
    private let arrow: NSImageView
    private let label: NSTextField

    var tint: NSColor {
      didSet {
        arrow.contentTintColor = tint
        label.textColor = tint
      }
    }

    init(arrow: NSImageView, label: NSTextField) {
      self.arrow = arrow
      self.label = label
      tint = label.textColor ?? .labelColor
      super.init(frame: .zero)
      for view in [arrow, label] { addArrangedSubview(view) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
  }

  private let place: Place
  private let arrow: NSImageView
  private let label: NSTextField
  private let rest: NSColor
  private static let hovered = NSColor.primary(opacity: 0.8)

  init(place: Place = .divider) {
    self.place = place
    let rest: NSColor = place == .divider ? .secondary(opacity: 0.75) : .primary(opacity: 0.4)
    self.rest = rest
    arrow = NSImageView.symbol("arrow.down", size: 9, weight: .bold, color: rest)
    label = NSTextField.label(
      String(
        localized: "Clear", bundle: #bundle,
        comment: """
          Button at the end of the line above the sidebar's unpinned tabs, and beside an incognito window's \
          "Incognito" badge. Closes the unpinned tabs.
          """),
      font: .systemFont(ofSize: 11, weight: place == .divider ? .medium : .semibold), color: rest, isElement: false)
    let content = Content(arrow: arrow, label: label)
    content.orientation = .horizontal
    content.alignment = .centerY
    content.distribution = .fill
    content.spacing = Self.gap
    super.init(glyph: .view(content), size: .zero)
    foreground = rest
    // The label's padding is the arrow's gap and the button's edge.
    label.setContentCompressionResistancePriority(.control, for: .horizontal)
    switch place {
    case .divider:
      hasHoverBackground = false
    case .incognitoBadge:
      arrow.isHidden = true
      content.edgeInsets = NSEdgeInsets(top: 0, left: Self.badgePadding, bottom: 0, right: Self.badgePadding)
      cornerRadius = Self.badgeCornerRadius
      // As Arc's there: the fill and the label change at once.
      fadesHoverBackground = false
      // The label turns white under a press, at once.
      showsPress = false
      heightAnchor.constraint(equalToConstant: Self.badgeHeight).isActive = true
    }
    help = String(
      localized: "Clear unpinned tabs", bundle: #bundle,
      comment: """
        Tooltip of the sidebar's Clear button, which closes the tabs below the pinned ones, or an incognito \
        window's tabs.
        """)
    shortcut = ["⇧", "⌘", "K"]
    setAccessibilityIdentifier("clair.clearToday")
  }

  /// Its content's size, not a fixed one.
  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric) }

  override func hoverChanged(_ isHovered: Bool) {
    super.hoverChanged(isHovered)
    updateColor()
  }

  override func pressChanged() {
    if place == .incognitoBadge { updateColor() }
  }

  private func updateColor() {
    foreground = place == .incognitoBadge && isPressed ? .primary(opacity: 1) : hover.isHovered ? Self.hovered : rest
  }

  override func accessibilityLabel() -> String? { label.stringValue }
}

/// "New Tab", drawn as the open tab's row while the command bar is open for a
/// new tab. The table clicks it.
final class NewTabRowView: ElementView {
  static let title = String(
    localized: "New Tab", bundle: #bundle,
    comment: "The row below the sidebar's pinned tabs, and the item in the sidebar's + menu. Opens a new tab.")

  var onClick: () -> Void = {}
  var isHighlighted = false {
    didSet { if isHighlighted != oldValue { updateLook() } }
  }
  /// Whether it draws smaller about its middle, as a pressed row does.
  private(set) var isShrunk = false

  func setShrunk(_ shrunk: Bool, animated: Bool) {
    guard shrunk != isShrunk else { return }
    isShrunk = shrunk
    updateScale(spring: animated && window != nil ? TabListPress.spring : nil)
  }

  private let pill = PillView()
  private let plus = NSImageView.symbol("plus", size: 15, weight: .medium)
  private let label = NSTextField.label(
    NewTabRowView.title, font: Metrics.Row.titleFont, color: .secondaryLabelColor, isElement: false,
    takesClicks: false)
  private lazy var hover = HoverTracker(self) { [weak self] _ in self?.updateLook() }

  init() {
    super.init(.button, identifier: "clair.newTabRow")
    wantsLayer = true
    setAccessibilityLabel(Self.title)
    onAccessibilityPress = { [weak self] in self?.onClick() }
    pill.cornerRadius = Metrics.Row.cornerRadius
    for view in [pill, plus, label] { addSubview(constrained: view) }
    // Cut short with an ellipsis where the sidebar is too narrow for it.
    let labelEnd = label.trailingAnchor.constraint(
      lessThanOrEqualTo: trailingAnchor, constant: -Metrics.Row.titleTrailing)
    labelEnd.priority = .init(999)
    NSLayoutConstraint.activate([
      pill.leadingAnchor.constraint(equalTo: leadingAnchor), pill.trailingAnchor.constraint(equalTo: trailingAnchor),
      pill.topAnchor.constraint(equalTo: topAnchor, constant: Metrics.Row.pillInset),
      pill.heightAnchor.constraint(equalToConstant: Metrics.Row.pillHeight),
      // In the middle of where a row's favicon is, and the title where a
      // row's starts.
      plus.centerXAnchor.constraint(
        equalTo: leadingAnchor, constant: Metrics.Row.horizontalPadding + Metrics.Row.iconSize / 2),
      plus.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
      label.leadingAnchor.constraint(
        equalTo: leadingAnchor, constant: Metrics.Row.horizontalPadding + Metrics.Row.iconSize + Metrics.Row.titleGap),
      label.centerYAnchor.constraint(equalTo: pill.centerYAnchor), labelEnd,
    ])
  }

  private func updateLook() {
    pill.showRow(isActive: isHighlighted, isHovered: hover.isHovered)
    let ink: NSColor = isHighlighted ? .labelColor : .secondaryLabelColor
    label.textColor = ink
    plus.contentTintColor = ink
  }

  func updateHover() { hover.update() }

  /// The press's scale is a transform of its layer about its middle, in its
  /// own bounds.
  override func layout() {
    super.layout()
    updateScale(spring: nil)
  }

  private func updateScale(spring: SpringCurve?) {
    layer?.scale(
      to: isShrunk ? TabListPress.rowScale : 1, about: NSPoint(x: bounds.midX, y: bounds.midY), spring: spring)
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
  }
}
