// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The sizes, gaps and fonts that views share, as measured in Arc, in points.
enum Metrics {
  /// A row of tabs: 40 pt rows on a 41 pt pitch, an 18 pt favicon frame 9 pt
  /// into the pill with the favicon drawn at 16 pt, the title 8 pt after it,
  /// and a 36 pt pill. The close button is 26 pt, 5 pt from the pill's end.
  enum Row {
    static let pillHeight: CGFloat = 36
    static let pillInset: CGFloat = 2
    static let spacing: CGFloat = 1
    static let pitch = pillHeight + 2 * pillInset + spacing
    static let horizontalPadding: CGFloat = 9
    static let iconSize: CGFloat = 18
    static let faviconSize: CGFloat = 16
    static let closeSize = IconButton.tab
    static let closeTrailing: CGFloat = 5
    /// How far a row's icon reaches over its button's leading end, where the
    /// glyph isn't, in a pill with no room for both.
    static let iconOverButton: CGFloat = 9
    /// The least room from the icon to the pill's trailing end.
    static let iconTrailing: CGFloat = 2
    static let speakerLeading: CGFloat = 4.5
    static let speakerTrailing: CGFloat = 5.5
    static let titleGap: CGFloat = 8
    /// Where the title ends: before the pill's end, or before the row's
    /// button while that shows.
    static let titleTrailing: CGFloat = 21
    static let titleBeforeButton: CGFloat = 15
    /// The recording dot, where the favicon's frame starts without it, and
    /// from it to the favicon's frame, which moves 14 pt in as in Arc.
    static let recordingDotSize = RecordingDotView.size
    static let recordingDotGap: CGFloat = 6

    /// Where a row's icon starts in its pill, after the recording dot while
    /// it shows.
    static func iconStart(isRecording: Bool) -> CGFloat {
      horizontalPadding + (isRecording ? recordingDotSize + recordingDotGap : 0)
    }

    /// The size of a row's button and its room to the pill's end, in a pill
    /// `width` wide whose icon ends at `iconEnd`: at the pill's end, or with
    /// `hasPeek`, before the Peek's badge where the pill has room for both.
    static func button(inPill width: CGFloat, iconEnd: CGFloat, hasPeek: Bool) -> (size: CGFloat, trailing: CGFloat) {
      let beforeBadge = PeekBadge.trailing + PeekBadge.size + PeekBadge.buttonGap
      return hasPeek && iconEnd + PeekBadge.size + beforeBadge <= width
        ? (PeekBadge.size, beforeBadge) : (closeSize, closeTrailing)
    }
    static let cornerRadius: CGFloat = 10
    /// The pill's inset from the list's edges.
    static let inset: CGFloat = 8
    static let titleFont = NSFont.systemFont(ofSize: 14)
    /// How long the pointer rests on a title in the sidebar before it shows in
    /// full.
    static let titleTooltipDelay: Duration = .seconds(2)
  }

  /// A pinned tab's row.
  enum PinnedRow {
    /// The Back to Pinned URL button: the pill's leading end, as wide as
    /// the pill is high, from the pill's edge 9 pt before the icon.
    static let backButtonSize = Row.pillHeight
    static let backButtonLeading = Row.horizontalPadding
    /// Its corners where it isn't the pill's end, beside the recording dot.
    static let recordingBackButtonRadius: CGFloat = 8
    /// Under the pointer, a row that isn't selected fills from here after
    /// its icon, which leaves the icon out of the fill.
    static let hoverFillLeading: CGFloat = 3.5
    /// While the row's recording dot shows, the button starts where the dot
    /// ends, 6 pt before the icon, and is as far past the icon: it never
    /// covers the dot.
    static let recordingBackButtonSize: CGFloat = 30
    static let recordingBackButtonLeading: CGFloat = 6

