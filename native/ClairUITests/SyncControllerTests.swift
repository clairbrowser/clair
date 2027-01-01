// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation
import Testing

@testable import ClairUI

/// Two Macs and one iCloud (`icloud-sync`).
@MainActor
final class SyncControllerTests {
  /// One Mac: an engine, its settings and its way to iCloud.
  @MainActor
  final class Mac {
    let host = FakeHost()
    let transport: FakeTransport
    let backups: SidebarBackups
    let defaults: UserDefaults
    let suite = "SyncControllerTests-\(UUID().uuidString)"
    let folder = FileManager.default.temporaryDirectory.appending(path: "SyncControllerTests-\(UUID().uuidString)")
    let store: SyncStateStore
    var date = Date(timeIntervalSince1970: 1_798_700_000)
    private(set) var sync: SyncController!
    var answer = SyncController.Choice.cancel
    private(set) var questions = 0

    init(_ cloud: FakeCloud) {
      transport = FakeTransport(cloud)
      backups = SidebarBackups(host: host, store: SidebarBackupStore(folder: folder.appending(path: "Backups")))
      defaults = UserDefaults(suiteName: suite)!
      store = SyncStateStore(file: folder.appending(path: "Sync.json"))
      makeController()
    }

    func makeController() {
      sync = SyncController(
        host: host, transport: transport, backups: backups, defaults: defaults, store: store,
        now: { [weak self] in self?.date ?? Date() })
      sync.ask = { [weak self] in
        guard let self else { return .cancel }
        questions += 1
        return answer
      }
    }

    /// Lets the page settle, and what changed go to iCloud and come from it.
    func meet() async {
      date += 61
      await sync.syncNow()
      await sync.settle()
      await sync.syncNow()
    }

    deinit {
      // Whatever the state's file was still to be written with.
      store.flush()
      UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
      try? FileManager.default.removeItem(at: folder)
    }

    func edit(_ id: String, _ key: String, _ value: Any?) {
      var record = host.sidebar[id]!
      record[key] = value
      host.put(record)
    }

    func text(_ id: String, _ key: String = "name") -> String? { host.sidebar[id]?[key] as? String }
    var ids: Set<String> { Set(host.sidebar.keys) }
    /// Whether an idle tab may close by itself now.
    var closesTabs: Bool { host.closesSyncedTabsUntil.map { date <= $0 } ?? true }

    /// Quits and launches again.
    func relaunch() async {
      store.flush()
      makeController()
      await sync.start()
    }
  }

  let cloud = FakeCloud()
  lazy var a = Mac(cloud)
  lazy var b = Mac(cloud)

  init() {
    a.host.sidebar = [
      "p": ["id": "p", "kind": "profile", "name": "Personal", "default": true, "directory": "Default"],
      "home": ["id": "home", "kind": "space", "name": "Home", "profile": "p", "order": "a0"],
      "work": ["id": "work", "kind": "space", "name": "Work", "profile": "p", "order": "a1"],
      "trip": ["id": "trip", "kind": "folder", "space": "home", "order": "a0", "name": "Trip"],
      "mail": pin("mail", space: "home", order: "a1"),
      "news": tab("news", space: "home", order: "a0"),
      "star": [
        "id": "star", "kind": "pin", "profile": "p", "order": "a0", "url": "https://star.example/", "title": "Star",
      ],
    ]
    b.host.sidebar = [
      "q": ["id": "q", "kind": "profile", "name": "Default", "default": true, "directory": "Default"],
      "mine": ["id": "mine", "kind": "space", "name": "Mine", "profile": "q", "order": "a0"],
      "own": tab("own", space: "mine", order: "a0"),
    ]
  }

  private func pin(_ id: String, space: String, order: String) -> [String: Any] {
    ["id": id, "kind": "pin", "space": space, "order": order, "url": "https://\(id).example/", "title": id]
  }

  private func tab(_ id: String, space: String, order: String) -> [String: Any] {
    ["id": id, "kind": "tab", "space": space, "order": order, "url": "https://\(id).example/", "title": id, "used": 0]
  }

  /// Both Macs on, with A's sidebar.
  private func connect() async {
    await a.sync.turnOn()
    b.answer = .useCloud
    await b.sync.turnOn()
  }

  private func meet() async {
    await a.meet()
    await b.meet()
    await a.meet()
    await b.meet()
  }

  // MARK: Turning it on

