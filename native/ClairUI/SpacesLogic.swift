// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The Spaces' logic that the sidebar, the menu bar and Manage Spaces share,
/// kept apart from the views so it can be tested.
enum SpacesLogic {
  // MARK: Switching

  /// The Space `step` places after `spaceID` in the order, wrapping around at
  /// the ends, as Next and Previous Space do in Arc. Nil with fewer than two
  /// Spaces or for an unknown one.
  static func neighbour(of spaceID: SpaceID, by step: Int, in spaces: [any ClairSpace]) -> SpaceID? {
    guard spaces.count > 1, let index = spaces.firstIndex(where: { $0.spaceID == spaceID }) else { return nil }
    let count = spaces.count
    return spaces[((index + step) % count + count) % count].spaceID
  }

  /// The Space its number shortcut shows: the first nine, counting from 1.
  static func space(number: Int, in spaces: [any ClairSpace]) -> SpaceID? {
    guard (1...9).contains(number), number <= spaces.count else { return nil }
    return spaces[number - 1].spaceID
  }

  /// Which side the new Space slides in from: the trailing one for a Space
  /// later in the order (spaces spec, "Switching animation").
  static func slidesFromTrailing(to spaceID: SpaceID, from previous: SpaceID, in spaces: [any ClairSpace]) -> Bool {
    guard let to = spaces.firstIndex(where: { $0.spaceID == spaceID }),
      let from = spaces.firstIndex(where: { $0.spaceID == previous })
    else { return true }
    return to > from
  }

  // MARK: The footer's switcher

  struct SwitcherItem: Equatable, Identifiable {
    let spaceID: SpaceID
    let name: String
    /// The Space's emoji, or nil for a dot.
    let icon: String?
    private(set) var isCurrent: Bool
    /// For the runtime suite: "clair.space.1" for the first Space.
    let identifier: String
    /// The name of the Space's profile, for its tooltip's chip: nil with one
    /// profile, where it says nothing.
    var profileName: String?
    /// The keys that show the Space, such as ⌃ and 1, for its tooltip: none
    /// from the tenth Space on.
    var shortcut: [String] = []

    var id: SpaceID { spaceID }

    /// The same item, not marked current, as while the New Space form shows.
    var notCurrent: SwitcherItem {
      var item = self
      item.isCurrent = false
      return item
    }
  }

  /// How many Spaces have a shortcut: the numbers 1 to 9.
  static let shortcutCount = 9

  /// The keys that show a Space.
  struct Shortcut: Equatable {
    /// The number's key, "1" to "9": a menu item's key equivalent.
    let key: String
    let modifier: SpaceShortcutModifier

    /// The key caps, for the switcher's tooltip.
    var keys: [String] { [modifier.symbol, key] }
  }

  /// The shortcut of the Space at `index` while Spaces take `modifier`, or
  /// nil from the tenth Space on. The one place that says what a Space's
  /// keys are.
  static func shortcut(forSpaceAt index: Int, modifier: SpaceShortcutModifier) -> Shortcut? {
    (0..<shortcutCount).contains(index) ? Shortcut(key: "\(index + 1)", modifier: modifier) : nil
  }

  /// One item per Space, in order, or none with one Space unless
  /// `includingOne`, as while the New Space form shows. Each has its
  /// profile's name while there is more than one of `profiles`, and its
  /// shortcut's keys with `modifier`.
  static func switcherItems(
    _ spaces: [any ClairSpace], profiles: [any ClairProfile] = [], shown: SpaceID, includingOne: Bool = false,
    modifier: SpaceShortcutModifier = .control
  ) -> [SwitcherItem] {
    guard spaces.count > 1 || (includingOne && !spaces.isEmpty) else { return [] }
    return spaces.enumerated().map { index, space in
      SwitcherItem(
        spaceID: space.spaceID, name: space.name, icon: space.icon, isCurrent: space.spaceID == shown,
        identifier: "clair.space.\(index + 1)",
        profileName: profiles.count > 1 ? profiles.first { $0.profileID == space.profileID }?.name : nil,
        shortcut: shortcut(forSpaceAt: index, modifier: modifier)?.keys ?? [])
    }
  }

  /// Where an item at `index` of `count`, dragged `translation` points along
  /// a strip of items `pitch` apart, lands: the nearest slot, clamped to the
  /// strip.
  static func dragTarget(from index: Int, translation: CGFloat, pitch: CGFloat, count: Int) -> Int {
    guard count > 0, pitch > 0 else { return index }
    let target = index + Int((translation / pitch).rounded())
    return min(max(target, 0), count - 1)
  }