    /// The button's size and its start before the icon.
    static func backButton(isRecording: Bool) -> (size: CGFloat, leading: CGFloat) {
      isRecording ? (recordingBackButtonSize, recordingBackButtonLeading) : (backButtonSize, backButtonLeading)
    }
    /// The "/" between the icon and the title, which starts 10 pt after the
    /// icon, as Arc's at x=45.
    static let slashWidth: CGFloat = 10
  }

  /// A folder's row.
  enum Folder {
    /// A folder's name: the row's font, a little heavier.
    static let nameFont = NSFont.systemFont(ofSize: 14, weight: .medium)
    /// How far a folder's tabs are indented, as Arc's.
    static let indent: CGFloat = 16
    /// How close two clicks on a folder's name come to rename it. Two slower
    /// ones open and close it.
    static let renameInterval: TimeInterval = 0.25
  }

  /// The site-controls popovers: the Site Control Center and the protected
  /// media balloon.
  enum SiteControlsPopover {
    /// Between the popover's edge and its content, all round. Clair's own:
    /// Arc's Site Control Center has 10.
    static let padding: CGFloat = 14
  }

  /// A closed folder's popover: its width, gap and field, with the sidebar's
  /// rows, six at most before it scrolls.
  enum FolderPopover {
    static let width: CGFloat = 239
    /// From the sidebar's trailing edge.
    static let gap: CGFloat = 5
    /// The field's part, at the top.
    static let fieldHeight: CGFloat = 48
    /// Between the field's part and the rows, so that the first row's pill is
    /// as far from the line, 5 pt, as every pill is from the sides.
    static let listGap: CGFloat = 3
    /// Below the last row, so that its pill is as far from the bottom, 5 pt,
    /// as from the sides, `rowInset`. Rows scroll through it.
    static let listBottom: CGFloat = 2
    static let maxRows = 6
    /// The least room between the popover and the window's top or bottom.
    static let windowMargin: CGFloat = 8
    static let cornerRadius: CGFloat = 10
    /// The field's text; the room before the magnifying glass, its size and
    /// the field's place after it.
    static let fieldFont = NSFont.systemFont(ofSize: 14)
    static let fieldInset: CGFloat = 14
    static let glyphSize: CGFloat = 13
    static let fieldLeading: CGFloat = 36
    static let rowInset: CGFloat = 5
    /// How long the pointer rests on the row before it shows, and how long
    /// it stays once the pointer has left, as in Arc.
    static let delay: Duration = .milliseconds(400)
    static let grace: Duration = .milliseconds(100)
    /// Its growing in from the folder's row as it shows, and shrinking back
    /// as it goes, as in Arc: from three quarters of its size and
    /// transparent, easing out over 0.15 s, and back easing in over 0.1 s.
    static let showDuration: TimeInterval = 0.15
    static let hideDuration: TimeInterval = 0.1
    static let startScale: CGFloat = 0.75
    /// White over its material in Light Mode, and the window's background
    /// in Dark Mode, so that the page shows through it as little as through
    /// Arc's. Arc was probed in Light Mode only: Dark Mode's is Clair's own.
    static let tintOpacity: CGFloat = 0.7

    /// How far its animation has gone `t` of its way through its time, 0 to
    /// 1: easing out as it shows, in as it goes.
    static func eased(_ t: Double, showing: Bool) -> CGFloat {
      let t = CGFloat(min(max(t, 0), 1))
      return showing ? 1 - pow(1 - t, 3) : t * t
    }

    /// Its scale when it has shown `shown` of the way.
    static func scale(shown: CGFloat) -> CGFloat {
      startScale + (1 - startScale) * shown
    }

    /// Its height for a folder of `tabCount` tabs, before the window has its
    /// say.
    static func height(tabCount: Int) -> CGFloat {
      fieldHeight + listGap + Row.pitch * CGFloat(min(max(tabCount, 1), maxRows)) + listBottom
    }