  /// "The first Mac": nothing in iCloud, so no question.
  @Test func theFirstMacUploadsWithoutAsking() async {
    let before = a.host.sidebar
    await a.sync.turnOn()
    #expect(a.questions == 0 && a.sync.isOn)
    #expect(NSDictionary(dictionary: a.host.sidebar) == NSDictionary(dictionary: before))
    #expect(Set(cloud.current.keys) == ["p", "home", "work", "trip", "mail", "news", "star", "settings"])
    await a.meet()
    #expect(a.sync.status == .upToDate)
  }

  /// "Using iCloud's", and "Default profiles with different names".
  @Test func usingICloudsReplacesTheSidebarAfterABackup() async throws {
    a.defaults.set(168, forKey: TabAutoClosePreference.key)
    a.host.pageIcons["mail"] = Data("png".utf8)
    await connect()
    #expect(b.questions == 1 && b.sync.isOn)
    #expect(b.ids == a.ids)
    #expect(b.text("home", "profile") == "p")
    #expect(b.text("p", "directory") == "Default")
    #expect(b.host.pageIcons["mail"] == Data("png".utf8))
    #expect(TabAutoClosePreference.hours(in: b.defaults) == 168)
    let backup = try #require(b.backups.store.latest())
    #expect(backup.reason == .beforeSync && backup.items.contains { $0.record.id == "own" })
  }

  /// "Replacing iCloud's" and "Another Mac replaced it".
  @Test func replacingICloudsReachesTheOtherMac() async throws {
    await a.sync.turnOn()
    b.answer = .replaceCloud
    await b.sync.turnOn()
    #expect(Set(cloud.current.keys) == ["q", "mine", "own", "settings"])
    await a.meet()
    #expect(a.ids.subtracting(["p"]) == ["q", "mine", "own"])
    #expect(a.backups.store.latest()?.reason == .beforeSync)
  }

  /// "The connection drops": nothing changes elsewhere, and it's finished later,
  /// after a relaunch too.
  @Test func aReplacementThatStopsHalfwayIsFinishedLater() async {
    await a.sync.turnOn()
    let before = cloud.current
    b.answer = .replaceCloud
    b.transport.dropsReplacement = true
    await b.sync.turnOn()
    #expect(b.sync.isOn && b.sync.status == .problem(.offline))
    await a.meet()
    #expect(cloud.current == before && a.ids.contains("home"))
    await b.relaunch()
    await b.sync.settle()
    #expect(cloud.current == before)
    b.transport.dropsReplacement = false
    await b.meet()
    #expect(b.questions == 1 && Set(cloud.current.keys) == ["q", "mine", "own", "settings"])
    await meet()
    #expect(a.ids.isSuperset(of: ["mine", "own"]) && b.sync.status == .upToDate)
  }

  /// The user chose to replace the sidebar they were asked about, and no other.
  @Test func anotherSidebarIsntReplacedWithoutAsking() async {
    await a.sync.turnOn()
    b.answer = .replaceCloud
    b.transport.dropsReplacement = true
    await b.sync.turnOn()
    b.transport.dropsReplacement = false
    await a.sync.deleteFromCloud()
    await a.sync.turnOn()
    await b.meet()
    #expect(!b.sync.isOn && b.sync.notice == .replacedElsewhere && cloud.current["home"] != nil)
  }

  /// Turning it off ends an upload under way, which would turn it on again.
  @Test func turningItOffDuringAnUploadKeepsItOff() async {
    a.transport.whileReplacing = { [a] in a.sync.turnOff() }
    await a.sync.turnOn()
    await a.meet()
    #expect(!a.sync.isOn && a.sync.status == .off && !a.transport.isRunning && !a.host.keepsSidebarRemovals)
    #expect(!a.defaults.bool(forKey: SyncController.preferenceKey))
  }

  /// A Space can't come without its profile, and what is here mustn't go for it.
  @Test func withoutAProfileICloudsIsntUsed() async {
    a.host.sidebar["c"] = ["id": "c", "kind": "profile", "name": "Client", "directory": "Profile 1"]
    a.edit("work", "profile", "c")
    await a.sync.turnOn()
    b.answer = .useCloud
    b.host.canCreateProfiles = false
    await b.sync.turnOn()
    #expect(!b.sync.isOn && b.sync.notice == .problem(.failed) && b.ids.isSuperset(of: ["mine", "own"]))
    b.host.canCreateProfiles = true
    await b.sync.turnOn()
    #expect(b.sync.isOn && b.text("work", "profile") == "c" && b.text("c") == "Client")
  }