  /// Where the item at `index`, dragged `translation` points along a strip
  /// whose items' centres are `centers`, lands: the slot whose centre is
  /// nearest where its own centre was dropped, the farther one from `index`
  /// at a tie, as `dragTarget(from:translation:pitch:count:)` rounds. For a
  /// strip whose items aren't all as wide, as a compact switcher's.
  static func dragTarget(from index: Int, translation: CGFloat, centers: [CGFloat]) -> Int {
    guard centers.indices.contains(index) else { return index }
    let dropped = centers[index] + translation
    var best = index
    for slot in centers.indices {
      let distance = abs(centers[slot] - dropped)
      let bestDistance = abs(centers[best] - dropped)
      if distance < bestDistance - 0.001
        || (abs(distance - bestDistance) <= 0.001 && abs(slot - index) > abs(best - index))
      {
        best = slot
      }
    }
    return best
  }

  /// How far each item's drawing moves along the strip while the item at
  /// `index` is dragged and would land at `target`: every item it has passed
  /// moves by the dragged item's width toward the place it left, which opens
  /// a gap as wide as the dragged item where it would land; the others, and
  /// the dragged item itself, don't move. The width is the dragged item's,
  /// since a compact strip's wide item is wider than the rest, and the side
  /// comes from the centres, so a strip laid out right to left moves them the
  /// right way.
  static func dragOffsets(from index: Int, to target: Int, widths: [CGFloat], centers: [CGFloat]) -> [CGFloat] {
    let none = [CGFloat](repeating: 0, count: widths.count)
    guard widths.count == centers.count, widths.indices.contains(index), widths.indices.contains(target),
      index != target
    else { return none }
    let passed = target < index ? target..<index : (index + 1)..<(target + 1)
    return widths.indices.map { slot in
      guard passed.contains(slot) else { return 0 }
      return centers[index] > centers[slot] ? widths[index] : -widths[index]
    }
  }

  // MARK: Menus

  /// An item of the Space header's menu (spaces spec, "Space header").
  struct MenuItem: Equatable {
    enum Command: Equatable {
      /// Set Profile is a submenu of `profileMenu(_:checked:)`.
      case changeIcon, removeIcon, rename, setProfile, newFolder, manage, delete
    }

    let title: String
    let command: Command
    let isEnabled: Bool
  }

  /// An item of the footer's plus menu (sidebar spec, "Plus menu"), with its
  /// icon, its title and its shortcut, as Arc's rows.
  enum PlusMenuItem: Equatable {
    case newSpace, newFolder, divider, newSplit, newTab

    /// The row's SF Symbol, or nil for the line.
    var symbol: String? {
      switch self {
      case .newSpace: "plus.rectangle.portrait"
      case .newFolder: "folder"
      case .divider: nil
      // SF Symbols has no split with a plus, as Arc's icon.
      case .newSplit: "square.split.2x1"
      case .newTab: "plus.rectangle"
      }
    }

    /// The row's title, or nil for the line. New Space has no ellipsis
    /// here, as in Arc; the Spaces menu keeps its own.
    var title: String? {
      switch self {
      case .newSpace:
        String(
          localized: "New Space", bundle: #bundle,
          comment: "Row of the popover the sidebar's + button opens. Starts making a new Space.")
      case .newFolder:
        String(
          localized: "New Folder", bundle: #bundle,
          comment: "Item in the sidebar's + menu. Makes a new folder among the pinned tabs.")
      case .divider: nil
      case .newSplit:
        String(
          localized: "New Split", bundle: #bundle,
          comment: "Row of the popover the sidebar's + button opens. Splits the window's tab with a new tab.")
      case .newTab: NewTabRowView.title
      }
    }

    /// The keys shown at the row's trailing end, as the menu bar's.
    var shortcut: [String] {
      switch self {
      case .newSpace, .newFolder, .divider: []
      case .newSplit: ["⌃", "⇧", "="]
      case .newTab: ["⌘", "T"]
      }
    }
  }

  /// The plus menu: New Space, New Folder, a divider, New Split and New Tab,
  /// or New Tab alone in incognito and guest windows.
  static func plusMenu(showsSpaces: Bool) -> [PlusMenuItem] {
    showsSpaces ? [.newSpace, .newFolder, .divider, .newSplit, .newTab] : [.newTab]
  }