    /// Its frame, in screen coordinates: beside the sidebar's trailing edge
    /// `sidebarTrailing`, centred on the folder's row `row`, moved to stay
    /// 8 pt inside `window`'s top and bottom, no taller than that allows, and
    /// kept on `screen`, its visible frame.
    static func frame(
      row: NSRect, sidebarTrailing: CGFloat, window: NSRect, screen: NSRect, tabCount: Int
    ) -> NSRect {
      // The part of the window on the screen: a window partly off it keeps
      // the popover inside both.
      let visible = window.intersection(screen)
      let area = visible.isEmpty ? window : visible
      let room = max(0, area.height - 2 * windowMargin)
      let height = min(height(tabCount: tabCount), room)
      var y = row.midY - height / 2
      y = min(max(y, area.minY + windowMargin), area.maxY - windowMargin - height)
      y = min(max(y, screen.minY), screen.maxY - height)
      var x = sidebarTrailing + gap
      x = min(max(x, screen.minX), screen.maxX - width)
      return NSRect(x: x, y: y, width: width, height: height)
    }

    /// The room between the folder's row `row` and its popover `popover`,
    /// in which the pointer keeps the popover: as wide as the gap between
    /// them, and as tall as both together, so a slanting way across counts.
    static func between(row: NSRect, popover: NSRect) -> NSRect {
      let minX = min(row.maxX, popover.minX), maxX = max(row.maxX, popover.minX)
      let minY = min(row.minY, popover.minY), maxY = max(row.maxY, popover.maxY)
      return NSRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
  }

  /// The footer's plus menu, as Arc's
  /// (docs/reference/arc-spaces-and-profiles.md).
  enum PlusMenu {
    /// The body's least width, Arc's: it's wider where a row's title needs it, as
    /// in a longer language.
    static let width: CGFloat = 210
    /// From the body's bottom down to the button's top, which the arrow
    /// hangs into.
    static let gap: CGFloat = 16
    static let arrowWidth: CGFloat = 10
    static let arrowHeight: CGFloat = 5
    /// The curve where each of the arrow's sides leaves the body's edge.
    static let arrowJoin: CGFloat = 2
    /// The arrow's tip, at most this far before the body's trailing edge.
    static let arrowTipInset: CGFloat = 19
    /// The least room between the body and the window's sides.
    static let windowMargin: CGFloat = 6
    static let cornerRadius: CGFloat = 12
    /// Above the first row and below the last.
    static let padding: CGFloat = 8
    static let rowHeight: CGFloat = 40
    /// Between two groups: 8, a line of 1, and 8.
    static let lineHeight: CGFloat = 17
    static let lineInset: CGFloat = 12
    static let highlightInset: CGFloat = 8
    static let highlightRadius: CGFloat = 8
    /// The icon's middle, the title's start and the shortcut's end, from
    /// the popover's edges.
    static let iconCentre: CGFloat = 27.5
    static let iconSize: CGFloat = 16
    static let iconWeight = NSFont.Weight.semibold
    static let titleLeading: CGFloat = 50
    static let shortcutTrailing: CGFloat = 20
    static let titleFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
    static let shortcutFont = NSFont.systemFont(ofSize: 13)
    /// The shadow, drawn around the shape in a transparent room this wide
    /// all round the popover's panel.
    static let shadowMargin: CGFloat = 24
    static let shadowBlur: CGFloat = 16
    static let shadowOffset: CGFloat = -3
    static let shadowOpacity: CGFloat = 0.14
    static let darkShadowOpacity: CGFloat = 0.5

    /// The content's size for `items` at its least width: the popover and the
    /// shadow's room.
    static func contentSize(_ items: [SpacesLogic.PlusMenuItem]) -> NSSize {
      NSSize(width: width + 2 * shadowMargin, height: bodyHeight(items) + arrowHeight + 2 * shadowMargin)
    }