  @Test func cancellingChangesNothing() async {
    await a.sync.turnOn()
    await b.sync.turnOn()
    #expect(!b.sync.isOn && b.sync.status == .off && b.sync.notice == nil)
    #expect(b.ids == ["q", "mine", "own"])
    #expect(!b.host.keepsSidebarRemovals)
  }

  /// "No room for the backup".
  @Test func withoutABackupICloudsIsntUsed() async {
    await a.sync.turnOn()
    b.answer = .useCloud
    b.host.canBringBackTabs = false
    await b.sync.turnOn()
    #expect(!b.sync.isOn && b.sync.notice == .noBackup)
    #expect(b.ids == ["q", "mine", "own"])
  }

  @Test(arguments: [SyncProblem.signedOut, .offline, .restricted])
  func whatICloudCantDoIsSaid(_ problem: SyncProblem) async {
    a.transport.problem = problem
    await a.sync.turnOn()
    #expect(!a.sync.isOn && a.sync.notice == .problem(problem))
  }

  /// "A format too new".
  @Test func aNewerFormatAsksForAnUpdate() async {
    cloud.index = SyncIndex(zone: "z", version: SidebarRecord.version + 1)
    await a.sync.turnOn()
    #expect(a.sync.notice == .problem(.needsUpdate) && a.questions == 0)
    #expect(cloud.index?.zone == "z")
  }

  // MARK: Changes

  @Test func whatOneMacDoesTheOtherShows() async {
    await connect()
    a.edit("mail", "folder", "trip")
    a.edit("mail", "name", "Post")
    a.edit("home", "order", "a2")
    a.edit("p", "name", "Private")
    a.host.put(tab("fresh", space: "work", order: "a0"))
    a.host.put(pin("gift", space: "work", order: "a0"))
    await meet()
    #expect(b.text("mail", "folder") == "trip" && b.text("mail") == "Post")
    #expect(b.text("home", "order") == "a2")
    #expect(b.text("p") == "Private")
    #expect(b.ids == a.ids)
    #expect(a.sync.status == .upToDate && b.sync.status == .upToDate)
  }

  /// "Changes arrive by themselves": each minute in front, whatever was so when it
  /// last asked, and every five minutes behind other apps.
  @Test func iCloudIsAskedMoreOftenInFront() async {
    await a.sync.turnOn()
    await a.sync.syncNow()
    a.date += 60
    #expect(a.sync.asks(isActive: true) && !a.sync.asks(isActive: false))
    a.date += 180
    #expect(!a.sync.asks(isActive: false))
    a.date += 59
    #expect(a.sync.asks(isActive: false))
  }

  /// Nothing goes back and forth once both agree.
  @Test func twoMacsThatAgreeSendNothing() async {
    await connect()
    await meet()
    let count = cloud.saves.count
    for _ in 0..<5 { await meet() }
    #expect(cloud.saves.count == count)
  }

  /// "Changes made offline": kept through a relaunch.
  @Test func changesMadeOfflineArriveAfterARelaunch() async {
    await connect()
    a.transport.problem = .offline
    a.host.remove("news")
    a.edit("mail", "name", "Post")
    a.host.remove("star")
    await a.meet()
    #expect(a.sync.status == .problem(.offline))
    a.store.flush()
    a.makeController()
    await a.sync.start()
    a.transport.problem = nil
    await meet()
    #expect(!b.ids.contains("news") && !b.ids.contains("star") && b.text("mail") == "Post")
  }

  /// "Renamed here, moved there" and "Two different tabs".
  @Test func differentChangesBothSurvive() async {
    await connect()
    a.edit("mail", "name", "Post")
    b.edit("mail", "folder", "trip")
    a.host.put(pin("one", space: "home", order: "a5"))
    b.host.put(pin("two", space: "home", order: "a5"))
    await meet()
    for mac in [a, b] {
      #expect(mac.text("mail") == "Post" && mac.text("mail", "folder") == "trip")
      #expect(mac.ids.isSuperset(of: ["one", "two"]))
    }
  }

  /// "Renamed twice": the one that reached iCloud last.
  @Test func theLastChangeToReachICloudWins() async {
    await connect()
    a.edit("mail", "name", "From A")
    b.edit("mail", "name", "From B")
    await meet()
    #expect(a.text("mail") == "From B" && b.text("mail") == "From B")
  }

  /// "Removed and renamed".
  @Test func aRemovedItemStaysRemoved() async {
    await connect()
    a.host.remove("star")
    b.edit("star", "name", "Shine")
    await meet()
    #expect(!a.ids.contains("star") && !b.ids.contains("star"))
    #expect(cloud.current["star"] == nil)
  }

