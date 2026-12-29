// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The newest downloads, over the bottom of the tab list while the pointer is on
/// the downloads button or on them: rows alone, with no panel behind them, the
/// newest at the bottom, nearest the button. The sidebar's root places it, says
/// how much room it has, and hides what's behind it.
///
/// It reaches down to the button, below its rows, so that a pointer on its way
/// between the two stays over it; it takes no clicks there.
///
/// It reads the model's downloads as it updates its constraints, keeping each row
/// by its download. Opening and closing, asking where the files are and saying that
/// they were seen follow the model in a `ModelEffect`.
final class DownloadsListView: NSView {
  private typealias M = Metrics.DownloadsList
  /// How far below its rows it reaches: over the room under them and the footer's
  /// above the button.
  static let reach = M.bottomInset + (Metrics.Footer.height - Metrics.IconButton.regular) / 2
  static let animationKey = "clair.downloadsList"

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  private let pointer: DownloadsListHover
  private let stack = NSStackView()
  /// The rows, the newest last.
  private(set) var rows: [DownloadRowView] = []
  /// Where each finished download's file was when the list last looked: as it
  /// opened, or as the download finished or was used since.
  private var files: [String: DownloadFile] = [:]
  /// How many rows there's room for, which the root says as it's laid out.
  var room = DownloadsLogic.maximumRows {
    didSet { if room != oldValue { needsUpdateConstraints = true } }
  }
  /// Runs as it's laid out.
  var onLayout: () -> Void = {}
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  private var isOpen = false
  private var effect: ModelEffect?
  /// Hides the list once its rows have gone.
  private var closing: Timer?
  /// Counts up how long ago the files came, a second at a time.
  private(set) var clock: Timer?
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] in self?.pointer.isOverList = $0 }

  init(model: BrowserWindowModel, actions: (any WindowActions)?, pointer: DownloadsListHover) {
    self.model = model
    self.actions = actions
    self.pointer = pointer
    super.init(frame: .zero)
    wantsLayer = true
    isHidden = true
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityLabel(DownloadsButtonView.name)
    setAccessibilityIdentifier("clair.downloadsList")
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.distribution = .fill
    stack.spacing = M.spacing
    addSubview(constrained: stack)
    // Gives way in a sidebar with no width, as while it's hidden.
    let trailing = stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -M.inset)
    trailing.priority = .sidebarWidth - 10
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: M.inset), trailing,
      stack.topAnchor.constraint(equalTo: topAnchor),
      stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.reach),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  isolated deinit {
    closing?.invalidate()
    clock?.invalidate()
  }

  override var isFlipped: Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
    if window == nil {
      effect = nil
      HoverTracker.uncover(self)
      // Closed until it's in a window again, as when a revealed sidebar is docked:
      // it opens there if the model still has it open.
      isOpen = false
      for row in rows { row.isListOpen = false }
      endClosing()
      followClock()
    } else if effect == nil {
      HoverTracker.cover(self)
      effect = ModelEffect { [weak self] in self?.followModel() }
    }
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidHide() {
    super.viewDidHide()
    hover.update()
  }

  // MARK: The model

  private func followModel() {
    let isOpen = model.isDownloadsListOpen
    let downloads = isOpen ? model.downloads : []
    let hasUnseen = isOpen && model.hasUnseenDownloads
    ModelEffect.untracked { [weak self] in self?.follow(isOpen: isOpen, downloads: downloads, hasUnseen: hasUnseen) }
  }

  private func follow(isOpen: Bool, downloads: [any ClairDownload], hasUnseen: Bool) {
    let changes = isOpen != self.isOpen
    if isOpen {
      // Each time it opens, and not on a timer: it costs a look at the disk.
      if changes { files = [:] }
      for download in downloads.prefix(DownloadsLogic.maximumRows)
      where download.state == .complete && files[download.downloadID] == nil {
        look(for: download.downloadID)
      }
      if changes || hasUnseen { actions?.downloadsListOpened() }
    }
    if changes {
      self.isOpen = isOpen
      if isOpen { open() } else { close() }
    }
    followClock()
  }

  /// Asks where a finished download's file is now.
  @discardableResult
  private func look(for downloadID: String) -> URL? {
    let url = actions?.downloadedFile(downloadID)
    let file = url.map(DownloadFile.at) ?? .gone
    if files[downloadID] != file {
      files[downloadID] = file
      needsUpdateConstraints = true
    }
    return url
  }

  /// The model's newest downloads, each row kept by its download. What the column
  /// holds changes here, not in a layout pass. A list that's closing keeps the
  /// rows it had.
  override func updateConstraints() {
    if model.isDownloadsListOpen { showDownloads(DownloadsLogic.listed(model.downloads, room: room)) }
    super.updateConstraints()
  }

  override func layout() {
    super.layout()
    onLayout()
  }

  private func showDownloads(_ downloads: [any ClairDownload]) {
    var kept: [String: DownloadRowView] = [:]
    for row in rows { kept[row.downloadID] = row }
    var shown: [DownloadRowView] = []
    for download in downloads {
      let row = kept.removeValue(forKey: download.downloadID) ?? makeRow(download.downloadID)
      row.show(download, file: files[download.downloadID])
      shown.append(row)
    }
    for row in kept.values { row.removeFromSuperview() }
    // In order, and only when that changed: a row taken out of its window
    // loses its press. The stack's views are put in order where they are,
    // which is also VoiceOver's.
    if shown.map(ObjectIdentifier.init) != rows.map(ObjectIdentifier.init) {
      for (index, row) in shown.enumerated() {
        if row.superview !== stack {
          stack.insertArrangedSubview(row, at: index)
          row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        } else if stack.arrangedSubviews.firstIndex(of: row) != index {
          stack.removeArrangedSubview(row)
          stack.insertArrangedSubview(row, at: index)
        }
      }
      stack.orderSubviews(shown)
    }
    rows = shown
  }

  private func makeRow(_ downloadID: String) -> DownloadRowView {
    let row = DownloadRowView(downloadID: downloadID)
    row.actions = actions
    row.isListOpen = isOpen
    row.onOpen = { [weak self] in
      // A file that's gone since the list opened shows so, and doesn't open.
      guard let self, self.look(for: downloadID) != nil else { return }
      self.actions?.openDownload(downloadID)
    }
    row.findFile = { [weak self] in self?.look(for: downloadID) }
    row.onHold = { [weak self] isHeld in
      guard let self else { return }
      // Where the pointer is by now, which decides whether the list stays.
      if !isHeld { self.hover.update() }
      self.pointer.isHeld = isHeld
    }
    return row
  }

  // MARK: Opening and closing

  private func open() {
    closing?.invalidate()
    closing = nil
    isHidden = false
    // The rows are there, and in their places, before they move to them.
    needsUpdateConstraints = true
    superview?.layoutSubtreeIfNeeded()
    for row in rows { row.isListOpen = true }
    // At once: in a window that isn't key, AppKit only asks for the tracking areas
    // with the pointer's next move, and the list would close before it had seen
    // the pointer come from the button.
    hover.update()
    for row in rows { row.followPointer() }
    for (index, row) in rows.reversed().enumerated() {
      row.alphaValue = 1
      guard let layer = row.layer, !reducesMotion() else { continue }
      // Turned back as it closes, a row goes on from where it is.
      let shown = Shown(of: layer)
      let offset = shown?.offset ?? M.openOffset + M.openStep * CGFloat(index)
      let move = CASpringAnimation(keyPath: "position.y", curve: M.openSpring)
      move.isAdditive = true
      move.fromValue = Self.down(offset, for: layer)
      move.toValue = 0
      let fade = CASpringAnimation(keyPath: "opacity", curve: M.openSpring)
      fade.fromValue = shown?.opacity ?? 0
      fade.toValue = 1
      run(move, fade, on: layer, after: 0)
    }
  }

  private func close() {
    for row in rows { row.isListOpen = false }
    guard !reducesMotion(), window != nil, !rows.isEmpty else {
      endClosing()
      return
    }
    for (index, row) in rows.reversed().enumerated() {
      guard let layer = row.layer else { continue }
      let shown = Shown(of: layer)
      row.alphaValue = 0
      let move = CABasicAnimation(keyPath: "position.y")
      move.isAdditive = true
      move.fromValue = Self.down(shown?.offset ?? 0, for: layer)
      move.toValue = Self.down(M.closeOffset, for: layer)
      let fade = CABasicAnimation(keyPath: "opacity")
      fade.fromValue = shown?.opacity ?? 1
      fade.toValue = 0
      for animation in [move, fade] {
        animation.duration = M.closeDuration
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      }
      run(move, fade, on: layer, after: M.closeStagger * Double(index))
    }
    // By the clock, not by the animation, which a window out of sight may never
    // finish.
    let timer = Timer(timeInterval: M.closeDuration + M.closeStagger * Double(rows.count - 1), repeats: false) {
      [weak self] _ in MainActor.assumeIsolated { self?.endClosing() }
    }
    RunLoop.main.add(timer, forMode: .common)
    closing = timer
  }

  /// The rows have gone: the list is out of sight, and of VoiceOver's.
  private func endClosing() {
    closing?.invalidate()
    closing = nil
    isHidden = true
    for row in rows { row.layer?.removeAnimation(forKey: Self.animationKey) }
  }

  /// Where a row that moves is drawn now.
  private struct Shown {
    let offset: CGFloat
    let opacity: Float

    init?(of layer: CALayer) {
      guard layer.animation(forKey: DownloadsListView.animationKey) != nil, let shown = layer.presentation() else {
        return nil
      }
      offset = DownloadsListView.down(shown.position.y - layer.position.y, for: layer)
      opacity = shown.opacity
    }
  }

  /// `distance` down the screen, as a translation of `layer` in the layer it's
  /// in, and back.
  private static func down(_ distance: CGFloat, for layer: CALayer) -> CGFloat {
    layer.superlayer?.contentsAreFlipped() == false ? -distance : distance
  }

  private func run(_ move: CAAnimation, _ fade: CAAnimation, on layer: CALayer, after delay: TimeInterval) {
    let group = CAAnimationGroup()
    group.animations = [move, fade]
    group.duration = max(move.duration, fade.duration)
    // Where it starts from until it does.
    group.fillMode = .backwards
    group.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + delay
    layer.add(group, forKey: Self.animationKey)
  }

  // MARK: The clock

  /// Runs while the list is open with a file that came a while ago.
  private func followClock() {
    guard isOpen, window != nil, model.downloads.contains(where: { $0.state == .complete }) else {
      clock?.invalidate()
      clock = nil
      return
    }
    guard clock == nil else { return }
    let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.rows.forEach { $0.updateStatus() } }
    }
    RunLoop.main.add(timer, forMode: .common)
    clock = timer
  }

  // MARK: The mouse

  /// The rows take the clicks, and the room between them keeps them from the tabs
  /// behind. A list that's closing, and the room under the rows, take none.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard model.isDownloadsListOpen, let superview,
      convert(point, from: superview).y < bounds.maxY - Self.reach
    else { return nil }
    return super.hitTest(point)
  }

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {}
}