  /// The header's menu, a nil for each separator: Remove Space Icon only for
  /// a Space with an icon, and Delete Space off for the only Space.
  static func headerMenu(spaceCount: Int, hasIcon: Bool) -> [MenuItem?] {
    var items: [MenuItem?] = [
      MenuItem(
        title: String(
          localized: "Change Space Icon…", bundle: #bundle,
          comment: "Menu item of the Space's name above the sidebar. Picks the Space's emoji icon."),
        command: .changeIcon, isEnabled: true),
      MenuItem(
        title: String(
          localized: "Rename Space…", bundle: #bundle,
          comment: "Menu item of the Space's name above the sidebar. Starts renaming the Space."), command: .rename,
        isEnabled: true),
      MenuItem(
        title: String(
          localized: "Set Profile", bundle: #bundle,
          comment: """
            Menu item of the Space's name above the sidebar, with a submenu of the profiles the Space can use.
            """),
        command: .setProfile, isEnabled: true),
      nil,
      MenuItem(
        title: String(
          localized: "New Folder", bundle: #bundle,
          comment: "Menu item, in the Space's menu and the sidebar's plus menu. Makes a folder in the Space."),
        command: .newFolder, isEnabled: true),
      nil,
      MenuItem(
        title: String(
          localized: "Manage Spaces…", bundle: #bundle,
          comment: "Menu item, in the Space's menu and the Spaces menu. Opens the Manage Spaces dialog."),
        command: .manage, isEnabled: true),
      nil,
      MenuItem(
        title: String(
          localized: "Delete Space", bundle: #bundle,
          comment:
            "Menu item of the Space's name above the sidebar, and the confirming dialog's button. Deletes the Space."),
        command: .delete, isEnabled: spaceCount > 1),
    ]
    if hasIcon {
      items.insert(
        MenuItem(
          title: String(
            localized: "Remove Space Icon", bundle: #bundle,
            comment: "Menu item of the Space's name above the sidebar. Removes the Space's emoji icon."),
          command: .removeIcon, isEnabled: true), at: 1)
    }
    return items
  }

  /// An item of a profile menu: Set Profile, Change Profile and the profile
  /// popups (profiles spec, "Changing a Space's profile").
  struct ProfileMenuItem: Equatable {
    enum Command: Equatable {
      case profile(ProfileID)
      case newProfile
    }

    let title: String
    let command: Command
    let isChecked: Bool
  }

  static let newProfileTitle = String(
    localized: "New Profile…", bundle: #bundle,
    comment: "Last item of a menu of profiles. Makes a profile for the Space.")

  /// Every profile, in order, with a checkmark on `checked`, then a nil for
  /// the separator and "New Profile…", as Arc's menu.
  static func profileMenu(_ profiles: [any ClairProfile], checked: ProfileID?) -> [ProfileMenuItem?] {
    profiles.map { profile in
      ProfileMenuItem(title: profile.name, command: .profile(profile.profileID), isChecked: profile.profileID == checked)
    } + [nil, ProfileMenuItem(title: newProfileTitle, command: .newProfile, isChecked: false)]
  }

  /// "1 Space" or "2 Spaces", or nil for a profile no Space uses, as Arc's
  /// Profiles list shows it.
  static func spaceCountLabel(_ count: Int) -> String? {
    switch count {
    case 0: nil
    default:
      String(
        localized: "\(count) Spaces", bundle: #bundle,
        comment:
          """
            How many Spaces, beside a profile in Settings › Profiles and in the import dialog's summary. The \
            placeholder is that number.
            """
      )
    }
  }

  /// Text for the confirmation of a Space's new profile, after Arc's.
  static func profileChangeTitle(_ profileName: String) -> String {
    String(
      localized: "Switch to your “\(profileName)” Profile?", bundle: #bundle,
      comment: "Title of the dialog that confirms a Space's new profile. The placeholder is the profile's name.")
  }

  static func profileChangeMessage(_ spaceName: String) -> String {
    String(
      localized: """
        Each Profile has different browser data, so your “\(spaceName)” Space might look a little different! \
        For example, some websites might log you out, or you might need to reinstall an extension. \
        Its tabs reload. You can't undo this action.
        """,
      bundle: #bundle,
      comment: "Message of the dialog that confirms a Space's new profile. The placeholder is the Space's name.")
  }

  static let profileChangeButton = String(
    localized: "Switch it up", bundle: #bundle,
    comment: "Button in the dialog that confirms a Space's new profile. Switches the Space to it.")

  /// The notice after Move to › moves a tab the window doesn't show
  /// (spaces spec, "Moving a tab to another Space").
  static func movedNotice(_ spaceName: String) -> String {
    String(
      localized: "Tab was moved to \(spaceName)", bundle: #bundle,
      comment:
        """
          Notice after the Move to menu moves a tab to a Space the window doesn't show. The placeholder is that Space's \
          name.
          """
    )
  }

