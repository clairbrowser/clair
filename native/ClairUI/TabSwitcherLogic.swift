// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// A window's tabs in the order it last showed or opened them, most recent
/// first, for Ctrl+Tab's switcher. An entry is a row's tab: a tab and its Peek
/// are one, as the two tabs of a split are, through its leading pane. It holds
/// only open tabs, so it needs no cap.
struct RecentTabs: Equatable {
  private(set) var ids: [TabID] = []
  /// The entries the window opened in the background and hasn't shown yet.
  private var unshown: Set<TabID> = []
  /// The entries the window has shown.
  var shownIDs: [TabID] { ids.filter { !unshown.contains($0) } }

  init(_ ids: [TabID] = []) {
    self.ids = ids
  }

  /// The row `tabID` shows in, among `tabs`: its parent for a Peek, the
  /// leading pane for a split's; nil when `tabs` doesn't list it, as for
  /// the still's placeholder, which is in no Space.
  static func row(of tabID: TabID, in tabs: [TabID: any ClairTab]) -> TabID? {
    guard var tab = tabs[tabID] else { return nil }
    if tab.peekParentID != ClairTabIDNone {
      guard let parent = tabs[tab.peekParentID] else { return nil }
      tab = parent
    }
    if tab.splitPartnerID != ClairTabIDNone, !tab.isLeadingPane, tabs[tab.splitPartnerID] != nil {
      return tab.splitPartnerID
    }
    return tab.tabID
  }

  /// The window showed `tabID`: its row moves to the front. Returns false,
  /// changing nothing, when `tabs` doesn't list it yet.
  @discardableResult
  mutating func show(_ tabID: TabID, in tabs: [TabID: any ClairTab]) -> Bool {
    guard let row = Self.row(of: tabID, in: tabs) else { return false }
    ids.removeAll { $0 == row }
    ids.insert(row, at: 0)
    unshown.remove(row)
    return true
  }

  /// `tabID` opened in the window: its row comes right after the first, the
  /// shown tab's. One that's listed already, as a Peek's parent, keeps its
  /// place. A tab that opens to be shown moves to the front as it is.
  mutating func open(_ tabID: TabID, in tabs: [TabID: any ClairTab]) {
    prune(in: tabs)
    guard let row = Self.row(of: tabID, in: tabs), !ids.contains(row) else { return }
    ids.insert(row, at: min(1, ids.count))
    unshown.insert(row)
  }

  /// Keeps the entries whose tab is still open, each as the row it is now,
  /// once: a closed page, a closed tab and a tab of a removed Space leave; a
  /// tab that joined a split counts as the split, shown if either was.
  mutating func prune(in tabs: [TabID: any ClairTab]) {
    var seen: Set<TabID> = []
    let shown = Set(shownIDs.compactMap { Self.row(of: $0, in: tabs) })
    ids = ids.compactMap { id in
      guard let row = Self.row(of: id, in: tabs), seen.insert(row).inserted else { return nil }
      return row
    }
    unshown = seen.subtracting(shown)
  }
}

/// Ctrl+Tab's switcher while Ctrl is held: its cards, the selected one, and
/// whether the panel shows yet.
struct SwitcherState: Equatable {
  /// The cards the panel holds at most.
  static let maxCards = 5
  /// How long Ctrl is held before the panel shows, as in Arc, whose delay
  /// measured between 90 and 130 ms.
  static let panelDelay: Duration = .milliseconds(100)

  /// The recent tabs the cards stand for, the shown tab first; empty while
  /// the switcher is closed.
  private(set) var entries: [TabID] = []
  /// The highlighted card, which releasing Ctrl chooses.
  private(set) var selection = 0
  /// The card the keys last selected, which the next key goes on from: the
  /// pointer moves only the highlight.
  private var keySelection = 0
  private(set) var isPanelShown = false
  private var openedAt: ContinuousClock.Instant?

  var isOpen: Bool { !entries.isEmpty }
  var selectedTab: TabID? { entries.indices.contains(selection) ? entries[selection] : nil }

  /// Ctrl+Tab (`forward`) or Ctrl+Shift+Tab: opens on the window's first
  /// recent tabs with the second card or the last selected, or the only one.
  /// With none, it stays closed and returns false.
  @discardableResult
  mutating func open(recents: [TabID], forward: Bool, at now: ContinuousClock.Instant) -> Bool {
    guard !recents.isEmpty else { return false }
    entries = Array(recents.prefix(Self.maxCards))
    select(forward ? min(1, entries.count - 1) : entries.count - 1)
    isPanelShown = false
    openedAt = now
    return true
  }

  /// When the panel is due, while the switcher is open and it isn't shown.
  var panelDeadline: ContinuousClock.Instant? {
    guard isOpen, !isPanelShown, let openedAt else { return nil }
    return openedAt.advanced(by: Self.panelDelay)
  }