/// A download: its picture, its name over its status, and what can be done with it
/// at the trailing end. The whole row takes the pointer's fill. VoiceOver reads it
/// as one element. A click on it, away from its buttons, opens a file that's there,
/// and a drag takes the file out. A finished one's menu does the same, and takes the
/// download off the list.
///
/// A file that's gone has its name struck through, and its row offers only to
/// leave the list.
final class DownloadRowView: NSView, NSDraggingSource {
  private typealias M = Metrics.DownloadsList

  let downloadID: String
  weak var actions: (any WindowActions)?
  /// Opens the file.
  var onOpen: () -> Void = {}
  /// Where the file is, as a drag starts or the menu opens, or nil when it's gone.
  var findFile: () -> URL? = { nil }
  /// The list has to stay open, wherever the pointer is, while the file is dragged
  /// or the menu is open.
  var onHold: (Bool) -> Void = { _ in }

  private let picture = DownloadPictureView()
  let name = NSTextField.label(
    font: .systemFont(ofSize: M.nameFontSize), color: DownloadsInk.nameColor, isElement: false, takesClicks: false)
  let status = NSTextField.label(
    font: .systemFont(ofSize: M.statusFontSize), color: DownloadsInk.statusColor, isElement: false, takesClicks: false)
  private let controls = NSStackView()
  let symbolButton = RowSymbolButton()
  let keepButton = RowSymbolButton()
  let deleteButton = RowSymbolButton()
  /// The text's end: before the controls, or the row's own.
  private var textEnds: [NSLayoutConstraint] = []

