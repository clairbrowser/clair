// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The sidebar (migrate-sidebar-to-appkit D22). Its view is the sidebar's
/// root, which the split view's sidebar item holds while it's docked, and the
/// floating panel while it's revealed over the page
/// (adopt-idiomatic-appkit-window D3).
@MainActor
final class SidebarViewController: NSViewController {
  let model: BrowserWindowModel
  /// The sidebar's root, which is the controller's view.
  let sidebarView: SidebarRootView

  init(model: BrowserWindowModel) {
    self.model = model
    sidebarView = SidebarRootView(model: model)
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func loadView() {
    view = sidebarView
    sidebarView.translatesAutoresizingMaskIntoConstraints = false
    sidebarView.setAccessibilityElement(true)
    sidebarView.setAccessibilityRole(.group)
    sidebarView.setAccessibilityLabel(
      String(
        localized: "Sidebar", bundle: #bundle,
        comment: "The sidebar of tabs: VoiceOver's name for it, and its choice in Settings › General › Location bar."))
    sidebarView.setAccessibilityIdentifier("clair.sidebar")
  }

  /// Builds the sidebar's sections, which act through `actions`: the window
  /// is made before its controller can be their actions.
  func start(actions: any WindowActions) {
    sidebarView.start(actions: actions)
  }

  override func viewDidLayout() {
    super.viewDidLayout()
    placeWindowControls()
    readWindowControls()
  }

  // MARK: The window controls (place-traffic-lights-with-appkit D3)

  /// The trailing edge of the split view's sidebar item, from the window's
  /// leading edge, while the item holds the sidebar; nil while it floats.
  var itemEdgeInWindow: (() -> CGFloat?)?

  /// The sidebar's frame from the window's top-leading corner, wherever it
  /// is: while the split view collapses or expands the sidebar's item, it
  /// lays out the page beside it on every frame but not the sidebar, which
  /// it slides, so the item's edge, where the page starts, says where it is.
  private func frameInWindow() -> (window: NSWindow, frame: CGRect)? {
    guard isViewLoaded, let window = view.window, let content = window.contentView else { return nil }
    let frame = content.convert(view.bounds, from: view)
    let minX = itemEdgeInWindow?().map { $0 - frame.width } ?? frame.minX
    // From the content view's top-leading corner, which is the window's.
    let sidebar = CGRect(
      x: minX, y: content.isFlipped ? frame.minY : content.bounds.height - frame.maxY, width: frame.width,
      height: frame.height)
    return (window, sidebar)
  }

  /// Puts the window controls at the sidebar's top-leading corner, wherever
  /// the sidebar is, docked, sliding or floating, and hides them while it's
  /// out of the window or a page is in full screen (`browser-window`,
  /// "Window controls follow the sidebar"). The page area calls it as it's
  /// laid out, and the floating panel's parent, as the sidebar moves with
  /// them without a layout of its own.
  func placeWindowControls() {
    guard let (window, sidebar) = frameInWindow(), let controls = window as? any ClairWindowControls else { return }
    let hidden = view.isHiddenOrHasHiddenAncestor
    WindowControlsPlacement(sidebar: sidebar, isHidden: model.isPageFullscreen || hidden).apply(to: controls)
  }

  /// Reads where AppKit put the close and zoom buttons, as accessibility
  /// reports them, so the top row's guide lines up with them
  /// (`browser-window`, "Top row follows the window controls"). Only as the
  /// sidebar is laid out, at rest: while it slides, the buttons may not yet
  /// be where the sidebar is, and a read then measured them from the wrong
  /// corner, which once asked for a sidebar wider than its maximum. Hidden
  /// buttons say nothing, and are read once they show.
  private func readWindowControls() {
    guard let (window, sidebar) = frameInWindow(), window is any ClairWindowControls,
      !WindowControlsPlacement(sidebar: sidebar, isHidden: model.isPageFullscreen).isHidden,
      // In full screen the buttons live in the title bar's own window, so
      // their frames say nothing about this one.
      !model.isPageFullscreen, !window.styleMask.contains(.fullScreen),
      let close = window.standardWindowButton(.closeButton),
      let zoom = window.standardWindowButton(.zoomButton),
      !close.isHidden, !zoom.isHidden
    else { return }
    func topLeft(_ screenRect: CGRect) -> CGRect {
      let rect = window.convertFromScreen(screenRect)
      return CGRect(x: rect.minX, y: window.frame.height - rect.maxY, width: rect.width, height: rect.height)
    }
    let closeFrame = topLeft(close.accessibilityFrame())
    let zoomFrame = topLeft(zoom.accessibilityFrame())
    guard closeFrame.width > 0, zoomFrame.width > 0 else { return }
    let read = WindowControlsMetrics(
      centreY: closeFrame.midY - sidebar.minY, trailingX: zoomFrame.maxX - sidebar.minX)
    // Controls that would leave no room for the compact row in the widest
    // sidebar weren't read where the sidebar is.
    guard read.trailingX > 0, read.narrowestSidebar <= SidebarState.widthRange.upperBound,
      read.differs(from: model.windowControls)
    else { return }
    model.windowControls = read
    if model.sidebar.width < read.narrowestSidebar {
      model.sidebar.width = read.narrowestSidebar
    }
  }
}

/// Where the window controls go (design D4; place-traffic-lights-with-appkit
/// D3): at Arc's offsets from the sidebar's top-leading corner, wherever the
/// sidebar is, and hidden once it's off the window or a page is in full
/// screen. The window's own title bar layout puts them there.
struct WindowControlsPlacement: Equatable {
  /// The close button's top-leading corner, from the sidebar's. Accessibility
  /// reports the buttons a point up and left of their frames, so this reads
  /// back as Arc's 12, 35 and 58 across and 16 down.
  static let offset = CGPoint(x: 13, y: 17)

