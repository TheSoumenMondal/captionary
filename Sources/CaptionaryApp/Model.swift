import CaptionaryCore
import ServiceManagement
import Sparkle
import SwiftUI

@Observable @MainActor final class Model {
  var launch = SMAppService.mainApp.status == .enabled
  var notify = UserDefaults.standard.bool(forKey: "notify")
  var welcome = false
  var confirmClear = false
  var clearIndex = false
  var folderFilter: UUID?
  var order = LibraryOrder.recent
  var preferencesTab = "General"
  var page: Page? = .overview
  var error: String?
  var folders = [Folder]()
  var access = [UUID: Access]()
  var db: Library?
  var shots = [Shot]()
  var watchers = [UUID: Watcher]()
  @ObservationIgnored var reveal: (() -> Void)?
  @ObservationIgnored private var backgroundActivity: NSObjectProtocol?
  @ObservationIgnored lazy var photoService = PhotoService(self)

  func beginBackgroundActivity() {
    guard Bundle.main.bundleIdentifier != "com.soumen.Captionary.Smoke",
      backgroundActivity == nil
    else { return }
    backgroundActivity = ProcessInfo.processInfo.beginActivity(
      options: .userInitiatedAllowingIdleSystemSleep,
      reason: "Monitoring watched folders and auto-renaming screenshots")
  }

  func endBackgroundActivity() {
    if let backgroundActivity {
      ProcessInfo.processInfo.endActivity(backgroundActivity)
      self.backgroundActivity = nil
    }
  }
  var contentTitles = UserDefaults.standard.object(forKey: "contentTitles") as? Bool ?? true {
    didSet { UserDefaults.standard.set(contentTitles, forKey: "contentTitles") }
  }
  var watched: [Folder] { folders.filter(\.watched) }
  func autoBinding(_ f: Folder) -> Binding<Bool> {
    Binding(
      get: { self.folders.first { $0.id == f.id }?.paused == false },
      set: { self.setAutomatic($0, for: f.id) })
  }
  var style =
    (try? JSONDecoder().decode(
      Style.self, from: UserDefaults.standard.data(forKey: "style") ?? Data())) ?? Style()
  { didSet { UserDefaults.standard.set(try? JSONEncoder().encode(style), forKey: "style") } }
  let pipeline = Pipeline()
  var jobs = [Job]()
  var active: Job?
  var worker: Task<Void, Never>?
  var paused = false { didSet { drain() } }
  var total = 0
  var done = 0
  var failed = 0
  @ObservationIgnored lazy var sparkle = SPUUpdater(
    hostBundle: .main, applicationBundle: .main, userDriver: updates, delegate: nil)
  @ObservationIgnored lazy var updates = UpdateDriver(model: self)
  var stage = Stage.reading
  var preparingNames = false
  var proposals = [Shot]()
  var showBatch = false
  var checked = Set<String>()
  var selected = Set<String>()
  var grid = UserDefaults.standard.object(forKey: "grid") as? Bool ?? true {
    didSet { UserDefaults.standard.set(grid, forKey: "grid") }
  }
  var preview: URL?
  var editing = [Shot]()
  var deleting = [Shot]()
  var rank = [String]()
  var drafts = [String: String]()
  var collection = ""
  var showFilters = false
  var filters = Filters()
  var saved =
    (try? JSONDecoder().decode(
      [Filters].self, from: UserDefaults.standard.data(forKey: "saved") ?? Data())) ?? []
  { didSet { UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: "saved") } }
  var hits = [String: String]()
  var query = "" { didSet { search() } }
  init() {
    do {
      if Bundle.main.bundleIdentifier == "com.soumen.Captionary.Smoke" {
        db = try Library(":memory:")
        return
      }
      welcome = !UserDefaults.standard.bool(forKey: "introduced")
      let path = URL.applicationSupportDirectory.appendingPathComponent("Captionary")
      try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
      db = try Library(path.appendingPathComponent("Library.sqlite").path)
      shots = try db?.all() ?? []
      if let data = UserDefaults.standard.data(forKey: "folders") {
        folders = try JSONDecoder().decode([Folder].self, from: data)
        // A disabled global switch in older builds must not silently enable a folder.
        let oldSwitch = UserDefaults.standard.object(forKey: "auto") as? Bool
        for i in folders.indices {
          if oldSwitch == false && folders[i].watched { folders[i].paused = true }
          let id = folders[i].id
          access[id] = try? Access(&folders[i])
        }
        persist()
        UserDefaults.standard.removeObject(forKey: "auto")
        for f in folders { watch(f, launch: true) }
      }
    } catch { self.error = error.localizedDescription }
  }
  func persist() {
    do { UserDefaults.standard.set(try JSONEncoder().encode(folders), forKey: "folders") } catch {
      self.error = error.localizedDescription
    }
  }
  func pick(replace: Folder? = nil) {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.directoryURL = replace.map { URL(filePath: $0.path) }
    guard panel.runModal() == .OK, let url = panel.url else { return }
    grant(url, watched: replace?.watched ?? true, replace: replace)
  }
  func grant(_ url: URL, watched: Bool, replace: Folder? = nil) {
    do {
      var f = try Folder(url, watched: watched)
      if let old = replace ?? folders.first(where: { $0.path == url.path }) {
        guard old.path == url.path else {
          error = "Choose the same folder to restore access."
          return
        }
        f.id = old.id
        f.paused = old.paused
        f.recursive = old.recursive
        f.watched = watched || old.watched
        f.baseline = old.baseline
      }
      let fresh = !folders.contains { $0.id == f.id && $0.watched }
      access[f.id] = try Access(&f)
      folders.removeAll { $0.id == f.id }
      folders.append(f)
      persist()
      watch(f, launch: !fresh, fresh: fresh)
      drain()
    } catch { self.error = error.localizedDescription }
  }
  func setAutomatic(_ on: Bool, for id: UUID) {
    guard let i = folders.firstIndex(where: { $0.id == id && $0.watched }), folders[i].paused == on
    else { return }
    if on { scan(id, fresh: true) }
    folders[i].paused = !on
    persist()
    drain()
  }
  func remove(_ f: Folder) {
    if folderFilter == f.id { folderFilter = nil }
    if active?.intent == .automatic(f.id) || jobs.contains(where: { $0.intent == .automatic(f.id) })
    {
      let keep = jobs.filter { $0.intent != .automatic(f.id) }
      jobs.removeAll { $0.intent != .automatic(f.id) }
      if let running = active, running.intent != .automatic(f.id) {
        for j in jobs {
          var s = j.shot
          s.status = "Review"
          s.reason = "Folder removed."
          save(s)
        }
        total -= jobs.count
        jobs = keep
      } else {
        cancel()
        jobs = keep
        total = jobs.count
        done = 0
        drain()
      }
    }
    folders.removeAll { $0.id == f.id }
    watchers[f.id] = nil
    access[f.id] = nil
    persist()
  }
}
