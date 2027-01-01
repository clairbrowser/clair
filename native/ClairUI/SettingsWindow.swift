// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// The Settings window's pages, in toolbar order. A later feature adds its
/// page here. The window opens on General each time.
enum SettingsPage: String, CaseIterable {
  case general
  case profiles
  case privacy
  case links
  case advanced

  var label: String {
    switch self {
    case .general:
      String(
        localized: "General", bundle: #bundle,
        comment: "Settings window: the toolbar button and title of the General page.")
    case .profiles:
      String(
        localized: "Profiles", bundle: #bundle,
        comment: "Settings window: the toolbar button and title of the Profiles page.")
    case .privacy:
      String(
        localized: "Privacy", bundle: #bundle,
        comment: "Settings window: the toolbar button and title of the page about blocking ads and trackers.")
    case .links:
      String(
        localized: "Links", bundle: #bundle,
        comment: "Settings window: the toolbar button and title of the page about how links open.")
    case .advanced:
      String(
        localized: "Advanced", bundle: #bundle,
        comment: "Settings window: the toolbar button and title of the Advanced page.")
    }
  }

  var symbol: String {
    switch self {
    case .general: "gearshape"
    case .profiles: "person.2"
    // As Dia's Privacy.
    case .privacy: "shield.lefthalf.filled"
    case .links: "macwindow.on.rectangle"
    case .advanced: "slider.horizontal.3"
    }
  }
}

/// Whether Clair reopens the previous session's windows at launch: off unless
/// the user turns it on. The engine reads it once at launch.
enum RestoreWindowsPreference {
  static let key = "ClairRestoreWindows"

  static func isEnabled(in defaults: UserDefaults) -> Bool {
    defaults.bool(forKey: key)
  }
}

/// When Clair closes idle Today tabs: hours, 0 for Off. A missing value, or
/// one that isn't a choice, means 3 days, as the engine reads it too. The
/// engine reads it on every sweep, so a change applies within minutes.
enum TabAutoClosePreference {
  static let key = "ClairCloseUnpinnedTabsAfterHours"
  static let label = String(
    localized: "Automatically close unpinned tabs", bundle: #bundle,
    comment: "Settings › General: the label of the menu that picks when idle unpinned tabs close.")
  static let defaultHours = 72

  /// The menu's choices, in order.
  static let choices: [(hours: Int, title: String)] = [
    (
      0,
      String(
        localized: "Off", bundle: #bundle,
        comment: "Settings › General: the choice that never closes unpinned tabs by themselves.")
    ),
    (
      12,
      String(
        localized: "12 hours", bundle: #bundle,
        comment: "Settings › General: the choice that closes unpinned tabs after 12 hours unused.")
    ),
    (
      24,
      String(
        localized: "24 hours", bundle: #bundle,
        comment: "Settings › General: the choice that closes unpinned tabs after 24 hours unused.")
    ),
    (
      72,
      String(
        localized: "3 days", bundle: #bundle,
        comment: "Settings › General: the choice that closes unpinned tabs after 3 days unused.")
    ),
    (
      168,
      String(
        localized: "7 days", bundle: #bundle,
        comment: "Settings › General: the choice that closes unpinned tabs after 7 days unused.")
    ),
  ]

  /// The choice a stored value shows as.
  static func choice(for stored: Int?) -> Int {
    guard let stored, choices.contains(where: { $0.hours == stored }) else { return defaultHours }
    return stored
  }

  static func hours(in defaults: UserDefaults) -> Int {
    choice(for: defaults.object(forKey: key) as? Int)
  }
}

/// Chromium's warn-before-quitting setting, through the host.
@MainActor
@Observable
final class WarnBeforeQuitting {
  @ObservationIgnored private let host: (any ClairHost)?
  private(set) var isOn: Bool

  init(host: (any ClairHost)?) {
    self.host = host
    isOn = host?.warnsBeforeQuitting ?? true
  }

  func set(_ on: Bool) {
    host?.warnsBeforeQuitting = on
    isOn = host?.warnsBeforeQuitting ?? on
  }

  /// Re-reads it, as Chromium's own menu item may have changed it.
  func refresh() {
    isOn = host?.warnsBeforeQuitting ?? isOn
  }
}

/// Whether Clair is the default web browser, and the request to make it so.
@Observable
final class DefaultBrowser {
  nonisolated static let bundleIdentifier = "com.clairbrowser.clair"