  /// What it shows.
  private var download: (any ClairDownload)?
  private var file: DownloadFile?
  private(set) var control = DownloadsLogic.Control.none
  private var fileName = ""

  /// Whether the list is open: a closing one lights no row.
  var isListOpen = false {
    didSet { if isListOpen != oldValue { fillChanged() } }
  }
  private var isPressed = false {
    didSet { if isPressed != oldValue { fillChanged() } }
  }
  private var isMenuOpen = false {
    didSet { if isMenuOpen != oldValue { fillChanged() } }
  }
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in self?.fillChanged() }
  /// Whether it's drawn for a drag: on the pointer's fill, without its controls.
  private var isDrawnForDrag = false

  init(downloadID: String) {
    self.downloadID = downloadID
    super.init(frame: .zero)
    wantsLayer = true
    layerContentsRedrawPolicy = .onSetNeedsDisplay
    translatesAutoresizingMaskIntoConstraints = false
    name.lineBreakMode = .byTruncatingMiddle
    controls.orientation = .horizontal
    controls.alignment = .centerY
    controls.distribution = .fill
    controls.spacing = 0
    controls.hugsItsViewsAcross()
    for button in [keepButton, deleteButton, symbolButton] {
      controls.addArrangedSubview(button)
      controls.holds(button)
    }
    keepButton.show(.keep)
    deleteButton.show(.delete)
    keepButton.onClick = { [weak self] in self?.keepDownload() }
    deleteButton.onClick = { [weak self] in self?.discardDownload() }
    symbolButton.onClick = { [weak self] in self?.symbolButtonClicked() }
    for view in [picture, name, status, controls] as [NSView] { addSubview(constrained: view) }
    // The text is cut short below the sidebar's chosen width, which gives a
    // hidden sidebar's row no width at all.
    for label in [name, status] {
      let end = label.trailingAnchor.constraint(lessThanOrEqualTo: controls.leadingAnchor)
      end.priority = .sidebarWidth - 20
      textEnds.append(end)
    }
    let end = controls.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -M.buttonInset)
    end.priority = .sidebarWidth - 10
    NSLayoutConstraint.activate(
      textEnds + [
        heightAnchor.constraint(equalToConstant: M.rowHeight), end,
        picture.leadingAnchor.constraint(equalTo: leadingAnchor, constant: M.pictureInset),
        picture.centerYAnchor.constraint(equalTo: centerYAnchor),
        name.leadingAnchor.constraint(equalTo: leadingAnchor, constant: M.textLeading),
        status.leadingAnchor.constraint(equalTo: leadingAnchor, constant: M.textLeading),
        name.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -M.nameRise),
        status.centerYAnchor.constraint(equalTo: centerYAnchor, constant: M.statusDrop),
        controls.centerYAnchor.constraint(equalTo: centerYAnchor),
      ])
    setAccessibilityIdentifier("clair.downloadRow")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  // MARK: The download

  /// Whether there's a file to open and to drag.
  private var hasFile: Bool { isFinished && !isGone }
  private var isFinished: Bool { download?.state == .complete && download?.needsDecision == false }
  var isGone: Bool { file == .gone }

  /// Shows the download as it is now, with its file where it was found.
  func show(_ download: any ClairDownload, file: DownloadFile?) {
    self.download = download
    let isNewFile = file != self.file
    self.file = file
    // Its present name, once it's finished.
    if case .at(let url) = file { fileName = url.lastPathComponent } else { fileName = download.fileName }
    control = DownloadsLogic.control(for: download, isGone: isGone)
    showName()
    updateStatus()
    showPicture(of: download, isNewFile: isNewFile)
    keepButton.isHidden = control != .decision
    deleteButton.isHidden = control != .decision
    let symbol = RowSymbolButton.Symbol(control)
    symbolButton.isHidden = symbol == nil
    if let symbol { symbolButton.show(symbol) }
    for end in textEnds {
      end.constant = control == .none ? M.buttonInset - M.textTrailing : -M.textTrailing
    }
  }

  private func showName() {
    let struck = isGone
    guard name.stringValue != fileName || (name.attributedStringValue.length > 0 && struck != nameIsStruck) else { return }
    nameIsStruck = struck
    guard struck else {
      name.stringValue = fileName
      return
    }
    // An attributed string brings its own font, colour and cut.
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingMiddle
    name.attributedStringValue = NSAttributedString(
      string: fileName,
      attributes: [
        .font: NSFont.systemFont(ofSize: M.nameFontSize), .foregroundColor: DownloadsInk.nameColor,
        .strikethroughStyle: NSUnderlineStyle.single.rawValue, .paragraphStyle: style,
      ])
  }
  private(set) var nameIsStruck = false

  /// The status as it reads now: a finished file's says how long ago it came.
  func updateStatus() {
    guard let download else { return }
    let text = download.warningText ?? DownloadsLogic.status(for: download)
    if status.stringValue != text { status.stringValue = text }
  }

  private func showPicture(of download: any ClairDownload, isNewFile: Bool) {
    switch DownloadsLogic.picture(of: download) {
    case .progress(let progress): picture.content = .progress(progress)
    case .warning: picture.content = .warning
    case .none: picture.content = .none
    case .file:
      guard isNewFile else { return }
      switch file {
      case .at(let url):
        let image = DownloadThumbnails.shared.picture(of: url, scale: window?.backingScaleFactor ?? 2) {
          [weak self] image in
          guard let self, self.file == .at(url) else { return }
          self.picture.content = .image(image, opacity: 1)
        }
        picture.content = .image(image, opacity: 1)
      case .gone: picture.content = .image(DownloadThumbnails.typeIcon(ofFileNamed: fileName), opacity: 0.5)
      case nil: picture.content = .none
      }
    }
  }

  // MARK: Actions

  private func keepDownload() { actions?.keepDownload(downloadID) }
  /// Deletes the file of a download Clair warns about. A finished one only leaves the
  /// list and the history: its file stays.
  private func discardDownload() { actions?.discardDownload(downloadID) }
  private func showInFinder() { actions?.showDownloadInFinder(downloadID) }

  /// The symbol button's click: what it does as the press began, and nothing
  /// when the button has changed since, so a press on Cancel doesn't retry a
  /// download that failed meanwhile.
  private func symbolButtonClicked() {
    let pressed = symbolButton.pressedSymbol ?? symbolButton.symbol
    symbolButton.pressedSymbol = nil
    guard pressed == symbolButton.symbol else { return }
    runSymbolButton()
  }

  private func runSymbolButton() {
    switch control {
    case .cancel: actions?.cancelDownload(downloadID)
    case .retry: actions?.resumeDownload(downloadID)
    case .showInFinder: showInFinder()
    case .decision, .none: break
    }
  }

  // MARK: The fill

  private var showsHover: Bool { isListOpen && (hover.isHovered || isMenuOpen) }

  private func fillChanged() {
    needsDisplay = true
    for button in [keepButton, deleteButton, symbolButton] { button.holdsFill = showsHover }
  }

  override func draw(_ dirtyRect: NSRect) {
    let fill: NSColor? =
      if isDrawnForDrag { SidebarFill.hoverColor
      } else if isListOpen, isPressed, hasFile { SidebarFill.activePillColor
      } else if showsHover || (isListOpen && isPressed) { SidebarFill.hoverColor
      } else { nil }
    guard let fill, let context = NSGraphicsContext.current?.cgContext else { return }
    context.addPath(.continuousRoundedRect(bounds, cornerRadius: M.cornerRadius))
    context.setFillColor(fill.cgColor)
    context.fillPath()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsDisplay = true
  }

  /// Looks where the pointer is.
  func followPointer() { hover.update() }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
  }

  override func viewDidHide() {
    super.viewDidHide()
    hover.update()
  }

  // MARK: The row's click and drag

  /// Where the press on the row began, until it's a drag.
  private var pressPoint: NSPoint?

  /// The row's, but for its buttons.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }
    return hit is NSButton ? hit : self
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }

  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.control) {
      if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
      return
    }
    pressPoint = event.locationInWindow
    isPressed = true
  }

  override func mouseDragged(with event: NSEvent) {
    guard hasFile, let start = pressPoint else { return }
    let point = event.locationInWindow
    guard hypot(point.x - start.x, point.y - start.y) > M.dragDistance else { return }
    pressPoint = nil
    guard let url = findFile() else {
      isPressed = false
      return
    }
    let item = NSDraggingItem(pasteboardWriter: url as NSURL)
    item.setDraggingFrame(bounds, contents: snapshot())
    onHold(true)
    beginDraggingSession(with: [item], event: event, source: self)
  }

  override func mouseUp(with event: NSEvent) {
    let opens = pressPoint != nil && hasFile && bounds.contains(convert(event.locationInWindow, from: nil))
    pressPoint = nil
    isPressed = false
    if opens { onOpen() }
  }

  /// The whole row on the pointer's fill, for the drag's image.
  func snapshot() -> NSImage? {
    guard let bitmap = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
    isDrawnForDrag = true
    controls.alphaValue = 0
    cacheDisplay(in: bounds, to: bitmap)
    controls.alphaValue = 1
    isDrawnForDrag = false
    let image = NSImage(size: bounds.size)
    image.addRepresentation(bitmap)
    return image
  }

  func draggingSession(
    _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
  ) -> NSDragOperation {
    context == .outsideApplication ? [.copy, .generic] : .copy
  }

  /// The row stays pressed, and the list open, until the drop.
  func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
    isPressed = false
    hover.update()
    onHold(false)
  }

  // MARK: The menu

  /// A finished download's. A file that's gone can only leave the list.
  override func menu(for event: NSEvent) -> NSMenu? {
    guard isFinished else { return nil }
    let isThere = findFile() != nil
    func onFile(_ title: String, _ run: @escaping () -> Void) -> MenuBuilder.Entry {
      isThere ? .action(title, run) : .disabled(title)
    }
    return MenuBuilder.menu([
      onFile(Self.openTitle) { [weak self] in self?.onOpen() },
      onFile(RowSymbolButton.Symbol.showInFinder.help) { [weak self] in self?.showInFinder() },
      .separator,
      .action(Self.removeTitle) { [weak self] in self?.discardDownload() },
    ])
  }

  override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
    super.willOpenMenu(menu, with: event)
    isMenuOpen = true
    onHold(true)
  }

  override func didCloseMenu(_ menu: NSMenu, with event: NSEvent?) {
    super.didCloseMenu(menu, with: event)
    isMenuOpen = false
    onHold(false)
  }

  /// Its own key: as a folder's state, VoiceOver reads the same English.
  private static let openTitle = String(
    localized: "Download menu: Open", defaultValue: "Open", bundle: #bundle,
    comment: """
      Menu item of a finished download in the sidebar's downloads list, and VoiceOver's name for the same action. A \
      verb: opens the file.
      """)
  private static let removeTitle = String(
    localized: "Remove from List", bundle: #bundle,
    comment: """
      Menu item of a finished download in the sidebar's downloads list. Takes the download off the list and out of the \
      history, and leaves its file where it is.
      """)

  // MARK: Accessibility

  /// The parts VoiceOver reads, joined: the name and the status, and that a
  /// file is gone, which the struck name shows.
  private var spokenText: String {
    var parts = [fileName, status.stringValue]
    if isGone {
      parts.append(
        String(
          localized: "Deleted", bundle: #bundle,
          comment: """
            What VoiceOver reads after the name of a file in the sidebar's downloads list that was deleted or moved to \
            the Trash.
            """))
    }
    return parts.joined(separator: ", ")
  }

  private var progress: Double? {
    if case .progress(let progress) = download.map(DownloadsLogic.picture(of:)) { return progress }
    return nil
  }

  override func isAccessibilityElement() -> Bool { true }
  override func isAccessibilityEnabled() -> Bool { true }
  override func accessibilityChildren() -> [Any]? { [] }
  nonisolated override func accessibilityHitTest(_ point: NSPoint) -> Any? { self }

  /// A progress indicator while it downloads, a button with a file to open, and
  /// text otherwise.
  override func accessibilityRole() -> NSAccessibility.Role? {
    progress != nil ? .progressIndicator : hasFile ? .button : .staticText
  }

  override func accessibilityLabel() -> String? { progress != nil || hasFile ? spokenText : nil }

  override func accessibilityValue() -> Any? {
    if let progress { return NSNumber(value: progress) }
    return hasFile ? nil : spokenText
  }

  override func accessibilityFrame() -> NSRect {
    window.map { $0.convertToScreen(convert(bounds, to: nil)) } ?? .zero
  }

  override func accessibilityPerformPress() -> Bool {
    guard hasFile else { return false }
    onOpen()
    return true
  }

  /// What the row's controls and its menu do, for VoiceOver, which doesn't see
  /// them.
  override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
    func action(_ name: String, _ run: @escaping @MainActor () -> Void) -> NSAccessibilityCustomAction {
      NSAccessibilityCustomAction(name: name) {
        MainActor.assumeIsolated { run() }
        return true
      }
    }
    if isFinished {
      let onFile = [
        action(Self.openTitle) { [weak self] in self?.onOpen() },
        action(RowSymbolButton.Symbol.showInFinder.help) { [weak self] in self?.showInFinder() },
      ]
      return (hasFile ? onFile : []) + [action(Self.removeTitle) { [weak self] in self?.discardDownload() }]
    }
    switch control {
    case .decision:
      return [
        action(keepButton.help) { [weak self] in self?.keepDownload() },
        action(deleteButton.help) { [weak self] in self?.discardDownload() },
      ]
    case .cancel, .retry:
      return [action(symbolButton.help) { [weak self] in self?.runSymbolButton() }]
    case .showInFinder, .none: return nil
    }
  }
}