  /// "A lost file".
  @Test func whatIsMissingWithoutARemovalComesBack() async {
    await connect()
    a.host.sidebar["mail"] = nil
    a.host.sidebar["star"] = nil
    await meet()
    #expect(a.ids.isSuperset(of: ["mail", "star"]) && b.ids.isSuperset(of: ["mail", "star"]))
  }

  /// The file with the state is lost, and the Mac is offline at launch.
  @Test func withoutItsStateAMacTakesUpSyncOnceOnline() async {
    await connect()
    a.edit("mail", "name", "Post")
    await a.meet()
    b.store.delete()
    b.transport.problem = .offline
    await b.relaunch()
    #expect(b.sync.isOn && b.sync.status == .problem(.offline) && !b.closesTabs)
    b.transport.problem = nil
    await b.meet()
    #expect(b.text("mail") == "Post" && b.sync.status == .upToDate && b.closesTabs)
    // "A format too new", with nothing to compare it with.
    b.store.delete()
    cloud.index?.version = SidebarRecord.version + 1
    let applied = b.host.appliedChanges.count
    await b.relaunch()
    #expect(b.sync.status == .problem(.needsUpdate) && b.host.appliedChanges.count == applied)
  }

  /// A tab closed while it's first being sent: iCloud takes it after the user has
  /// closed it, and it mustn't come back.
  @Test func aTabClosedAsItIsFirstSentStaysClosed() async {
    await connect()
    a.host.put(tab("brief", space: "home", order: "a3"))
    a.transport.whileSending = { [a] in
      if a.ids.contains("brief") { a.host.remove("brief") }
      a.sync.look()
    }
    await meet()
    await meet()
    #expect(!a.ids.contains("brief") && !b.ids.contains("brief") && cloud.current["brief"] == nil)
  }

  /// What comes in parts: an item before its folder, and half of a swap.
  @Test func whatComesInPartsEndsInItsPlace() {
    var state = SyncState()
    let space = SidebarRecord(id: "s", kind: .space, fields: ["profile": .string("p"), "order": .string("a0")])
    let pin = SidebarRecord(
      id: "x", kind: .pin, fields: ["space": .string("s"), "folder": .string("f"), "order": .string("a0")])
    for record in [SidebarRecord(id: "p", kind: .profile), space, pin] { state.receive(record, tag: nil) }
    #expect(!state.change(isComplete: false).put.contains { $0.id == "x" })
    // The other Mac sends the folder later: until then, the pin is at the top.
    #expect(state.change(isComplete: true).put.contains { $0.id == "x" })
    var placed = pin
    placed["folder"] = nil
    state.applied(
      put: ["p", "s", "x"], removed: [], result: .init(), snapshot: SidebarSnapshot(records: ["x": placed]))
    state.receive(SidebarRecord(id: "f", kind: .folder, fields: ["space": .string("s")]), tag: nil)
    state.placeAgain(after: ["f"])
    #expect(state.change(isComplete: false).put.map(\.id) == ["f", "x"])

    let pane = { (id: String, number: Double) in
      SidebarRecord(id: id, kind: .pin, fields: ["split": .string("two"), "pane": .number(number)])
    }
    for record in [SidebarRecord(id: "two", kind: .split, fields: ["space": .string("s")]), pane("l", 0), pane("r", 1)] {
      state.receive(record, tag: nil)
    }
    #expect(Set(state.change(isComplete: false).put.map(\.id)).isSuperset(of: ["two", "l", "r"]))
    state.receive(pane("l", 1), tag: nil)
    // A fetch may end between the two.
    state.finishReceiving()
    #expect(Set(state.change(isComplete: true).put.map(\.id)).isDisjoint(with: ["two", "l", "r"]))
    state.receive(pane("r", 0), tag: nil)
    state.finishReceiving()
    #expect(Set(state.change(isComplete: true).put.map(\.id)).isSuperset(of: ["two", "l", "r"]))
    #expect(!state.hasUnsent)

    // One that stays in parts is repaired, and sent: two in one pane, then one alone.
    state.receive(pane("l", 0), tag: nil)
    for _ in 0..<SyncState.partsLimit { state.finishReceiving() }
    #expect(state.items["l"]?.target?["pane"] == .number(0) && state.items["r"]?.target?["pane"] == .number(1))
    #expect(state.unsaved == ["r"])
    state.receiveRemoval(of: "r")
    for _ in 0..<SyncState.partsLimit { state.finishReceiving() }
    #expect(state.items["l"]?.target?["split"] == nil && state.items["l"]?.target?.space == "s")
    #expect(state.unremoved == ["two"] && state.change(isComplete: true).remove.contains("two"))
  }