  private(set) var isClair = false

  /// Re-reads the default from Launch Services.
  func refresh() {
    let probe = URL(string: "https://example.com")!
    let app = NSWorkspace.shared.urlForApplication(toOpen: probe)
    isClair = app.flatMap { Bundle(url: $0)?.bundleIdentifier } == Self.bundleIdentifier
  }

  /// Asks macOS to make this copy of Clair the default browser. macOS confirms
  /// with the user; the state is re-read either way.
  func makeDefault() {
    NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpenURLsWithScheme: "http") {
      [weak self] error in
      let reason = error?.localizedDescription
      Task { @MainActor in
        if let reason {
          NativeLayer.logger.info("Clair didn't become the default browser: \(reason, privacy: .public)")
        }
        self?.refresh()
      }
    }
  }
}

struct GeneralSettingsView: View {
  let defaultBrowser: DefaultBrowser
  /// Sync with iCloud, and what asks before its data there is deleted. Nil
  /// leaves its card out.
  var sync: SyncController?
  var deleteFromCloud: () -> Void = {}
  /// Where the browser controls show.
  @AppStorage(ToolbarPreference.key) private var showsToolbar = true
  /// When idle Today tabs close (tab-auto-close spec, "When tabs close").
  @AppStorage(TabAutoClosePreference.key) private var autoCloseHours = TabAutoClosePreference.defaultHours
  /// Which modifier shows a Space with its number.
  @AppStorage(SpaceShortcutPreference.key) private var spaceShortcut = SpaceShortcutModifier.control.rawValue

  /// A thumbnail's width in the row.
  static let thumbnailWidth: CGFloat = 140