    /// The fade in and out, and the scale it grows from at the arrow's tip.
    static let fade: TimeInterval = 0.05
    static let growFrom: CGFloat = 0.96
    /// The plus's turn into a × as the popover opens, and back as it
    /// closes: it goes a little past its end each way.
    static let turn: CGFloat = .pi / 4
    static let turnSpring = SpringCurve(response: 0.2, dampingRatio: 0.5)
    /// A release this soon after the press, still on the button, leaves
    /// the popover open, as a system pull-down does.
    static let clickTime: TimeInterval = 0.3

    /// The body's height for `items`: the rows, a line between groups and
    /// the padding.
    static func bodyHeight(_ items: [SpacesLogic.PlusMenuItem]) -> CGFloat {
      items.reduce(2 * padding) { $0 + ($1 == .divider ? lineHeight : rowHeight) }
    }

    /// Where the popover goes, in screen coordinates: its panel's frame,
    /// the body and the arrow under it, and the arrow tip's x. The body is
    /// `width` wide, or as wide as its rows need, `rowsWidth`, and no wider than
    /// leaves `windowMargin` each side of it in `window`. The body's
    /// trailing edge is the button's, moved to start `windowMargin` inside
    /// `window` where that's before its leading edge; the tip is at the
    /// button's middle or `arrowTipInset` before the body's trailing edge,
    /// whichever comes first. Mirrored right to left.
    static func place(
      button: NSRect, window: NSRect, rowsWidth: CGFloat, bodyHeight: CGFloat, rightToLeft: Bool = false
    ) -> (frame: NSRect, tipX: CGFloat) {
      let width = max(PlusMenu.width, min(rowsWidth.rounded(.up), window.width - 2 * windowMargin))
      let x: CGFloat
      let tipX: CGFloat
      if rightToLeft {
        x = min(button.minX, window.maxX - windowMargin - width)
        tipX = max(button.midX, x + arrowTipInset)
      } else {
        x = max(button.maxX - width, window.minX + windowMargin)
        tipX = min(button.midX, x + width - arrowTipInset)
      }
      let bodyBottom = button.maxY + gap
      return (NSRect(x: x, y: bodyBottom - arrowHeight, width: width, height: bodyHeight + arrowHeight), tipX)
    }
  }

  /// A split's row.
  enum Split {
    /// The gap between the chips.
    static let chipGap: CGFloat = 4
    /// The row's inset around its chips.
    static let inset: CGFloat = 4
    /// The recording dot's place in a chip, as in Arc; the icon starts the
    /// chip's spacing after it.
    static let recordingDotInset: CGFloat = 5
  }

  /// A Peek's favicon on its tab's row: a 24 pt tile holding a favicon as
  /// large as the row's, 6 pt from the pill's end and from the title. The
  /// row's button shows before it, as large and 2 pt from it.
  enum PeekBadge {
    static let size: CGFloat = 24
    static let faviconSize = Row.faviconSize
    static let titleGap: CGFloat = 6
    static let trailing: CGFloat = 6
    static let buttonGap: CGFloat = 2
  }

  /// A Peek's favicon on its favorite's tile, as in Arc: a white tile with a
  /// shadow, over the corner.
  enum FavoritePeekBadge {
    static let size: CGFloat = 20
    static let cornerRadius: CGFloat = 5
    static let faviconSize: CGFloat = 16
    /// Its centre, in from the favorite's trailing edge and top.
    static let trailing: CGFloat = 5
    static let top: CGFloat = 6
    static let shadowRadius: CGFloat = 3
  }

  /// The line between the pinned tabs and "New Tab".
  enum Divider {
    static let height: CGFloat = 17
    /// Where the hairline sits in the row, as Arc's.
    static let hairlineY: CGFloat = 7.5
  }

