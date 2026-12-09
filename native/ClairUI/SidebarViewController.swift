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
  }

  // MARK: The window controls (place-traffic-lights-with-appkit D3)

  /// The trailing edge of the split view's sidebar item, from the window's
  /// leading edge, while the item holds the sidebar; nil while it floats.
  var itemEdgeInWindow: (() -> CGFloat?)?

  /// Puts the window controls at the sidebar's top-leading corner, wherever
  /// the sidebar is, docked, sliding or floating, and hides them while it's
  /// out of the window or a page is in full screen (`browser-window`,
  /// "Window controls follow the sidebar"). The page area calls it as it's
  /// laid out, and the floating panel's parent, as the sidebar moves with
  /// them without a layout of its own.
  func placeWindowControls() {
    guard isViewLoaded, let window = view.window, let controls = window as? any ClairWindowControls,
      let content = window.contentView
    else { return }
    let frame = content.convert(view.bounds, from: view)
    // While the split view collapses or expands the sidebar's item, it lays
    // out the page beside it on every frame but not the sidebar, which it
    // slides: the item's edge, where the page starts, says where it is.
    let minX = itemEdgeInWindow?().map { $0 - frame.width } ?? frame.minX
    // From the content view's top-leading corner, which is the window's.
    let sidebar = CGRect(
      x: minX, y: content.isFlipped ? frame.minY : content.bounds.height - frame.maxY, width: frame.width,
      height: frame.height)
    let hidden = view.isHiddenOrHasHiddenAncestor
    let placement = WindowControlsPlacement(sidebar: sidebar, isHidden: model.isPageFullscreen || hidden)
    placement.apply(to: controls)
    // Hidden buttons say nothing of where the sidebar's are.
    if !placement.isHidden {
      readWindowControls(window: window, sidebar: sidebar)
    }
  }

  /// Reads where AppKit put the close and zoom buttons, as accessibility
  /// reports them, so the top row lines up with them. Re-tiling is
  /// synchronous, so they're already at the place just set; hidden ones are
  /// left alone until they show.
  private func readWindowControls(window: NSWindow, sidebar: CGRect) {
    // In full screen the buttons live in the title bar's own window, so
    // their frames say nothing about this one.
    guard !model.isPageFullscreen, !window.styleMask.contains(.fullScreen),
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
    if read.differs(from: model.windowControls) {
      model.windowControls = read
      if model.sidebar.width < read.narrowestSidebar {
        model.sidebar.width = read.narrowestSidebar
      }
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

/// The sidebar's root, as in Arc: the top row, the URL field and the
/// extensions (`SidebarTopView`), the favorites, the Space's header and tabs
/// or the New Space form (`SpacePagerView`), the update banner's slot and the
/// footer, stacked down the sidebar with no gaps but the list's top padding.
///
/// It also holds what lies between them: the pointer being over the sidebar,
/// which shows the URL field's buttons and Clear; the window drag from its
/// empty areas; the favorites' drop zone above the Space header; the
/// controls' frames for Chromium's bubbles; and the banner's slot sliding in
/// and out.
final class SidebarRootView: NSView {
  /// The pill shows, and the complete card closes, by sliding 15 pt down
  /// and fading, with ease-in over 0.12 s, as the list makes and takes back
  /// its room (add-update-banners D5).
  static let slotDuration: CGFloat = 0.12
  static let slotSlide: CGFloat = 15

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  private var top: SidebarTopView?
  private var favorites: FavoritesView?
  private var pager: SpacePagerView?
  private var footer: SidebarFooterView?
  /// The banner's view, while its slot shows or slides out. It keeps the
  /// last banner as it slides out.
  private var banner: UpdateBannerView?
  /// How far the banner's slot is in, from 0 to 1.
  private lazy var slot = EasedProgress(self, duration: Self.slotDuration, curve: .easeIn) { [weak self] in
    self?.slotMoved()
  }
  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }
  /// The pointer anywhere over the sidebar, even when its window isn't key,
  /// so what shows on the sidebar's hover shows in a window behind another
  /// too.
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] in self?.hoverChanged($0) }

  // What the layout depends on, read from the model.
  private var topShape: SidebarTopView.Shape?
  private var section: FavoritesView.Section = .none
  /// Whether the update has drawn the sidebar once, after which the banner's
  /// slot animates.
  private var hasUpdated = false

  /// Each section's controls, in its own coordinates.
  private var topFrames: [AnchorControl: CGRect] = [:]
  private var footerFrames: [AnchorControl: CGRect] = [:]
  /// What `controlFramesChanged` last got, in the sidebar's coordinates.
  private(set) var controlFrames: [AnchorControl: CGRect] = [:]

  init(model: BrowserWindowModel) {
    self.model = model
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Builds the sections, in the order VoiceOver reads them. The favorites
  /// follow the top so that they lie over it while the drop zone's opener
  /// reaches up there.
  func start(actions: any WindowActions) {
    guard top == nil else { return }
    self.actions = actions
    let top = SidebarTopView(model: model, actions: actions)
    let favorites = FavoritesView(model: model, actions: actions)
    let pager = SpacePagerView(model: model, actions: actions)
    let footer = SidebarFooterView(model: model, actions: actions)
    top.onControlFrames = { [weak self] frames in
      self?.topFrames = frames
      self?.reportFrames()
    }
    footer.onControlFrames = { [weak self] frames in
      self?.footerFrames = frames
      self?.reportFrames()
    }
    for view in [top, favorites, pager] as [NSView] { addSubview(view) }
    // The footer is laid out by constraints, across the sidebar's bottom
    // (adopt-idiomatic-appkit-window D7); the other sections set frames
    // until their phase.
    addSubview(constrained: footer)
    NSLayoutConstraint.activate([
      footer.leadingAnchor.constraint(equalTo: leadingAnchor), footer.trailingAnchor.constraint(equalTo: trailingAnchor),
      footer.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
    self.top = top
    self.favorites = favorites
    self.pager = pager
    self.footer = footer
    hoverChanged(hover.isHovered)
    if window != nil { observation.viewDidMoveToWindow() }
    needsLayout = true
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
    if top != nil { observation.viewDidMoveToWindow() }
    // A view out of its window draws no frames, so its display link would
    // never end the slide, and it and the slide would keep each other.
    if window == nil { slot.finish() }
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  // MARK: The model

  private func update() {
    topShape = SidebarTopView.Shape(model)
    section = FavoritesView.Section.of(model)
    // Nothing shows there: no view for VoiceOver or a drag either.
    favorites?.isHidden = section == .none
    showBanner(model.updateBanner.banner)
    banner?.showsLine = model.tabListOverflows
    hasUpdated = true
    needsLayout = true
  }

  /// Shows `banner` in its slot, or slides the slot out, keeping the last
  /// banner as it goes.
  private func showBanner(_ shown: UpdateBanner) {
    let animated = hasUpdated && window?.isVisible == true
    if shown != .none {
      if banner == nil || banner?.isLeaving == true {
        // A new view in a new slot: no card fades from the last one.
        banner?.removeFromSuperview()
        let view = UpdateBannerView(actions: actions)
        if let footer {
          addSubview(view, positioned: .below, relativeTo: footer)
        } else {
          addSubview(view)
        }
        banner = view
      }
      banner?.show(shown)
      slot.go(to: 1, animated: animated)
    } else if let banner, !banner.isLeaving {
      banner.isLeaving = true
      // Under the others while it leaves, so the list's rows show over the
      // card as they take its room back. Setting the order moves no view out
      // of the window.
      if let pager { subviews = subviews.filter { $0 !== banner }.flatMap { $0 === pager ? [banner, pager] : [$0] } }
      slot.go(to: 0, animated: animated)
      if !slot.isMoving { slotMoved() }
    }
  }

  private func slotMoved() {
    if slot.value == 0, let banner, banner.isLeaving {
      banner.removeFromSuperview()
      self.banner = nil
    }
    needsLayout = true
  }

  // MARK: Hover

  private func hoverChanged(_ isHovered: Bool) {
    top?.isSidebarHovered = isHovered
    pager?.isSidebarHovered = isHovered
  }

  // MARK: Layout

  /// The room between the URL field, or the favorites, and the Space header.
  private var listTopPadding: CGFloat {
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

  override func layout() {
    super.layout()
    guard let top, let favorites, let pager, let topShape else { return }
    let width = max(0, bounds.width)
    let topHeight = topShape.height(width: width)
    top.frame = onPixels(CGRect(x: 0, y: 0, width: width, height: topHeight))
    var y = topHeight
    switch section {
    case .grid, .hint:
      let height = section.viewHeight(width: width)
      favorites.top = 0
      favorites.frame = onPixels(CGRect(x: 0, y: y, width: width, height: height))
      y += height
    case .dropZone:
      // Over the top too: a drag anywhere above the Space header opens the
      // zone, as in Arc (show-favorites-drop-zone D1). An open zone takes
      // its room in the stack.
      favorites.top = topHeight
      favorites.frame = onPixels(CGRect(x: 0, y: 0, width: width, height: topHeight + section.viewHeight(width: width)))
      y += section.stackHeight(width: width)
    case .none:
      favorites.top = 0
      favorites.frame = onPixels(CGRect(x: 0, y: y, width: width, height: 0))
    }
    y += listTopPadding
    let footerTop = bounds.height - Metrics.Footer.height
    // The list gives the slot its room as the slot slides in, and takes it
    // back as it slides out.
    let slotTop = footerTop - UpdateBannerView.slotHeight
    pager.frame = onPixels(
      CGRect(x: 0, y: y, width: width, height: max(0, footerTop - UpdateBannerView.slotHeight * slot.value - y)))
    if let banner {
      let slide = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : Self.slotSlide * (1 - slot.value)
      // The view reaches up over the list from the slot's bottom, where its
      // cards grow from.
      banner.frame = onPixels(
        CGRect(
          x: 0, y: slotTop + UpdateBannerView.slotHeight - UpdateBannerView.height + slide, width: width,
          height: UpdateBannerView.height))
      banner.alphaValue = slot.value
    }
    reportFrames()
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  // MARK: The controls' frames

  /// Tells the window where the controls are, in the sidebar's coordinates,
  /// for Chromium's bubbles and the popups that hang from them.
  private func reportFrames() {
    guard let top, let footer else { return }
    var frames: [AnchorControl: CGRect] = [:]
    for (control, frame) in topFrames { frames[control] = top.convert(frame, to: self) }
    for (control, frame) in footerFrames { frames[control] = footer.convert(frame, to: self) }
    guard frames != controlFrames else { return }
    controlFrames = frames
    actions?.controlFramesChanged(frames)
  }

  // MARK: The window drag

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