  /// A tab that waits for its profile's window still gets its page's icon.
  @Test func anItemThatWaitsKeepsItsIcon() async {
    await connect()
    a.host.put(tab("fresh", space: "work", order: "a0"))
    a.host.pageIcons["fresh"] = Data("png".utf8)
    b.host.itemsThatWait = ["fresh"]
    await meet()
    #expect(!b.ids.contains("fresh"))
    b.host.itemsThatWait = []
    await b.meet()
    #expect(b.ids.contains("fresh") && b.host.pageIcons["fresh"] == Data("png".utf8))
  }

  /// Tabs that haven't come back since the launch aren't missing.
  @Test func unreadTabsAreLeftAlone() async {
    await connect()
    a.host.unreadSpaces = ["home"]
    a.host.sidebar["news"] = nil
    let applied = a.host.appliedChanges.count
    await meet()
    #expect(a.host.appliedChanges.count == applied && b.ids.contains("news"))
  }

  // MARK: Tabs in use

  /// "Reading the page".
  @Test func aTabInUseStaysUntilItIsLeft() async {
    await connect()
    b.host.itemsInUse = ["news"]
    a.host.remove("news")
    await meet()
    #expect(b.ids.contains("news") && !a.ids.contains("news"))
    // Looked at less and less often while nothing changes, and soon after a change.
    for _ in 0..<5 { b.sync.look() }
    #expect(b.sync.leavingDelay == SyncController.leavingDelays.upperBound)
    b.edit("news", "title", "Another title")
    b.sync.sidebarRecordsDidChange()
    #expect(b.sync.leavingDelay == SyncController.leavingDelays.lowerBound)
    await meet()
    #expect(!a.ids.contains("news"))
    b.host.itemsInUse = []
    await meet()
    #expect(!b.ids.contains("news"))
  }

  /// "Pinning it meanwhile".
  @Test func changingATabInUseKeepsItEverywhere() async {
    await connect()
    b.host.itemsInUse = ["news"]
    a.host.remove("news")
    await meet()
    b.host.put(pin("news", space: "home", order: "a7"))
    await meet()
    b.host.itemsInUse = []
    await meet()
    #expect(b.text("news", "kind") == "pin" && a.text("news", "kind") == "pin")
  }

  // MARK: Addresses and titles

  /// "A tab loaded here": its page stays, and its address isn't sent back.
  @Test func aLoadedPageKeepsItsAddress() async {
    await connect()
    b.host.loadedItems = ["news"]
    a.edit("news", "url", "https://news.example/story")
    await meet()
    let count = cloud.saves.count
    for _ in 0..<3 { await meet() }
    #expect(b.text("news", "url") == "https://news.example/")
    #expect(cloud.current["news"]?["url"]?.string == "https://news.example/story")
    #expect(cloud.saves.count == count)
  }

  /// "A title that counts", and an address that keeps changing.
  @Test func aPageThatChangesByItselfIsntSentEachTime() async {
    await connect()
    await meet()
    // The title a page has set once its address has settled is sent, once.
    a.edit("news", "title", "News today")
    a.edit("mail", "title", "Inbox")
    await a.meet()
    #expect(cloud.current["news"]?["title"]?.string == "News today" && cloud.current["mail"]?["title"]?.string == "Inbox")
    let count = cloud.saves.count
    for number in 1...20 {
      a.edit("news", "title", "(\(number)) News")
      a.edit("mail", "title", "(\(number)) Mail")
      a.date += 1
      a.sync.look()
      await a.sync.syncNow()
    }
    #expect(cloud.saves.count == count)
    for number in 1...120 {
      a.edit("news", "url", "https://news.example/#\(number)")
      a.date += 1
      await a.sync.syncNow()
    }
    #expect(cloud.saves.count == count)
  }

  // MARK: Spaces

  /// "A tab added offline".
  @Test func whatIsPutInADeletedSpaceGoesToTheFirst() async {
    await connect()
    b.host.put(pin("gift", space: "work", order: "a0"))
    a.host.remove("work")
    await meet()
    #expect(!a.ids.contains("work") && !b.ids.contains("work"))
    #expect(a.text("gift", "space") == "home" && b.text("gift", "space") == "home")
  }