  /// The Space's icon and name over its tabs.
  enum SpaceHeader {
    /// The header's and its hover pill's, a row's.
    static let height = Row.pillHeight
    /// Room under the header, so the name's centre sits 41 pt above the "New
    /// Tab" row's, as in Arc.
    static let bottomGap: CGFloat = 2.5
    static let leading: CGFloat = 16
    /// The dashed square that shows while the icon is picked.
    static let iconSize: CGFloat = 26
    /// The emoji is 16.5 pt across, from 18 pt in, with the name 44 pt in.
    /// The icon's room in the row; its square is centred on it.
    static let iconWidth: CGFloat = 20
    static let iconFontSize: CGFloat = 14
    static let iconLift: CGFloat = 1
    static let iconGap: CGFloat = 8
    static let nameGap: CGFloat = 2
    /// Arc's name: 13 pt semibold, in the sidebar's secondary grey.
    static let nameFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
    /// Where the name starts while the chevron shows, with or without an icon.
    static let chevronLeading: CGFloat = 44
    /// The More button: 24 pt, 6 pt in from the pill's trailing edge, as in
    /// Arc, with the name kept clear of it.
    static let moreSize: CGFloat = 24
    static let moreTrailing: CGFloat = 14
    static let moreGlyphSize: CGFloat = 13
    static let trailing: CGFloat = 13
    static let trailingWithMore: CGFloat = moreTrailing + moreSize + 4
  }

  /// A favorite's tile.
  enum FavoriteTile {
    static let cornerRadius: CGFloat = 10
    static let iconSize: CGFloat = 16
  }

  /// The footer: a 50 pt band, as in Arc, whose buttons are 8 pt in from the
  /// sidebar's sides, with the Space switcher's strip 2 pt clear of them. Its
  /// glyphs are medium weight like Arc's footer symbols (17 pt medium), 18
  /// pt, so a circled symbol is 18 pt across.
  enum Footer {
    static let height: CGFloat = 50
    static let inset: CGFloat = 8
    /// The Space switcher's room between the buttons, as Arc's: it starts
    /// 1 pt after the downloads button and may reach the plus button.
    static let switcherLeadingGap: CGFloat = 1
    static let switcherTrailingGap: CGFloat = 0
    static let glyphSize: CGFloat = 18
    static let glyphWeight = NSFont.Weight.medium
  }

  /// The downloads list, over the bottom of the tab list.
  enum DownloadsList {
    /// A row, which its hover fill takes, and the room between two.
    static let rowHeight: CGFloat = 48
    static let spacing: CGFloat = 8
    static let cornerRadius: CGFloat = 10
    /// The rows' room from the sidebar's sides, and from the footer.
    static let inset: CGFloat = 4
    static let bottomInset: CGFloat = 2
    /// How far above its rows an open list still has the pointer, so that one
    /// that overshoots the top row doesn't close it.
    static let topReach: CGFloat = 24
    /// The picture, in from the row's leading edge, and where the text starts.
    static let pictureSize: CGFloat = 40
    static let pictureInset: CGFloat = 4
    static let pictureCornerRadius: CGFloat = 6
    /// As far after the picture as a tab's title is after its icon.
    static let textLeading = pictureInset + pictureSize + Row.titleGap
    /// The least room between the text and the row's end, or its controls.
    static let textTrailing: CGFloat = 8
    /// The middles of the name's and the status's lines, from the row's: the
    /// lines overlap by a point.
    static let nameRise: CGFloat = 6.5
    static let statusDrop: CGFloat = 8.5
    static let nameFontSize: CGFloat = 14
    static let statusFontSize: CGFloat = 12
    /// A running download's badge, in its picture's place.
    static let badgeSize: CGFloat = 24
    static let badgeRingWidth: CGFloat = 2
    /// A row's button, its glyph, and its room from the row's end.
    static let buttonSize: CGFloat = 24
    static let buttonGlyphSize: CGFloat = 12
    static let buttonInset: CGFloat = 5
    /// How far the pointer goes before a press on a row drags its file.
    static let dragDistance: CGFloat = 3
    /// Opening, the rows fan out of a stack over the button on this spring,
    /// from this far below their places, and this much further for each row
    /// under them.
    static let openSpring = SpringCurve(response: 2 * .pi / 45, dampingRatio: 1)
    static let openOffset: CGFloat = 24
    static let openStep: CGFloat = 42
    /// Closing, they fall this far as they fade, the lowest first.
    static let closeOffset: CGFloat = 56
    static let closeDuration: TimeInterval = 0.11
    static let closeStagger: TimeInterval = 0.015
    /// The tab list is clear behind the rows, and fades in over this much above
    /// them.
    static let shadeHeight: CGFloat = 170
    /// How fast what's behind the list goes, and comes back once the rows have
    /// gone.
    static let shadeOpenDuration: TimeInterval = 0.18
    static let shadeCloseDuration: TimeInterval = 0.13
    static let shadeCloseDelay: TimeInterval = 0.11
  }

