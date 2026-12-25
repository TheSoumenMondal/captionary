import CaptionaryCore
import SwiftUI

enum Intent: Equatable {
  case automatic(UUID)
  case review, index, preview
}
struct Job { let shot: Shot, intent: Intent }
extension Model {
  func save(_ s: Shot) {
    do {
      guard let db else { throw CocoaError(.fileWriteUnknown) }
      try db.save(s)
      if let i = shots.firstIndex(where: { $0.id == s.id }) {
        shots[i] = s
      } else {
        shots.insert(s, at: 0)
      }
      search()
    } catch { self.error = error.localizedDescription }
  }
  func search() {
    do {
      let matches = try db?.search(query) ?? []
      rank = matches.map { $0.0 }
      hits = Dictionary(uniqueKeysWithValues: matches)
    } catch { self.error = error.localizedDescription }
  }
  func watch(_ f: Folder, launch: Bool = false, fresh: Bool = false) {
    guard let root = access[f.id]?.url else { return }
    watchers[f.id] = Watcher(root) { [weak self] in Task { @MainActor in self?.scan(f.id) } }
    if watchers[f.id] == nil { error = "Folder monitoring could not start." }
    scan(f.id, launch: launch, fresh: fresh)
  }
  // The closest watched ancestor owns the capture, even if switched off.
  func owner(of url: URL) -> UUID? {
    let directory = url.deletingLastPathComponent().path
    return watched.filter {
      directory == $0.path || ($0.recursive && directory.hasPrefix($0.path + "/"))
    }
    .max { $0.path.count < $1.path.count }?.id
  }
  func scan(_ id: UUID, launch: Bool = false, fresh: Bool = false) {
    guard let i = folders.firstIndex(where: { $0.id == id }), let root = access[id]?.url else {
      return
    }
    let f = folders[i]
    let files = Disk.images(root, recursive: f.recursive)
    for var s in shots where s.status != "Trashed" {
      if let url = files[s.id] {
        if s.url.path != url.path || s.status == "Missing" {
          s.url = url
          if s.status == "Missing" {
            s.status = s.previousStatus ?? "Imported"
            s.previousStatus = nil
          }
          save(s)
        }
      } else if s.folder == root.path || (f.recursive && s.folder.hasPrefix(root.path + "/")) {
        if Disk.id(s.url) != s.id && s.status != "Missing" {
          s.previousStatus = s.status
          s.status = "Missing"
          save(s)
        }
      }
    }
    guard f.watched else { return }
    let captures = files.filter { Disk.capture($0.value) }
    let known = Set(shots.map(\.id))
    for (key, url) in captures
    where !fresh && !f.paused && owner(of: url) == id && !known.contains(key)
      && !f.baseline.contains(key) && !Disk.marked(url)
    {
      let s = Shot(url, id: key)
      save(s)
      enqueue(s, launch ? .review : .automatic(id))
    }
    folders[i].baseline = Set(captures.keys)
    persist()
    if launch {
      for s in shots where s.status == "Pending" && files[s.id] != nil { enqueue(s, .review) }
    }
  }
  func busy(_ id: String) -> Bool { active?.shot.id == id || jobs.contains { $0.shot.id == id } }
  func enqueue(_ s: Shot, _ intent: Intent) {
    guard active?.shot.id != s.id, !jobs.contains(where: { $0.shot.id == s.id }) else { return }
    if active == nil && jobs.isEmpty {
      done = 0
      failed = 0
      total = 0
    }
    jobs.append(Job(shot: s, intent: intent))
    total += 1
    drain()
  }
  func allowed(_ j: Job) -> Bool {
    if paused { return false }
    if case .automatic(let id) = j.intent {
      return folders.contains { $0.id == id && !$0.paused } && access[id] != nil
    }
    return true
  }
  func drain() {
    guard active == nil, let i = jobs.firstIndex(where: allowed) else { return }
    let j = jobs.remove(at: i)
    active = j
    stage = .reading
    worker = Task {
      let start = ContinuousClock.now
      var s = await pipeline.run(j.shot, contentTitles: j.intent == .preview || contentTitles) {
        [weak self] stage in
        await self?.update(stage)
      }
      guard !Task.isCancelled else { return }
      if !allowed(j) {
        jobs.insert(j, at: 0)
        active = nil
        drain()
        return
      }
      s.source = Disk.source(s.url)
      guard let current = shots.first(where: { $0.id == s.id }), current.status != "Trashed" else {
        done += 1
        active = nil
        drain()
        return
      }
      s.url = current.url
      if s.status == "Failed" { failed += 1 }
      let title = style.name(s.suggestion, at: s.seen)

      switch j.intent {
      case .automatic where s.reason.isEmpty:
        stage = .renaming
        await Task.yield()
        guard !Task.isCancelled else { return }
        if !allowed(j) {
          jobs.insert(j, at: 0)
          active = nil
          drain()
          return
        }
        if case .automatic(let id) = j.intent, owner(of: s.url) == id {
          if !rename(&s, title) { failed += 1 }
        } else {
          s.status = "Review"
          s.reason = "Folder settings changed. Confirm the name."
        }
      case .preview:
        if s.reason.isEmpty {
          s.status = j.shot.status == "Pending" ? "Imported" : j.shot.status
        } else if s.status != "Failed" {
          s.status = "Review"
        }
        proposals.append(s)
        if s.reason.isEmpty { checked.insert(s.id) }
      case .index:
        if s.reason.isEmpty {
          s.status = s.renamed == nil ? "Indexed" : j.shot.status
        } else if s.status != "Failed" {
          s.status = "Review"
        }
      default:
        if s.status != "Failed" { s.status = "Review" }
        if s.reason.isEmpty { s.reason = "Confirm this suggestion before renaming." }
      }
      let duration = start.duration(to: .now).components
      s.elapsed = Double(duration.seconds) + Double(duration.attoseconds) / 1e18
      save(s)
      done += 1
      active = nil
      worker = nil
      if jobs.isEmpty { announce() }
      if !proposals.isEmpty && !jobs.contains(where: { $0.intent == .preview }) { showBatch = true }
      drain()
    }
  }
  func update(_ value: Stage) { stage = value }
  func cancel() {
    worker?.cancel()
    worker = nil
    let pending = jobs + [active].compactMap { $0 }
    jobs = []
    active = nil
    proposals = []
    checked = []
    showBatch = false
    for j in pending where j.shot.status == "Pending" {
      var s = j.shot
      s.status = "Review"
      s.reason = "Processing cancelled."
      save(s)
    }
  }
  @discardableResult func rename(_ s: inout Shot, _ name: String, undo: Bool = false) -> Bool {
    do {
      guard db != nil else { throw CocoaError(.fileWriteUnknown) }
      s.url = try Disk.move(s.url, id: s.id, stem: name, limit: undo ? 255 : style.limit)
      Disk.mark(s.url)
      s.status = undo ? "Undone" : "Renamed"
      s.reason = ""
      if !undo { s.renamed = Date() }
      return true
    } catch {
      s.reason = "Rename failed. Check access and file location."
      s.status = "Failed"
      return false
    }
  }
}