  /// "Two Spaces deleted at once".
  @Test func twoMacsNeverEndWithoutASpace() async {
    await connect()
    a.host.remove("home")
    b.host.remove("work")
    for id in ["trip", "mail", "news"] { a.host.remove(id) }
    await meet()
    await meet()
    #expect(a.ids.intersection(["home", "work"]) == ["home"])
    #expect(b.ids.intersection(["home", "work"]) == ["home"])
  }

  // MARK: What stays here

  @Test func aFileStaysOnItsMac() async {
    await connect()
    var file = pin("file", space: "home", order: "a8")
    file["url"] = "file:///Users/me/a.pdf"
    file["stays"] = true
    a.host.put(file)
    a.edit("news", "url", "file:///Users/me/b.pdf")
    a.edit("news", "stays", true)
    a.edit("news", "name", "Notes")
    await meet()
    #expect(!b.ids.contains("file") && a.ids.contains("file"))
    #expect(b.text("news", "url") == "https://news.example/" && b.text("news") == "Notes")
  }

  /// "Removing a profile stays on its Mac".
  @Test func aRemovedProfileKeepsItsDataElsewhere() async {
    a.host.sidebar["c"] = ["id": "c", "kind": "profile", "name": "Client", "directory": "Profile 1"]
    a.host.sidebar["fav"] = [
      "id": "fav", "kind": "pin", "profile": "c", "order": "a0", "url": "https://fav.example/", "title": "",
    ]
    b.host.sidebar["d"] = ["id": "d", "kind": "profile", "name": "Client", "directory": "Profile 4"]
    await connect()
    #expect(b.text("c", "directory") == "Profile 4" && b.ids.contains("fav"))
    a.host.remove("fav")
    a.host.remove("c")
    await meet()
    #expect(b.ids.contains("c") && !b.ids.contains("fav"))
  }

  // MARK: Settings

  @Test func theAutomaticClosingTimeSyncs() async {
    await connect()
    a.defaults.set(0, forKey: TabAutoClosePreference.key)
    await meet()
    #expect(TabAutoClosePreference.hours(in: b.defaults) == 0)
  }

  /// `tab-auto-close`, "Nothing closes before iCloud is heard".
  @Test func idleTabsWaitForICloud() async {
    await connect()
    await a.meet()
    #expect(a.closesTabs)
    // With nothing that looks at the time meanwhile, as after the Mac slept.
    a.date += 2 * 3600
    #expect(!a.closesTabs)
    a.transport.problem = .offline
    await a.meet()
    #expect(!a.closesTabs)
    a.transport.problem = nil
    await a.meet()
    #expect(a.closesTabs)
    // From the launch on, before anything is read.
    a.host.closesSyncedTabsUntil = nil
    a.makeController()
    #expect(!a.closesTabs)
  }

  // MARK: Turning it off

  @Test func turningItOffLeavesEverything() async {
    await connect()
    let before = cloud.current
    b.sync.turnOff()
    b.host.remove("news")
    await meet()
    #expect(a.ids.contains("news") && cloud.current == before && !b.ids.contains("news"))
    #expect(!b.host.keepsSidebarRemovals && b.closesTabs)
    await b.sync.turnOn()
    #expect(b.questions == 2)
  }

  /// "Deleting" and "The other Mac".
  @Test func deletingFromICloudTurnsEveryMacOff() async {
    await connect()
    a.transport.problem = .offline
    await a.sync.deleteFromCloud()
    #expect(a.sync.isOn && a.sync.status == .problem(.offline) && !cloud.current.isEmpty)
    a.transport.problem = nil
    let (mine, theirs) = (a.ids, b.ids)
    await a.sync.deleteFromCloud()
    await b.meet()
    #expect(!a.sync.isOn && !b.sync.isOn && cloud.zones.isEmpty)
    #expect(b.sync.notice == .deletedElsewhere && a.sync.notice == nil)
    #expect(a.ids == mine && b.ids == theirs)
  }

  /// "Another account" and "The same account".
  @Test func anotherAccountTurnsItOff() async {
    await a.sync.turnOn()
    a.sync.accountDidChange()
    a.transport.problem = .signedOut
    await a.meet()
    #expect(a.sync.isOn && a.sync.status == .problem(.signedOut))
    a.transport.problem = nil
    await a.meet()
    #expect(a.sync.isOn && a.sync.status == .upToDate)
    cloud.account = "another"
    a.store.flush()
    a.makeController()
    await a.sync.start()
    #expect(!a.sync.isOn && a.sync.notice == .accountChanged && a.ids.contains("home"))
  }