  /// The sidebar's media player, mostly as measured in Arc
  /// (docs/reference/arc-media-player.md).
  enum MediaPlayer {
    /// A card's room from the sidebar's sides, as the update banner's.
    static let inset: CGFloat = 8
    /// The row of controls, which is the card at rest, and the title row
    /// that shows above it under the pointer.
    static let rowHeight: CGFloat = 33
    static let titleRowHeight: CGFloat = 33
    static let cornerRadius: CGFloat = 6
    /// The first and last controls' centres, from the card's sides; the
    /// others are spread evenly between them.
    static let controlInset: CGFloat = 22
    /// The most that previous and next stand from play or pause, which a card
    /// wider than 276 pt, in a sidebar wider than 292 pt, reaches.
    static let widestGap: CGFloat = 58
    /// A control's size, which its hover fill takes: five fit the card of a
    /// 164 pt sidebar exactly.
    static let buttonSize: CGFloat = 26
    static let buttonCornerRadius: CGFloat = 6
    static let glyphSize: CGFloat = 15
    static let glyphWeight = NSFont.Weight.semibold
    static let closeGlyphSize: CGFloat = 12
    static let faviconSize: CGFloat = 16
    static let titleFontSize: CGFloat = 13
    /// Between the title and the close button.
    static let titleGap: CGFloat = 4
    /// Between the tab list's end, where its line may show, and the topmost
    /// card.
    static let topRoom: CGFloat = 8
    /// How many cards show their edge behind the front card at rest, how
    /// much of each shows above the one before it, and how much narrower
    /// than that one it is on each side.
    static let mostBehind = 2
    static let behindEdge: CGFloat = 7
    static let behindInset: CGFloat = 4
    /// Between the cards of a fanned stack.
    static let fanGap: CGFloat = 5
    /// How much of the card behind shows through it.
    static let behindOpacity: CGFloat = 0.72
    /// How long the cards take to open under the pointer and to close, and
    /// the others to make room for one that comes or goes, on `openCurve`,
    /// which is fast off the mark.
    static let openDuration: TimeInterval = 0.2
    static let openCurve: (Float, Float, Float, Float) = (0.15, 0.45, 0.4, 1)
    /// The title row's fade: it lags the card as it opens, and is gone well
    /// before the card has closed.
    static let titleFadeInDuration: TimeInterval = 0.2
    static let titleFadeInCurve: (Float, Float, Float, Float) = (0.4, 0.3, 0.35, 0.9)
    static let titleFadeOutDuration: TimeInterval = 0.07
    static let titleFadeOutCurve: (Float, Float, Float, Float) = (0.3, 0.75, 0.75, 0.8)
    /// A card that comes fades in over `openDuration`; one that goes fades
    /// out over this.
    static let leaveDuration: TimeInterval = 0.15

    /// A card's height: its controls, with its title row while expanded.
    static func cardHeight(expanded: Bool) -> CGFloat {
      expanded ? rowHeight + titleRowHeight : rowHeight
    }
  }