/// A row's Cancel, Retry, Show in Finder, Keep or Delete: its glyph alone, in a box
/// that takes a fill while the pointer is over the row. It remembers which of them it
/// was when a press began, which its row compares with what it is at the click.
final class RowSymbolButton: IconButton {
  enum Symbol: Equatable {
    case cancel, retry, showInFinder, keep, delete

    /// The button of a row that offers one thing.
    init?(_ control: DownloadsLogic.Control) {
      switch control {
      case .cancel: self = .cancel
      case .retry: self = .retry
      case .showInFinder: self = .showInFinder
      case .decision, .none: return nil
      }
    }

    fileprivate var name: String {
      switch self {
      case .cancel: "xmark"
      case .retry: "arrow.clockwise"
      case .showInFinder: "magnifyingglass"
      case .keep: "checkmark"
      case .delete: "trash"
      }
    }

    fileprivate var help: String {
      switch self {
      case .cancel:
        String(
          localized: "Cancel", bundle: #bundle,
          comment: "Tooltip of the button that cancels a download in the sidebar's downloads list.")
      case .retry:
        String(
          localized: "Retry", bundle: #bundle,
          comment: "Tooltip of the button on a failed download, in the sidebar's downloads list. Resumes it.")
      case .showInFinder:
        String(
          localized: "Show in Finder", bundle: #bundle,
          comment: "Tooltip of the button on a finished download, in the sidebar's downloads list, and its menu item.")
      case .keep:
        String(
          localized: "Keep", bundle: #bundle,
          comment: "Tooltip of the button on a download Clair warns about, in the sidebar's downloads list. Keeps the file.")
      case .delete:
        String(
          localized: "Delete", bundle: #bundle,
          comment: "Button or menu item that deletes the thing it's on, after confirming where the dialog says so.")
      }
    }
  }

  private(set) var symbol = Symbol.cancel
  /// What it was as the press under way began.
  var pressedSymbol: Symbol?

  init() {
    typealias M = Metrics.DownloadsList
    super.init(
      glyph: .symbol(Symbol.cancel.name, size: M.buttonGlyphSize, weight: .regular),
      size: NSSize(width: M.buttonSize, height: M.buttonSize))
    foreground = DownloadsInk.statusColor
  }

  func show(_ symbol: Symbol) {
    self.symbol = symbol
    glyph = .symbol(symbol.name, size: Metrics.DownloadsList.buttonGlyphSize, weight: .regular)
    help = symbol.help
  }

  override func pressChanged() {
    if isPressed { pressedSymbol = symbol }
  }
}