  // MARK: Backups

  /// `sidebar-backup`, "Restoring with sync on".
  @Test func aRestoredBackupReachesEveryMac() async throws {
    await connect()
    await a.backups.backUpForToday()
    for id in ["mail", "star"] { a.host.remove(id) }
    await meet()
    #expect(!b.ids.contains("mail"))
    let file = try #require(a.backups.store.summaries().first { $0.reason == .daily }).file
    try await a.backups.restore(file)
    await a.sync.settle()
    await meet()
    #expect(a.ids.isSuperset(of: ["mail", "star"]) && b.ids == a.ids)
    #expect(b.backups.store.latest()?.reason == .beforeSync)
  }

  /// "Offline": restored here at once, and nothing of it is undone by what iCloud
  /// still has, also after a relaunch. A restored sidebar uploads in its own time,
  /// while the engine goes on reporting changes.
  @Test func aBackupRestoredOfflineReachesICloudLater() async throws {
    await connect()
    await a.backups.backUpForToday()
    a.host.put(tab("later", space: "home", order: "a5"))
    a.host.remove("mail")
    await meet()
    #expect(b.ids.contains("later") && !b.ids.contains("mail"))
    a.transport.problem = .offline
    let file = try #require(a.backups.store.summaries().first { $0.reason == .daily }).file
    try await a.backups.restore(file)
    a.sync.look()
    await a.meet()
    #expect(a.ids.contains("mail") && !a.ids.contains("later") && a.sync.status == .problem(.offline))
    a.store.flush()
    a.makeController()
    await a.sync.start()
    a.sync.look()
    await a.meet()
    #expect(!a.ids.contains("later"))
    a.transport.problem = nil
    await meet()
    #expect(a.sync.isOn && a.ids.contains("mail") && !a.ids.contains("later"))
    #expect(b.ids == a.ids && a.sync.status == .upToDate)
  }