  var origin: CGPoint
  var isHidden: Bool

  /// `sidebar` is the sidebar's frame from the window's top-leading corner;
  /// `isHidden` hides the controls wherever it is, as in page full screen.
  init(sidebar: CGRect, isHidden: Bool) {
    origin = CGPoint(x: sidebar.minX + Self.offset.x, y: sidebar.minY + Self.offset.y)
    self.isHidden = isHidden || sidebar.maxX <= 0
  }

  /// Sets what changed, so an unchanged place doesn't lay the title bar out.
  func apply(to controls: any ClairWindowControls) {
    if controls.windowControlsOrigin != origin {
      controls.windowControlsOrigin = origin
    }
    if controls.windowControlsHidden != isHidden {
      controls.windowControlsHidden = isHidden
    }
  }
}

/// The sidebar's root, as in Arc: one column (adopt-idiomatic-appkit-window
/// D6) of the top row, the URL field and the extensions (`SidebarTopView`),
/// the favorites, the Space's header and tabs or the New Space form
/// (`SpacePagerView`), which take the room the others leave, the media
/// player's cards (`MediaPlayerStackView`, add-sidebar-media-player D5), the
/// update banner's slot and the footer, with no gaps but the list's top
/// padding.
///
/// It also holds what lies between them: the pointer being over the sidebar,
/// which shows the URL field's buttons and Clear; the window drag from its
/// empty areas; the favorites' drop zone's opener above the Space header; the
/// banner, whose slot is as tall as its pill or card, sliding in and out;
/// and the controls' frames for Chromium's bubbles, which the window asks
/// for when it needs one.
///
/// It reads the model in `updateConstraints()`, which AppKit runs again when
/// what it read changes (D9); the banner's slide is an effect of the model.
final class SidebarRootView: NSView {
  /// The pill shows, and the complete card closes, by sliding 15 pt down
  /// and fading, with ease-in over 0.12 s, as the list makes and takes back
  /// its room (add-update-banners D5).
  static var slotDuration: TimeInterval = 0.12
  static let slotSlide: CGFloat = 15

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  private let column = NSStackView()
  private var top: SidebarTopView?
  private var favorites: FavoritesView?
  /// Where a drag above the Space header opens the favorites' drop zone,
  /// over the top, while the zone may open (show-favorites-drop-zone D1).
  private var opener: FavoritesOpenerView?
  private var openerBottom: NSLayoutConstraint?
  private var pager: SpacePagerView?
  private var footer: SidebarFooterView?
  /// The media player's cards, between the list and the banner's slot: as
  /// tall as the cards it shows, so the list ends above them, and it takes
  /// its place from layout alone, so the cards jump when the slot below
  /// opens (add-sidebar-media-player D5, D6).
  private(set) var players: MediaPlayerStackView?
  /// The banner's slot, between the players and the footer: as tall as what the
  /// banner shows, so the list ends above it (keep-update-cards-off-tabs
  /// D1), and no height without one.
  private let slot = NSView()
  private lazy var slotHeight = slot.heightAnchor.constraint(equalToConstant: 0)
  /// The banner's view, while its slot shows or slides out. It keeps the
  /// last banner as it slides out, and stands on the slot's bottom, where its
  /// cards grow from.
  private var banner: UpdateBannerView?
  private var bannerBottom: NSLayoutConstraint?
  private var bannerEffect: ModelEffect?
  /// Counts the slot's slides, so an earlier one's end doesn't end a later
  /// one.
  private var slotMotion = 0
  /// Whether the banner's effect has run once, after which the slot slides.
  private var hasShownBanner = false
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  /// The pointer anywhere over the sidebar, even when its window isn't key,
  /// so what shows on the sidebar's hover shows in a window behind another
  /// too.
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] in self?.hoverChanged($0) }

  init(model: BrowserWindowModel) {
    self.model = model
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Builds the sections, in the order VoiceOver reads them.
  func start(actions: any WindowActions) {
    guard top == nil else { return }
    self.actions = actions
    let top = SidebarTopView(model: model, actions: actions)
    let favorites = FavoritesView(model: model, actions: actions)
    let opener = FavoritesOpenerView(favorites: favorites)
    let pager = SpacePagerView(model: model, actions: actions)
    let footer = SidebarFooterView(model: model, actions: actions)
    let players = MediaPlayerStackView(model: model, actions: actions)
    players.reducesMotion = { [weak self] in self?.reducesMotion() ?? false }
    players.layoutSidebar = { [weak self] in self?.layoutSubtreeIfNeeded() }
    players.willGrow = { [weak pager] in pager?.keepLastTabInView() }
    column.orientation = .vertical
    column.alignment = .leading
    column.distribution = .fill
    column.spacing = 0
    // Hidden favorites keep their place, with no height.
    column.detachesHiddenViews = false
    for view in [top, favorites, pager, players, slot, footer] as [NSView] {
      column.addArrangedSubview(view)
      view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
    }
    // The list takes the room the others leave, and gives it up first in a
    // short window, down to the Space's header and the list's slack, which
    // its page holds just below required; then the favorites, whose height
    // is theirs at `FavoritesView.heightPriority`, clip
    // (adopt-idiomatic-appkit-window D6, rule 6).
    pager.setContentHuggingPriority(.init(1), for: .vertical)
    pager.setContentCompressionResistancePriority(.init(1), for: .vertical)
    addSubview(constrained: column)
    // Over the column, where it takes only drags.
    addSubview(constrained: opener)
    let openerBottom = opener.bottomAnchor.constraint(equalTo: favorites.bottomAnchor)
    NSLayoutConstraint.activate([
      column.leadingAnchor.constraint(equalTo: leadingAnchor), column.trailingAnchor.constraint(equalTo: trailingAnchor),
      column.topAnchor.constraint(equalTo: topAnchor), column.bottomAnchor.constraint(equalTo: bottomAnchor),
      slotHeight, opener.leadingAnchor.constraint(equalTo: leadingAnchor),
      opener.trailingAnchor.constraint(equalTo: trailingAnchor), opener.topAnchor.constraint(equalTo: topAnchor),
      openerBottom,
    ])
    self.top = top
    self.favorites = favorites
    self.opener = opener
    self.openerBottom = openerBottom
    self.pager = pager
    self.footer = footer
    self.players = players
    hoverChanged(hover.isHovered)
    if window != nil { startBannerEffect() }
    needsUpdateConstraints = true
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
    if window == nil {
      // Out of its window, the slot draws no frames: a slide ends at once.
      bannerEffect = nil
      endSlotMotion()
    } else if top != nil {
      startBannerEffect()
    }
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  // MARK: The model

  override func updateConstraints() {
    if let favorites, let opener {
      let section = FavoritesView.Section.of(model)
      // Nothing shows there: no view for VoiceOver or a drag either.
      favorites.isHidden = section == .none
      // The opener reaches down past the closed zone to the Space header.
      var isDropZone = false
      if case .dropZone = section { isDropZone = true }
      opener.isHidden = !isDropZone
      openerBottom?.constant = section == .dropZone(isOpen: false) ? FavoritesView.openerGap : 0
      let padding = listTopPadding(section)
      if column.customSpacing(after: favorites) != padding { column.setCustomSpacing(padding, after: favorites) }
    }
    super.updateConstraints()
  }

  /// The room between the URL field, or the favorites, and the Space header.
  private func listTopPadding(_ section: FavoritesView.Section) -> CGFloat {
    switch model.profileKind {
    case .incognito: 0
    // Under the URL field or the pinned extensions, the Space name's text
    // starts 17 pt below, as in Arc; below the favorites, or their box, its
    // centre sits 18.5 pt down.
    case .regular: section.isShown ? 2.5 : FavoritesView.openerGap
    // The list 8 pt below, in a guest window.
    default: 8
    }
  }

  // MARK: The banner

  private func startBannerEffect() {
    guard bannerEffect == nil else { return }
    bannerEffect = ModelEffect { [weak self] in self?.followBanner() }
  }

  /// Shows the banner in its slot, or slides the slot out, keeping the last
  /// banner as it goes. A slide is an animation, so it starts here rather
  /// than in a layout pass (D9).
  private func followBanner() {
    let shown = model.updateBanner.banner
    // add-sidebar-media-player D5, D6: under a player card, the cards show
    // the list's line, and the banner keeps its open card's room from the
    // moment it starts to open until it has closed, so the cards jump.
    let hasPlayers = !model.mediaPlayers.cards.isEmpty
    let showsLine = model.tabListOverflows && !hasPlayers
    let animated = hasShownBanner && window?.isVisible == true
    hasShownBanner = true
    ModelEffect.untracked { [weak self] in
      guard let self else { return }
      self.showBanner(shown, animated: animated)
      self.banner?.showsLine = showsLine
      self.banner?.reservesOpenRoom = hasPlayers
    }
  }

  private func showBanner(_ shown: UpdateBanner, animated: Bool) {
    if shown != .none {
      let isNew = banner == nil || banner?.isLeaving == true
      if isNew {
        // A new view in a new slot: no card fades from the last one.
        banner?.removeFromSuperview()
        let view = UpdateBannerView(actions: actions)
        view.onRoomChange = { [weak self, weak view] in
          guard let self, let view, self.banner === view, !view.isLeaving else { return }
          self.setSlotHeight(view.room)
        }
        addBanner(view)
        banner = view
      }
      banner?.show(shown)
      // Its room in, or the room another card takes.
      if isNew || slotHeight.constant != banner?.room { moveSlot(in: true, animated: animated) }
    } else if let banner, !banner.isLeaving {
      banner.isLeaving = true
      // Under the list while it leaves, so the list's rows show over the
      // card as they take its room back.
      if let pager {
        var order = column.subviews.filter { $0 !== banner }
        order.insert(banner, at: order.firstIndex(of: pager) ?? 0)
        column.orderSubviews(order)
      }
      moveSlot(in: false, animated: animated)
    }
  }

  /// Adds the banner's view over the list, at the slot's bottom, slid down
  /// and clear, from where it slides in. It's the column's, outside its
  /// arrangement, just below the footer: VoiceOver reads it after the list
  /// and before the footer, and the footer draws over it as it slides.
  private func addBanner(_ view: UpdateBannerView) {
    column.addSubview(constrained: view, positioned: .below, relativeTo: footer)
    let bottom = view.bottomAnchor.constraint(equalTo: slot.bottomAnchor, constant: slide(isIn: false))
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor),
      view.heightAnchor.constraint(equalToConstant: UpdateBannerView.height), bottom,
    ])
    bannerBottom = bottom
    view.alphaValue = 0
    layoutSubtreeIfNeeded()
  }

  /// How far below its place the banner is: 15 pt out, unless Reduce
  /// Motion is on, when it only fades.
  private func slide(isIn: Bool) -> CGFloat {
    isIn || reducesMotion() ? 0 : Self.slotSlide
  }

  /// Gives the slot `height`, which the list gives up or takes back. A list
  /// that shows its last tab goes on showing it (keep-update-cards-off-tabs
  /// D2).
  private func setSlotHeight(_ height: CGFloat) {
    guard slotHeight.constant != height else { return }
    if height > slotHeight.constant { pager?.keepLastTabInView() }
    slotHeight.constant = height
  }

  /// Gives the slot its room, sliding the banner in and fading it, or takes
  /// the room back, sliding the banner out and taking it away.
  private func moveSlot(in isIn: Bool, animated: Bool) {
    slotMotion += 1
    let motion = slotMotion
    let changes = { [self] in
      setSlotHeight(isIn ? banner?.room ?? 0 : 0)
      bannerBottom?.constant = slide(isIn: isIn)
    }
    guard animated else {
      changes()
      banner?.alphaValue = isIn ? 1 : 0
      endSlotMotion()
      return
    }
    WindowMotion.run({ [self] context in
      context.duration = Self.slotDuration
      context.timingFunction = CAMediaTimingFunction(name: .easeIn)
      context.allowsImplicitAnimation = true
      changes()
      banner?.animator().alphaValue = isIn ? 1 : 0
      layoutSubtreeIfNeeded()
    }) { [weak self] in
      guard let self, self.slotMotion == motion else { return }
      self.endSlotMotion()
    }
  }

  /// Ends a slide where it was going: a banner that left goes.
  private func endSlotMotion() {
    slotMotion += 1
    guard let banner, banner.isLeaving else { return }
    banner.removeFromSuperview()
    self.banner = nil
    bannerBottom = nil
    slotHeight.constant = 0
  }

  // MARK: Hover

  private func hoverChanged(_ isHovered: Bool) {
    top?.isSidebarHovered = isHovered
    pager?.isSidebarHovered = isHovered
  }

  // MARK: The controls' frames

  /// Where the controls Chromium's bubbles hang from are, in the sidebar's
  /// coordinates: the URL field's, the pinned extensions' and the downloads
  /// button's. The window asks when it needs an anchor, so the sidebar lays
  /// itself out first, which reads the model as it is.
  func controlFrames() -> [AnchorControl: CGRect] {
    if let window { window.layoutIfNeeded() } else { layoutSubtreeIfNeeded() }
    guard let top, let footer else { return [:] }
    var frames: [AnchorControl: CGRect] = [:]
    for (control, frame) in top.controlFrames() { frames[control] = top.convert(frame, to: self) }
    for (control, frame) in footer.controlFrames() { frames[control] = footer.convert(frame, to: self) }
    return frames
  }

  /// A download's glyph lands on the footer's downloads button
  /// (add-download-animation D8).
  func catchDownloadLanding() {
    footer?.catchDownloadLanding()
  }

  // MARK: The window drag

  /// A press on the column's own room, between the sections, is the root's.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit === column || hit === slot ? self : hit
  }

  /// The empty areas move the window, as in Arc, also on the click that
  /// brings the window forward.
  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  /// Every press no view inside takes reaches here, from the sidebar's own
  /// room and through the sections' empty room.
  override func mouseDown(with event: NSEvent) {
    window?.performDrag(with: event)
  }
}