  /// Icon buttons.
  enum IconButton {
    /// The top row's buttons and the downloads button.
    static let regular: CGFloat = 32
    /// The compact top row and the URL field's buttons.
    static let small: CGFloat = 28
    /// The tab row's speaker and close buttons.
    static let tab: CGFloat = 26
    static let cornerRadius: CGFloat = 6
    static let glyphSize: CGFloat = 16
    /// The sidebar's reload arrow, whose ring looks larger than the arrows
    /// beside it at their size. Stop keeps `glyphSize`.
    static let reloadGlyphSize: CGFloat = 15
    /// The page toolbar's buttons' height, at `regular`'s width: Arc's toolbar
    /// buttons and their hover highlight are 32 × 24.
    static let toolbarHeight: CGFloat = 24
    /// The page toolbar's glyphs, smaller than the sidebar's 16: Arc's toolbar
    /// toggle, back, forward and reload ink match SF Symbols at 14 pt, and its
    /// link icon at 12 (docs/reference/arc-toolbar.md, measured 2026-11-22).
    static let toolbarGlyph: CGFloat = 14
    static let toolbarLinkGlyph: CGFloat = 12
    /// Arc's toolbar extension icons are 16 × 16, and its site-controls glyph's
    /// ink is SF Symbols' at 18 pt (regular).
    static let toolbarExtensionGlyph: CGFloat = 16
    static let toolbarSiteControlsGlyph: CGFloat = 18
    /// The permission indicators' red glyphs.
    static let toolbarIndicatorGlyph: CGFloat = 12
  }

  /// A page header: the toolbar, a split's pane header or the Peek's. Its
  /// height is its controls' (`IconButton.toolbarHeight`) and `verticalInset`
  /// above and below them, Arc's 32 pt.
  enum PageHeader {
    /// Between a group's outermost control and the card's edge: Arc's
    /// buttons are centred 21 pt from it.
    static let margin: CGFloat = 5
    /// Between two controls of a group: Arc's are 36 pt apart.
    static let spacing: CGFloat = 4
    static let verticalInset: CGFloat = 4
    /// The header's height, Arc's 32 pt.
    static let height = IconButton.toolbarHeight + 2 * verticalInset
    /// How far below a split's unfocused pane's header the pointer still
    /// shows that header's controls: Arc's reach from the window's top to
    /// 28 pt below the header (measured 2026-12-20).
    static let otherPaneReach: CGFloat = 28
    /// The link icon's button, which ends where the host's background
    /// starts, or before the not-secure lock, and the gap between the two.
    static let linkWidth: CGFloat = 22
    static let notSecureGap: CGFloat = 2
    /// The host's text, and the rounded background it shows under the
    /// pointer, which reaches 6.5 pt past the text on each side in Arc.
    static let hostFont = NSFont.systemFont(ofSize: 13, weight: .medium)
    static let hostPadding: CGFloat = 6.5
  }

  /// The developer bar: a page header taller than the toolbar, as Arc's
  /// (docs/reference/arc-toolbar.md, "Developer Mode").
  enum DeveloperBar {
    /// Above and below its controls, for Arc's 40 pt.
    static let verticalInset: CGFloat = 8
    static let height = IconButton.toolbarHeight + 2 * verticalInset
    /// The URL's: 6.5 pt a character in Arc.
    static let urlFont = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
    /// The line between two groups of controls, and the room it takes.
    static let lineSize = NSSize(width: 1, height: 20)
    static let lineRoom: CGFloat = 9
    /// The stripes, at 45°: each one's width along the bar, and from one to
    /// the next.
    static let stripeWidth: CGFloat = 21
    static let stripePitch: CGFloat = 45
  }

  /// The window's own margins, as in Arc.
  enum Window {
    /// The card's inset at the top, trailing and bottom edges with the
    /// sidebar shown; it touches the sidebar.
    static let shownInset: CGFloat = 10
    /// The card's inset on every edge with the sidebar hidden: the same as
    /// with it shown, as in Arc, so only the card's leading edge moves.
    static let hiddenInset: CGFloat = 10
    /// The revealed sidebar's inset from the window's edges.
    static let revealedInset: CGFloat = 5
  }
}