  /// A restored sidebar never goes to another account than the one it was for.
  @Test func aPendingRestoreIsntSentToAnotherAccount() async throws {
    await connect()
    await a.backups.backUpForToday()
    a.transport.problem = .offline
    try await a.backups.restore(try #require(a.backups.store.summaries().first { $0.reason == .daily }).file)
    await a.sync.settle()
    a.transport.problem = nil
    cloud.account = "another"
    let index = cloud.index
    await a.relaunch()
    await a.sync.settle()
    #expect(!a.sync.isOn && a.sync.notice == .accountChanged && cloud.index == index)
  }

  /// Nothing of a backup that comes back in part is sent, and this Mac has the
  /// sidebar again that the others have: after a failure, and after a quit.
  @Test func aRestoreInPartChangesNothingElsewhere() async throws {
    await connect()
    await a.backups.backUpForToday()
    a.host.put(tab("later", space: "home", order: "a5"))
    a.host.remove("mail")
    a.edit("home", "name", "House")
    await meet()
    let (index, before) = (cloud.index, cloud.current)
    a.host.itemsThatWait = ["mail"]
    let file = try #require(a.backups.store.summaries().first { $0.reason == .daily }).file
    await #expect(throws: SidebarBackups.RestoreError.incomplete) { try await self.a.backups.restore(file) }
    await a.sync.settle()
    a.host.itemsThatWait = []
    await meet()
    #expect(cloud.index == index && cloud.current == before && a.sync.status == .upToDate)
    #expect(a.ids.contains("later") && !a.ids.contains("mail") && a.text("home") == "House")

    try await a.backups.willRestore?()
    // Written already, not on its way: Clair may quit at the next step.
    let written = try JSONDecoder().decode(SyncState.self, from: Data(contentsOf: a.store.file))
    #expect(written.isHalfRestored)
    a.host.sidebar["later"] = nil
    a.host.put(pin("mail", space: "home", order: "a1"))
    await a.relaunch()
    await a.sync.settle()
    await meet()
    #expect(cloud.index == index && cloud.current == before)
    #expect(a.ids.contains("later") && !a.ids.contains("mail"))
  }

  /// Without that on the disk, a quit halfway would send the half: nothing is
  /// restored then, and sync goes on.
  @Test func aRestoreThatCantBeNotedDoesntStart() async throws {
    await connect()
    await a.backups.backUpForToday()
    let file = try #require(a.backups.store.summaries().first { $0.reason == .daily }).file
    a.edit("home", "name", "House")
    a.store.flush()
    let applied = a.host.appliedChanges.count
    try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: a.folder.path)
    await #expect(throws: SidebarBackups.RestoreError.noBackup) { try await self.a.backups.restore(file) }
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: a.folder.path)
    #expect(a.host.appliedChanges.count == applied)
    await meet()
    #expect(a.text("home") == "House" && b.text("home") == "House" && a.sync.status == .upToDate)
  }

  /// Turning it off while a profile is being made leaves this Mac's profiles as
  /// they are.
  @Test func turningItOffWhileAProfileIsMadeChangesNoOther() async {
    a.host.sidebar["c"] = ["id": "c", "kind": "profile", "name": "Client", "directory": "Profile 1"]
    a.edit("work", "profile", "c")
    await a.sync.turnOn()
    b.answer = .useCloud
    b.host.createsProfilesAtOnce = false
    let turningOn = Task { await b.sync.turnOn() }
    while !b.host.commands.contains("createProfile Client") { await Task.yield() }
    b.sync.turnOff()
    b.host.finishCreatingProfiles()
    await turningOn.value
    #expect(!b.sync.isOn && b.ids.isSuperset(of: ["mine", "own"]) && !b.ids.contains("c"))
  }

  /// A replacement under way keeps its zone while another one's cleanup runs, as
  /// after turning sync off and on again at once.
  @Test func cleaningUpLeavesZonesInUse() {
    let unused = CloudKitTransport.unused(["old", "first", "second"], current: "first", staging: ["second"])
    #expect(unused == ["old"])
  }

  /// "Another Mac replaced it", with no room for the backup: the card says so
  /// while sync is on.
  @Test func aReplacementWithoutABackupWaitsAndSaysSo() async {
    await connect()
    b.sync.turnOff()
    b.answer = .replaceCloud
    b.host.put(tab("extra", space: "home", order: "a9"))
    await b.sync.turnOn()
    a.host.canBringBackTabs = false
    await a.meet()
    #expect(a.sync.isOn && !a.ids.contains("extra"))
    #expect(
      SyncCard.statusText(a.sync.status, notice: a.sync.notice, isSupported: true)
        == SyncCard.statusText(.off, notice: .noBackup, isSupported: true))
    a.host.canBringBackTabs = true
    await a.meet()
    #expect(a.ids.contains("extra") && a.sync.notice == nil)
  }

  /// `data-reset`, "A reset leaves iCloud's sidebar".
  @Test func aResetSpeaksOfICloudOnlyWhileSyncing() {
    #expect(DataResetDialog.page().message?.contains("iCloud") == false)
    #expect(DataResetDialog.page(isSyncing: true).message?.contains("iCloud") == true)
  }

  @Test func aCopyThatCantUseICloudSaysSo() async {
    let sync = SyncController(
      host: a.host, transport: a.transport, backups: a.backups, isSupported: false, defaults: a.defaults,
      store: a.store)
    await sync.turnOn()
    #expect(!sync.isOn && sync.notice == .problem(.unsupported))
  }

  // MARK: The card

  /// `settings-window`, "Sync with iCloud card": each state has words of its own.
  @Test func everyStateHasItsText() {
    let text = { SyncCard.statusText($0, notice: $1, isSupported: true) }
    #expect(text(.off, nil) == nil)
    #expect(text(.upToDate, nil) == "Up to date")
    #expect(SyncCard.statusText(.off, notice: nil, isSupported: false) == "This copy of Clair can't use iCloud.")
    let problems: [SyncProblem] = [.signedOut, .restricted, .offline, .storageFull, .needsUpdate, .failed]
    let notices: [SyncController.Notice] = [.accountChanged, .deletedElsewhere, .replacedElsewhere, .noBackup]
    let texts = problems.map { text(.problem($0), nil) } + notices.map { text(.off, $0) }
    #expect(Set(texts.compactMap { $0 }).count == problems.count + notices.count)
    // Nothing tries again by itself while sync is off.
    #expect(text(.off, .problem(.failed)) != text(.problem(.failed), nil))
  }

  /// `icloud-sync`: Esc cancels, Return uses iCloud's, and only a click replaces
  /// it or deletes it.
  @Test func theDialogsKeys() {
    let choose = SyncDialogs.choosePage { _, _ in }
    #expect(choose.buttons.map(\.role) == [.cancel, .default])
    #expect(choose.leadingButton?.title == "Replace with This Mac's")
    #expect(choose.leadingButton?.shortcut(isLeading: true) == nil)
    #expect(SyncDialogs.deletePage().buttons.map(\.role) == [.cancel, .destructiveClickOnly])
  }
}