  /// Shows the panel once its delay is over.
  mutating func update(at now: ContinuousClock.Instant) {
    if let deadline = panelDeadline, now >= deadline {
      isPanelShown = true
    }
  }

  private mutating func select(_ card: Int) {
    selection = card
    keySelection = card
  }

  /// A key that steps, Ctrl still held: the next card or the previous one
  /// from the one the keys were on, wrapping; the panel shows at once if it
  /// hadn't.
  mutating func step(forward: Bool) {
    guard isOpen else { return }
    select((keySelection + (forward ? 1 : -1) + entries.count) % entries.count)
    isPanelShown = true
  }

  /// The pointer moved onto `card`: highlights it, and the keys keep their
  /// place.
  mutating func point(at card: Int) {
    guard isPanelShown, entries.indices.contains(card) else { return }
    selection = card
  }

  /// The highlighted card's tab closed: the cards are `recents`' first now,
  /// and the highlight stays in its place, or on the last card when there are
  /// fewer. With none left, the switcher closes. Returns the cards that show
  /// another tab than they did, whose contents slide into place.
  @discardableResult
  mutating func replaceEntries(with recents: [TabID]) -> IndexSet {
    guard isOpen else { return [] }
    guard !recents.isEmpty else {
      cancel()
      return []
    }
    let old = entries
    entries = Array(recents.prefix(Self.maxCards))
    select(min(selection, entries.count - 1))
    return IndexSet(entries.indices.filter { !old.indices.contains($0) || old[$0] != entries[$0] })
  }

  /// Ends the switcher on the selected card, or on `card` when the pointer
  /// chose it, and returns its tab; nil for the tab the window shows, which
  /// leaves the window as it is.
  mutating func commit(card: Int? = nil, shown: TabID?) -> TabID? {
    guard isOpen else { return nil }
    if let card, entries.indices.contains(card) {
      selection = card
    }
    let chosen = selectedTab == shown ? nil : selectedTab
    cancel()
    return chosen
  }

  /// Closes without switching.
  mutating func cancel() {
    entries = []
    select(0)
    isPanelShown = false
    openedAt = nil
  }
}

/// The switcher panel's sizes, in points. The panel lays its cards out by
/// them, and is as big as its cards. `docs/reference/arc-tab-switcher.md` has
/// the measurements they come from.
enum SwitcherLayout {
  /// A card's preview of its page, 3:2.
  static let previewSize = CGSize(width: 158, height: 105)
  /// From the panel's sides to a preview.
  static let padding: CGFloat = 27
  /// Between two previews.
  static let gap: CGFloat = 24
  /// The selection's highlight around a preview and its label: the card,
  /// 12 pt around the preview, which makes the gap between two previews.
  static let highlightInset: CGFloat = 12
  static let highlightHeight: CGFloat = 158
  /// The room for the favicons and the title, from the preview to the
  /// highlight's bottom edge: they're in its middle.
  static var labelHeight: CGFloat { highlightHeight - highlightInset - previewSize.height }
  static let highlightRadius: CGFloat = 12
  /// Above and below the cards, in the panel.
  static let verticalInset: CGFloat = 16
  static var height: CGFloat { highlightHeight + 2 * verticalInset }
  /// Around the row of cards, in the panel: at each side, the padding less
  /// the highlight's inset.
  static var cardInsets: NSEdgeInsets {
    let side = padding - highlightInset
    return NSEdgeInsets(top: verticalInset, left: side, bottom: verticalInset, right: side)
  }
  static let cornerRadius: CGFloat = 22
  static let previewRadius: CGFloat = 6.5
  /// The shadow a preview casts on the card, as Arc's: stronger in Dark Mode.
  static let previewShadow: (radius: CGFloat, y: CGFloat) = (7, 3)
  static func previewShadowOpacity(isDark: Bool) -> Float { isDark ? 0.4 : 0.15 }
  /// A split's thumbnails, as Arc's: each page's own, in a frame in the
  /// preview's place, this far from its edges and from each other.
  static let thumbnailInset: CGFloat = 4
  static let thumbnailGap: CGFloat = 4
  static let thumbnailRadius: CGFloat = 4.5
  /// The frame: #D1D1D1 in Light Mode, and the panel's own in Dark Mode.
  static let splitFrame = NSColor(name: "clair.tabSwitcherSplit") {
    $0.isDark ? .windowBackgroundColor : .sRGBGrey(0xD1 / 255)
  }
  /// The label's leading edge, from the preview's.
  static let labelInset: CGFloat = 2
  static let faviconSize: CGFloat = 16
  /// How the later cards' contents come into place as a card closes: fast at
  /// first, then slowly to a stop.
  static let slideDuration: TimeInterval = 0.22
  static let slideTiming = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
  /// The recording dot's centre, from the preview's leading and top edges, as
  /// in Arc: the dot reaches 6 pt past them, inside the highlight.
  static let recordingDotInset: CGFloat = 4
  /// Arc's #FBFBFB in Light Mode, and in Dark Mode macOS's window background,
  /// as the sidebar and the command bar have.
  static let background = NSColor(name: "clair.tabSwitcher") { appearance in
    appearance.isDark ? .windowBackgroundColor : .sRGBGrey(0xFB / 255)
  }
  /// The selected card's highlight: the accent colour, stronger in Dark Mode,
  /// where a faint one is hard to tell from grey.
  static let highlightColor = NSColor(name: "clair.tabSwitcherHighlight") { appearance in
    .controlAccentColor.faded(appearance.isDark ? 0.4 : 0.18, in: appearance)
  }

