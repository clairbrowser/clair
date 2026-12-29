// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import SwiftUI

/// The dialog of filter lists behind "Customize…", with Arc's sections and
/// rows. A checkbox applies at once, so its one button, Done, only closes it.
enum BlockListsDialog {
  static let title = String(
    localized: "Customize Ad Block Lists", bundle: #bundle,
    comment: "Title of the dialog that lists the filter lists Clair blocks ads, trackers and cookie banners with.")

  /// Shows it on `presenter`'s window, unless it's open there already.
  /// `openHomePage` opens a list's page; without it, the rows have no info
  /// button.
  @discardableResult
  static func show(
    on presenter: ClairDialogPresenter, model: ContentBlockingModel, openHomePage: (@MainActor (URL) -> Void)?
  ) -> ClairDialog? {
    guard !presenter.contains(where: { $0.page.title == title }) else { return nil }
    let dialog = ClairDialog(
      ClairDialogPage(
        title: title, content: AnyView(BlockListsView(model: model, openHomePage: openHomePage)),
        buttons: [ClairDialogButton(title: LinkRulesDialog.doneTitle, role: .default)], escapePressesDefault: true))
    presenter.show(dialog) { _ in }
    return dialog
  }
}

/// A headed group of the dialog.
struct BlockListGroup: Identifiable {
  let section: BlockListSection
  let lists: [any ClairBlockList]

  var id: Int { section.rawValue }

  var title: String {
    switch section {
    case .trackers:
      String(
        localized: "Trackers", bundle: #bundle,
        comment: "Customize Ad Block Lists dialog: the heading above the filter lists that block trackers.")
    case .cookieBanners:
      String(
        localized: "Cookie Banners", bundle: #bundle,
        comment: "Customize Ad Block Lists dialog: the heading above the filter lists that hide cookie banners.")
    case .regional:
      String(
        localized: "Regional Ad Blockers", bundle: #bundle,
        comment: """
          Customize Ad Block Lists dialog: the heading above the filter lists that block ads on one language's or \
          region's websites.
          """)
    default:
      String(
        localized: "Ad Blockers", bundle: #bundle,
        comment: "Customize Ad Block Lists dialog: the heading above the filter lists that block ads.")
    }
  }

  /// The catalog's sections and lists, both in its order.
  @MainActor
  static func groups(of lists: [any ClairBlockList]) -> [BlockListGroup] {
    var sections: [BlockListSection] = []
    for list in lists where !sections.contains(list.section) { sections.append(list.section) }
    return sections.map { section in
      BlockListGroup(section: section, lists: lists.filter { $0.section == section })
    }
  }
}

/// The dialog's content: the groups, scrolling at a fixed height as Arc's do,
/// so the regional lists don't make the dialog taller than its window's screen.
struct BlockListsView: View {
  let model: ContentBlockingModel
  let openHomePage: (@MainActor (URL) -> Void)?

  static let height: CGFloat = 340

  var body: some View {
    ScrollView(.vertical) {
      // Not lazy, so that Tab and VoiceOver reach every row.
      VStack(alignment: .leading, spacing: 18) {
        ForEach(BlockListGroup.groups(of: model.lists)) { group in
          VStack(alignment: .leading, spacing: 9) {
            Text(group.title)
              .font(.system(size: 14, weight: .semibold))
              .accessibilityAddTraits(.isHeader)
              .padding(.bottom, 1)
            ForEach(group.lists, id: \.listID) { list in
              BlockListRow(
                list: list,
                isOn: Binding(
                  get: { model.enabled.contains(list.listID) }, set: { model.set(list: list.listID, on: $0) }),
                openHomePage: openHomePage)
            }
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, 6)
      // Clear of the scroller.
      .padding(.trailing, 14)
    }
    .frame(height: Self.height)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("clair.blockLists")
  }
}

/// A list's checkbox and name, and the button that opens its publisher's page.
struct BlockListRow: View {
  let list: any ClairBlockList
  @Binding var isOn: Bool
  let openHomePage: (@MainActor (URL) -> Void)?

  static func infoLabel(_ name: String) -> String {
    String(
      localized: "About \(name)", bundle: #bundle,
      comment: """
        Customize Ad Block Lists dialog: the tooltip of a filter list's info button, which opens its publisher's web page. \
        The placeholder is the list's name, such as “EasyList”.
        """)
  }

  var body: some View {
    HStack(spacing: 8) {
      Toggle(isOn: $isOn) {
        Text(verbatim: list.name)
          .font(.system(size: 13))
          .padding(.leading, 4)
      }
      .toggleStyle(.checkbox)
      .accessibilityIdentifier("clair.blockList.\(list.listID)")
      Spacer(minLength: 8)
      if let openHomePage {
        Button {
          openHomePage(list.homePage)
        } label: {
          Image(systemName: "info.circle")
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(Self.infoLabel(list.name))
        .accessibilityLabel(Self.infoLabel(list.name))
        .accessibilityIdentifier("clair.blockListInfo.\(list.listID)")
      }
    }
  }
}