  var body: some View {
    Form {
      Section {
        LabeledContent {
          if defaultBrowser.isClair {
            Image(systemName: "checkmark.circle.fill")
              .foregroundStyle(.green)
              .imageScale(.large)
              .padding(.trailing, 4)
              .accessibilityLabel(
                String(
                  localized: "Default browser", bundle: #bundle,
                  comment: """
                    Settings › General: the default browser row's title, which VoiceOver also reads for the row's \
                    checkmark while Clair is the default.
                    """))
          } else {
            Button(
              String(
                localized: "Make Default", bundle: #bundle,
                comment: "Settings › General: the button that asks macOS to make Clair the default browser.")
            ) { defaultBrowser.makeDefault() }
          }
        } label: {
          // A title and subtitle as the form draws them, laid out here so
          // the button can be centred on both.
          VStack(alignment: .leading, spacing: 2) {
            Text(
              "Default browser", bundle: #bundle,
              comment: """
                Settings › General: the default browser row's title, which VoiceOver also reads for the row's \
                checkmark while Clair is the default.
                """)
            Text(
              defaultBrowser.isClair
                ? String(
                  localized: "Clair is your default browser.", bundle: #bundle,
                  comment: "Settings › General: under Default browser, while Clair is the default.")
                : String(
                  localized: "Clair isn't your default browser.", bundle: #bundle,
                  comment: "Settings › General: under Default browser, while another browser is the default."))
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }
        }
        .labeledContentStyle(CenteredButtonRowStyle())
        LabeledContent(LocationBarPicker.label) {
          LocationBarPicker(showsToolbar: $showsToolbar)
            .frame(width: 2 * Self.thumbnailWidth + LocationBarPicker.spacing)
            .padding(.vertical, 4)
        }
      }
      // A card of its own below the first, as the Advanced page's second.
      Section {
        let modifier = SpaceShortcutPreference.modifier(for: spaceShortcut)
        Picker(
          selection: Binding(
            get: { modifier },
            set: { spaceShortcut = $0.rawValue })
        ) {
          ForEach(SpaceShortcutModifier.allCases, id: \.self) { choice in
            Text(choice.title).tag(choice)
          }
        } label: {
          // A title and subtitle as the default browser row's.
          VStack(alignment: .leading, spacing: 2) {
            Text(SpaceShortcutPreference.label)
            Text(SpaceShortcutPreference.subtitle(for: modifier))
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("clair.spaceShortcutPicker")
      }
      Section {
        Picker(
          TabAutoClosePreference.label,
          selection: Binding(
            get: { TabAutoClosePreference.choice(for: autoCloseHours) },
            set: { autoCloseHours = $0 })
        ) {
          ForEach(TabAutoClosePreference.choices, id: \.hours) { choice in
            Text(choice.title).tag(choice.hours)
          }
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("clair.autoCloseTabsPicker")
      }
      // The page's last card.
      if let sync {
        SyncCard(sync: sync, deleteFromCloud: deleteFromCloud)
      }
    }
    .formStyle(.grouped)
    .scrollDisabled(true)
    .frame(width: SettingsWindowController.width)
    .fixedSize(horizontal: false, vertical: true)
  }
}

/// How links open, and the link rules.
struct LinksSettingsView: View {
  /// Opens the Link Rules dialog on the Settings window.
  let showLinkRules: () -> Void
  @AppStorage(PeekPreference.key) private var peekOnShiftClick = true
  @AppStorage(PeekPreference.otherSitesKey) private var peekForOtherSites = true

  /// Arc's explanation above the Peek toggles.
  static let peekExplanation = String(
    localized:
      """
        Peek is a way to preview a link without opening a new tab. It's perfect for quickly looking at a link from an \
        email or news article.
        """,
    bundle: #bundle,
    comment: """
      Settings › Links: the text above the Peek switches. Peek is Clair's name for a small window that previews a \
      link over the current page.
      """)
  static let otherSitesLabel = String(
    localized: "Open a Peek window when clicking on links to other sites", bundle: #bundle,
    comment: "Settings › Links: a switch. When on, a link from a pinned tab or Favorite to another site opens in Peek.")
  static let otherSitesNote = String(
    localized: "Note: This only affects Favorites and Pinned tabs", bundle: #bundle,
    comment: "Settings › Links: the note under the switch that opens links to other sites in Peek.")
  /// Arc's Air Traffic Control row, with Clair's name, no full stop and no
  /// info button.
  static let linkRulesLabel = String(
    localized: "Choose where links open inside Clair", bundle: #bundle,
    comment: "Settings › Links: the label of the row whose button opens the Link Rules dialog.")
  static let linkRulesButton = String(
    localized: "Link Rules…", bundle: #bundle,
    comment: "Settings › Links: the button that opens the Link Rules dialog, which picks the Space links open in.")

  var body: some View {
    Form {
      Section {
        Toggle(
          String(
            localized: "Open a Peek window when clicking on links with Shift held", bundle: #bundle,
            comment: "Settings › Links: a switch. When on, Shift-clicking a link previews it in a Peek window."),
          isOn: $peekOnShiftClick)
          // Accessibility reads the switch and its label as separate elements.
          .accessibilityIdentifier("clair.peekToggle")
        // `peek` spec, "Links to other sites from pinned tabs and favorites".
        Toggle(isOn: $peekForOtherSites) {
          Text(Self.otherSitesLabel)
          Text(Self.otherSitesNote).italic()
        }
        .accessibilityIdentifier("clair.peekOtherSitesToggle")
      } header: {
        // Above the card in plain text, as Arc's.
        Text(Self.peekExplanation)
          .font(.body)
          .fontWeight(.regular)
          .foregroundStyle(.primary)
          .fixedSize(horizontal: false, vertical: true)
          // 16 pt above the card with the form's own header spacing, as the
          // Profiles page's help text.
          .padding(.bottom, 6)
          .accessibilityIdentifier("clair.peekExplanation")
      }
      // A card of its own below the Peek toggles, as Arc's Links page.
      Section {
        LabeledContent(Self.linkRulesLabel) {
          Button(Self.linkRulesButton, action: showLinkRules)
            .accessibilityIdentifier("clair.linkRulesButton")
        }
        .labeledContentStyle(CenteredButtonRowStyle())
      }
    }
    .formStyle(.grouped)
    .scrollDisabled(true)
    .frame(width: SettingsWindowController.width)
    .fixedSize(horizontal: false, vertical: true)
  }
}

/// A row of a label and a button, centred in its card. The grouped form's own
/// layout sets such a row 1.75 pt above the card's centre. The button keeps its
/// title whole, and the label wraps when there's no room for both.
struct CenteredButtonRowStyle: LabeledContentStyle {
  func makeBody(configuration: Configuration) -> some View {
    HStack(alignment: .center) {
      configuration.label
      Spacer(minLength: 8)
      configuration.content
        .fixedSize()
    }
  }
}

struct AdvancedSettingsView: View {
  let warnBeforeQuitting: WarnBeforeQuitting
  /// Opens chrome://settings in a browser tab.
  let openMoreSettings: () -> Void
  /// Asks before deleting everything Clair keeps.
  let showDataReset: () -> Void

  static let resetLabel = String(
    localized: "Delete everything and start over", bundle: #bundle,
    comment: "Settings › Advanced: the label of the row whose button deletes all of Clair's data, after asking.")
  static let resetButton = String(
    localized: "Delete All Data & Reset…", bundle: #bundle,
    comment: "Settings › Advanced: the button that deletes all of Clair's data and quits, after asking.")

  @AppStorage(WindowDragPreference.key) private var dragFromPageTop = true
  @AppStorage(ToolbarPreference.fullURLKey) private var showsFullURL = false
  @AppStorage(RestoreWindowsPreference.key) private var restoreWindows = false

  var body: some View {
    Form {
      Section {
        Toggle(
          String(
            localized: "Allow window dragging from the top of webpages", bundle: #bundle,
            comment: "Settings › Advanced: a switch. When on, dragging the top strip of a page moves the window."),
          isOn: $dragFromPageTop)
        Toggle(
          String(
            localized: "Show full URL when Toolbar is enabled", bundle: #bundle,
            comment: """
              Settings › Advanced: a switch. When on, the toolbar above the page shows the page's whole address, not \
              only its host. "Toolbar" is the choice in Settings › General › Location bar.
              """),
          isOn: $showsFullURL)
          .accessibilityIdentifier("clair.fullURLToggle")
        Toggle(
          String(
            localized: "Warn before quitting", bundle: #bundle,
            comment: "Settings › Advanced: a switch. When on, Cmd+Q asks before quitting Clair."),
          isOn: Binding(get: { warnBeforeQuitting.isOn }, set: { warnBeforeQuitting.set($0) })
        )
        .accessibilityIdentifier("clair.warnBeforeQuittingToggle")
        Toggle(
          String(
            localized: "When opening Clair, restore windows from previous session", bundle: #bundle,
            comment: "Settings › Advanced: a switch. When on, Clair reopens the last session's windows at launch."),
          isOn: $restoreWindows)
          .accessibilityIdentifier("clair.restoreWindowsToggle")
      }
      Section {
        LabeledContent(
          String(
            localized: "Search, privacy, and more", bundle: #bundle,
            comment: "Settings › Advanced: the label of the row whose button opens Chromium's settings page.")
        ) {
          Button(
            String(
              localized: "More Settings…", bundle: #bundle,
              comment: "Settings › Advanced: the button that opens Chromium's settings page in a tab."),
            action: openMoreSettings)
        }
        .labeledContentStyle(CenteredButtonRowStyle())
      }
      // Last, in a card of its own (settings-window spec).
      Section {
        LabeledContent(Self.resetLabel) {
          Button(Self.resetButton, action: showDataReset)
            .accessibilityIdentifier("clair.deleteAllDataButton")
        }
        .labeledContentStyle(CenteredButtonRowStyle())
      }
    }
    .formStyle(.grouped)
    .scrollDisabled(true)
    .frame(width: SettingsWindowController.width)
    .fixedSize(horizontal: false, vertical: true)
  }
}

/// The toolbar of pages. The window takes the page's name as its title from
/// the selected child.
final class SettingsTabViewController: NSTabViewController {}

/// The Settings window, which Settings… in the application menu opens instead
/// of Chromium's chrome://settings tab.
final class SettingsWindowController: NSObject {
  /// Chromium's IDC_OPTIONS, the application menu's Settings item.
  static let menuTag = 40015
  static let menuTitle = String(
    localized: "Settings…", bundle: #bundle,
    comment: "Application menu item that opens Clair's Settings window.")
  /// The window's width, the same on every page so the window doesn't
  /// change width between them.
  static let width: CGFloat = 580
  static let moreSettingsURL = URL(string: "chrome://settings")!

  private let host: any ClairHost
  private let defaults: UserDefaults
  private let defaultBrowser = DefaultBrowser()
  let profiles: ProfilesPageState
  private let warnBeforeQuitting: WarnBeforeQuitting
  let contentBlocking: ContentBlockingModel
  let sync: SyncController?
  /// The window's dialogs: the filter lists, the profile dialogs, Link Rules and
  /// the data reset.
  private(set) var dialogs: ClairDialogPresenter?

  /// The one Settings window, once it has been opened. Closing only hides it.
  private(set) var window: NSWindow?
  private var becameKey: NSObjectProtocol?

  /// `spaces` is the app's model of Spaces and profiles, and `contentBlocking`
  /// of what's blocked, new ones over `host` when nil.
  init(
    host: any ClairHost, spaces: SpacesModel? = nil, contentBlocking: ContentBlockingModel? = nil,
    sync: SyncController? = nil, defaults: UserDefaults = .standard
  ) {
    self.host = host
    self.sync = sync
    self.defaults = defaults
    let spaces = spaces ?? SpacesModel(host: host)
    profiles = ProfilesPageState(spaces: spaces, host: host)
    self.contentBlocking = contentBlocking ?? ContentBlockingModel(host: host, spaces: spaces)
    warnBeforeQuitting = WarnBeforeQuitting(host: host)
    super.init()
    sync?.ask = { [weak self] in
      guard let dialogs = self?.dialogs else { return .cancel }
      return await SyncDialogs.choose(on: dialogs)
    }
  }

  /// Points Chromium's Settings item in the application menu at this window
  /// and titles it as Arc does. If the item isn't there, it's left alone, so it
  /// still opens chrome://settings.
  @discardableResult
  func install(in mainMenu: NSMenu?) -> Bool {
    guard let item = mainMenu?.items.first?.submenu?.items.first(where: { $0.tag == Self.menuTag }) else {
      NativeLayer.logger.error("The application menu has no Settings item; leaving it to Chromium")
      return false
    }
    item.title = Self.menuTitle
    item.target = self
    item.action = #selector(choose)
    return true
  }

  /// Reads again what Chromium keeps, after an import changed the settings:
  /// the preferences' rows follow by themselves.
  func refresh() {
    warnBeforeQuitting.refresh()
  }

  /// Brings the Settings window to the front, opening it the first time.
  func show() {
    let window = self.window ?? makeWindow()
    let opens = !window.isVisible
    // It opens on General each time.
    if opens, let tabs = window.contentViewController as? NSTabViewController {
      tabs.selectedTabViewItemIndex = 0
    }
    defaultBrowser.refresh()
    warnBeforeQuitting.refresh()
    NSApplication.shared.activate()
    window.makeKeyAndOrderFront(nil)
    // With keyboard navigation on, AppKit gives the page's first control the
    // focus as the window orders in, which draws a ring around it. The window
    // opens with nothing focused; Tab still goes to the first control.
    if opens {
      window.makeFirstResponder(nil)
    }
  }

  /// Opens chrome://settings in a browser tab and closes the Settings window,
  /// so the tab is in front.
  func openMoreSettings() {
    host.open(Self.moreSettingsURL)
    window?.close()
  }

  @objc private func choose() {
    show()
  }

  /// "Customize…" on the Privacy page: the filter lists, in a dialog on the
  /// Settings window. It stays open behind a list's page.
  @discardableResult
  func showBlockLists() -> ClairDialog? {
    guard let dialogs else { return nil }
    return BlockListsDialog.show(on: dialogs, model: contentBlocking) { [weak self] in self?.host.open($0) }
  }

  /// "Link Rules…": the rules and Spaces as they are now, in a dialog on the
  /// Settings window. Ignored while it's already open.
  @discardableResult
  func showLinkRules() -> ClairDialog? {
    guard let dialogs,
      !dialogs.contains(where: { $0.page.title == LinkRulesState.title })
    else { return nil }
    return LinkRulesDialog.show(on: dialogs, host: host, spaces: profiles.spaces).0
  }

  /// "Delete All Data & Reset…": asks in a dialog on the Settings window, and
  /// resets Clair once confirmed. Ignored while it's already open. The window
  /// closes first: Chromium closes only its own as it quits.
  @discardableResult
  func showDataReset() -> ClairDialog? {
    guard let dialogs else { return nil }
    return DataResetDialog.show(on: dialogs, isSyncing: sync?.isOn == true) { [weak self] in
      self?.window?.close()
      // Before anything is deleted, so that nothing of it reaches iCloud.
      self?.sync?.turnOff()
      self?.host.deleteAllDataAndQuit()
    }
  }

  /// "Delete from iCloud…": asks in a dialog on the Settings window. Ignored
  /// while it's already open.
  @discardableResult
  func showDeleteFromCloud() -> ClairDialog? {
    guard let dialogs, let sync, !dialogs.contains(where: { $0.page.title == SyncDialogs.deleteTitle }) else {
      return nil
    }
    let dialog = ClairDialog(SyncDialogs.deletePage())
    dialogs.show(dialog) { answer in
      if answer == .accepted { Task { await sync.deleteFromCloud() } }
    }
    return dialog
  }

  private func page(_ page: SettingsPage) -> NSViewController {
    let view: AnyView =
      switch page {
      case .general: 
        AnyView(
          GeneralSettingsView(
            defaultBrowser: defaultBrowser, sync: sync, deleteFromCloud: { [weak self] in self?.showDeleteFromCloud() }))
      case .profiles: AnyView(ProfilesSettingsView(state: profiles, actions: self))
      case .privacy:
        AnyView(PrivacySettingsView(model: contentBlocking) { [weak self] in self?.showBlockLists() })
      case .links: AnyView(LinksSettingsView { [weak self] in self?.showLinkRules() })
      case .advanced:
        AnyView(
          AdvancedSettingsView(
            warnBeforeQuitting: warnBeforeQuitting,
            openMoreSettings: { [weak self] in self?.openMoreSettings() },
            showDataReset: { [weak self] in self?.showDataReset() }))
      }
    let controller = NSHostingController(rootView: view.defaultAppStorage(defaults))
    controller.sizingOptions = .preferredContentSize
    controller.title = page.label
    return controller
  }

  private func makeWindow() -> NSWindow {
    let tabs = SettingsTabViewController()
    tabs.tabStyle = .toolbar
    for page in SettingsPage.allCases {
      let item = NSTabViewItem(viewController: self.page(page))
      item.identifier = page.rawValue
      item.label = page.label
      item.image = NSImage(systemSymbolName: page.symbol, accessibilityDescription: page.label)
      tabs.addTabViewItem(item)
    }
    tabs.selectedTabViewItemIndex = 0

    let window = NSWindow(contentViewController: tabs)
    window.styleMask = [.titled, .closable]
    window.toolbarStyle = .preference
    window.isReleasedWhenClosed = false
    window.center()
    becameKey = NotificationCenter.default.addObserver(
      forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.defaultBrowser.refresh() }
    }
    self.window = window
    dialogs = ClairDialogPresenter(window: window)
    return window
  }
}

// MARK: The Profiles page's actions

extension SettingsWindowController: ProfilesPageActions {
  func addProfile() {
    guard let dialogs else { return }
    ProfileDialogs.showNewProfile(on: dialogs, spaces: profiles.spaces) { [weak self] profileID in
      if let profileID {
        self?.profiles.select(profileID)
      }
    }
  }

  func removeProfile(_ profile: any ClairProfile) {
    guard let dialogs, profiles.spaces.canDeleteProfile(profile.profileID) else { return }
    let index = profiles.spaces.profiles.firstIndex { $0.profileID == profile.profileID } ?? 0
    let profileID = profile.profileID
    ProfileDialogs.showDelete(of: profile, on: dialogs, spaces: profiles.spaces) { [weak self] deleted in
      if deleted {
        self?.profiles.removed(profileID, at: index)
      }
    }
  }

  func renameProfile(_ profile: any ClairProfile) {
    guard let dialogs else { return }
    ProfileDialogs.showRename(of: profile, on: dialogs, spaces: profiles.spaces)
  }

  /// "Other…": macOS's folder picker, as a sheet on the Settings window.
  func chooseDownloadFolder() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = false
    panel.canCreateDirectories = true
    panel.prompt = String(
      localized: "Select", bundle: #bundle,
      comment: "Settings › Profiles: the button of the folder picker that chooses where downloads go.")
    panel.directoryURL = profiles.downloadDirectory
    let done: (NSApplication.ModalResponse) -> Void = { [weak self, weak panel] response in
      guard response == .OK, let url = panel?.url else { return }
      self?.profiles.useFolder(url)
    }
    if let window {
      panel.beginSheetModal(for: window, completionHandler: done)
    } else {
      done(panel.runModal())
    }
  }

  func didOpenLink() {
    window?.close()
  }
}