  /// The sizes of a split's two thumbnails, leading first, each its pane's
  /// share of the width they have, cut to half points: whole pixels on a
  /// Retina display, so a preview taken at this size is drawn as it is. What's
  /// cut off, at most half a point in all, goes to the gap, which keeps the
  /// thumbnails of equal panes equal.
  static func thumbnailSizes(leadingShare: Double) -> [CGSize] {
    let share = CGFloat(min(max(leadingShare, 0), 1))
    let room = previewSize.width - 2 * thumbnailInset - thumbnailGap
    return [share, 1 - share].map {
      CGSize(width: (room * $0 * 2).rounded(.down) / 2, height: previewSize.height - 2 * thumbnailInset)
    }
  }

  /// How close the panel comes to the screen's left and right edges, as in
  /// Arc, which moves a panel that would come closer.
  static let screenMargin: CGFloat = 40

  /// The panel's frame on screen, at `size`: centred on `window`, then moved
  /// inside `visible`, the screen's visible frame, `screenMargin` from its
  /// left and right edges; its leading edge first when it's wider.
  static func panelFrame(size: CGSize, window: CGRect, visible: CGRect) -> CGRect {
    var frame = CGRect(
      x: window.midX - size.width / 2, y: window.midY - size.height / 2, width: size.width, height: size.height)
    frame.origin.x = max(
      min(frame.origin.x, visible.maxX - screenMargin - size.width), visible.minX + screenMargin)
    frame.origin.y = min(max(frame.origin.y, visible.minY), visible.maxY - size.height)
    return frame
  }
}

/// One card of the switcher: a tab, or a split's two in pane order.
struct SwitcherCard: Identifiable {
  /// The row's tab, which choosing the card shows.
  let id: TabID
  /// The pages it shows, one, or a split's two in pane order.
  let paneIDs: [TabID]
  /// A split's leading pane's share of its width.
  var leadingShare = 0.5
  /// The title or custom name; empty for a split, whose card shows both
  /// favicons with no title.
  let title: String
  /// Each page's tab's icon.
  let favicons: [TabIcon?]
  /// What VoiceOver and the runtime suite read: the title, or a split's
  /// two.
  let label: String
  /// What its page, or either of a split's, does as the switcher opens:
  /// the card shows the recording dot for some. A Peek's use isn't counted,
  /// as on the tab's row.
  let indicators: TabIndicators
  var isRecording: Bool { indicators.isRecording }
  /// The size each of its pages is drawn at.
  var pageSizes: [CGSize] {
    paneIDs.count > 1 ? SwitcherLayout.thumbnailSizes(leadingShare: leadingShare) : [SwitcherLayout.previewSize]
  }

  /// The card of row `rowID`, from the tabs the window can show.
  static func make(_ rowID: TabID, in tabs: [TabID: any ClairTab]) -> SwitcherCard? {
    guard let tab = tabs[rowID] else { return nil }
    let name = { (tab: any ClairTab) -> String in
      if let name = tab.name, !name.isEmpty { return name }
      return tab.title
    }
    if tab.splitPartnerID != ClairTabIDNone, let partner = tabs[tab.splitPartnerID] {
      let panes = tab.isLeadingPane ? [tab, partner] : [partner, tab]
      return SwitcherCard(
        id: rowID, paneIDs: panes.map(\.tabID), leadingShare: panes[0].splitRatio, title: "",
        favicons: panes.map { PinsLogic.icon(of: $0) }, label: panes.map(name).joined(separator: ", "),
        indicators: tab.indicators.union(partner.indicators))
    }
    return SwitcherCard(
      id: rowID, paneIDs: [rowID], title: name(tab), favicons: [PinsLogic.icon(of: tab)], label: name(tab),
      indicators: tab.indicators)
  }
}