  /// The same for a folder (tab-folders spec, "Moving a folder to another
  /// Space").
  static func folderMovedNotice(_ spaceName: String) -> String {
    String(
      localized: "Folder was moved to \(spaceName)", bundle: #bundle,
      comment:
        """
          Notice after the Move to menu moves a folder to a Space the window doesn't show. The placeholder is that \
          Space's name.
          """
    )
  }

  /// The Spaces a tab of `spaceID` can move to, in order: every other one.
  /// Empty with one Space, so Move to › lists none.
  static func moveTargets(from spaceID: SpaceID, in spaces: [any ClairSpace]) -> [any ClairSpace] {
    spaces.count > 1 ? spaces.filter { $0.spaceID != spaceID } : []
  }

  /// A Space's name with its icon before it, as menus show it.
  static func label(of space: any ClairSpace) -> String {
    guard let icon = space.icon, !icon.isEmpty else { return space.name }
    return "\(icon) \(space.name)"
  }

  // MARK: Deleting

  /// Whether deleting a Space asks first: only when it has tabs, in any
  /// window, or folders (spaces spec, "Deleting a Space").
  static func deletionNeedsConfirmation(tabCount: Int, folderCount: Int = 0) -> Bool {
    tabCount > 0 || folderCount > 0
  }

  /// Text for the confirmation, worded for Clair: its tabs close.
  static func deletionTitle(_ name: String) -> String {
    String(
      localized: "Delete the “\(name)” Space?", bundle: #bundle,
      comment:
        "Title of the dialog that confirms deleting a Space with tabs or folders. The placeholder is the Space's name.")
  }

  static func deletionMessage(tabCount: Int, folderCount: Int = 0) -> String {
    switch (tabCount, folderCount) {
    case (_, 0):
      String(
        localized: "Deleting it closes its \(tabCount) tabs.", bundle: #bundle,
        comment: """
          Message of the dialog that confirms deleting a Space, for a Space with tabs and no folders. The \
          placeholder is the number of its tabs.
          """)
    case (0, _):
      String(
        localized: "Deleting it removes its \(folderCount) folders.", bundle: #bundle,
        comment: """
          Message of the dialog that confirms deleting a Space, for a Space with folders and no tabs. The \
          placeholder is the number of its folders.
          """)
    default:
      String(
        localized: "Deleting it closes its \(tabCount) tabs and removes its \(folderCount) folders.",
        bundle: #bundle,
        comment: """
          Message of the dialog that confirms deleting a Space, for a Space with tabs and folders. The \
          placeholders are the number of its tabs and the number of its folders.
          """)
    }
  }

  // MARK: Names

  /// A name as typed, without the spaces around it; empty when it has none.
  static func cleanName(_ name: String) -> String {
    name.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

/// An icon the user chooses, a Space's or a tab's, is one emoji.
nonisolated enum EmojiIcon {
  /// What typing or picking `text` into the icon field does.
  enum Edit: Equatable {
    /// The icon becomes this emoji.
    case set(String)
    /// The icon goes.
    case clear
    /// The icon stays as it was: `text` has no emoji.
    case unchanged
  }

  /// Keeps the first emoji of `text`, with its skin tone or joined parts; an
  /// empty `text` clears the icon, and text with no emoji changes nothing.
  static func edit(for text: String) -> Edit {
    if text.isEmpty { return .clear }
    guard let emoji = text.first(where: isEmoji) else { return .unchanged }
    return .set(String(emoji))
  }

  /// Whether a character is an emoji that shows as one: a digit or "#" can
  /// start an emoji sequence but isn't one alone.
  static func isEmoji(_ character: Character) -> Bool {
    let scalars = character.unicodeScalars
    guard let first = scalars.first else { return false }
    if scalars.contains(where: { $0.properties.isEmojiPresentation }) {
      return true
    }
    // A text-default symbol such as ✈ made an emoji by its selector, or a
    // keycap sequence.
    return first.properties.isEmoji && scalars.count > 1
  }
}

/// What the New Space form holds (spaces spec, "Creating a Space").
struct NewSpaceFormState: Equatable {
  var name = ""
  var icon: String?
  /// The profile chosen in its popup: at first, that of the Space shown
  /// before (profiles spec, "Choosing a profile for a new Space").
  var profileID: ProfileID?

  /// "Create Space" is off until a name is typed.
  var canCreate: Bool { !SpacesLogic.cleanName(name).isEmpty }
}
