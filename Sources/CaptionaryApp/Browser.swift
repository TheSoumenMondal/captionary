import CaptionaryCore
import QuickLook
import SwiftUI

extension Model {
  func previewReplacements(_ items: [Shot]) {
    guard !preparingNames, proposals.isEmpty else { return }
    preparingNames = true
    Task {
      defer { preparingNames = false }
      let names = await Task.detached(priority: .userInitiated) {
        items.compactMap(CaptureTitle.replacement)
      }.value
      guard proposals.isEmpty, !jobs.contains(where: { $0.intent == .preview }),
        active?.intent != .preview
      else { return }
      proposals = names.filter { item in
        shots.contains { $0.id == item.id && $0.url == item.url && CaptureTitle.isLegacy($0) }
      }
      guard !proposals.isEmpty else {
        error = "Check folder access to preview replacement names."
        return
      }
      checked = Set(proposals.map(\.id))
      showBatch = true
    }
  }
  var renamed: [Shot] {
    shots.filter { $0.renamed != nil }.sorted {
      ($0.renamed ?? .distantPast) > ($1.renamed ?? .distantPast)
    }
  }
  var review: [Shot] { shots.filter { ["Review", "Failed"].contains($0.status) } }
  func apply(_ items: [Shot], undo: Bool = false) {
    for item in items {
      guard !busy(item.id), var s = shots.first(where: { $0.id == item.id }) else { continue }
      let name = undo ? (s.original as NSString).deletingPathExtension : item.suggestion
      guard undo || (!name.isEmpty && !Privacy.risky(name)) else {
        error = "Choose a non-sensitive name."
        continue
      }
      rename(&s, undo ? name : style.name(name, at: s.seen), undo: undo)
      save(s)
    }
  }
  func trash() {
    for var s in deleting where !busy(s.id) {
      do {
        guard Disk.id(s.url) == s.id else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.trashItem(at: s.url, resultingItemURL: nil)
        s.status = "Trashed"
        shots.removeAll { $0.id == s.id }
        try db?.remove(s.id)
        selected.remove(s.id)
      } catch { self.error = error.localizedDescription }
    }
    deleting = []
    selected = []
  }
}
struct Overview: View {
  @Bindable var m: Model
  var body: some View {
    let pending = [m.active?.shot].compactMap { $0 } + m.jobs.map(\.shot)
    let ids = Set(pending.map(\.id))
    let folder = m.currentFolder
    let available = m.shots.filter {
      !ids.contains($0.id) && !["Trashed", "Missing"].contains($0.status)
    }
    let recent = available.filter { s in folder == nil || m.owner(of: s.url) == folder?.id }
    let running = pending.filter { s in folder == nil || m.owner(of: s.url) == folder?.id }
    VStack(alignment: .leading, spacing: 18) {
      Folders(m: m)
      Browser(
        m: m, items: running + m.order.arrange(recent),
        title: folder.map(m.folderLabel) ?? "Recent captures")
    }.padding(.horizontal, 22).padding(.top, 16).padding(.bottom, 8)
  }
}
private struct ImageProgressRing: View {
  let stage: Stage
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Circle()
      .stroke(.secondary.opacity(0.25), lineWidth: 2.5)
      .overlay {
        Circle()
          .trim(from: 0, to: stage.progress)
          .stroke(.blue, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
          .rotationEffect(.degrees(-90))
          .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: stage)
      }
      .frame(width: 14, height: 14)
      .padding(2)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(stage.rawValue)
      .accessibilityValue(stage.progress.formatted(.percent))
  }
}

struct ItemStatus: View {
  var statusIcon: String {
    switch s.status {
    case "Renamed": "checkmark"
    case "Trashed": "trash"
    case "Failed", "Review", "Missing": "exclamationmark.circle"
    case "Undone": "arrow.uturn.backward"
    default: "photo"
    }
  }
  let m: Model
  let s: Shot
  var body: some View {
    if m.active?.shot.id == s.id {
      ImageProgressRing(stage: m.stage)
    } else if m.busy(s.id) {
      Label("Queued", systemImage: "clock").font(.caption).foregroundStyle(.secondary)
    } else {
      HStack(spacing: 4) {
        Image(systemName: statusIcon).accessibilityHidden(true)
        Text(s.status)
      }.font(.caption.weight(.medium)).lineLimit(1)
        .foregroundStyle(["Review", "Failed"].contains(s.status) ? Color.orange : Color.secondary)
        .padding(.horizontal, 4).padding(.vertical, 2)
    }
  }
}
// Keep image decoding off the main actor. The cache is memory-only and bounded.
private actor Previews {
  static let shared = Previews()
  private let cache = NSCache<NSString, CGImage>()
  init() { cache.totalCostLimit = 48 * 1024 * 1024 }
  func load(_ url: URL, id: String, size: Int) -> CGImage? {
    guard !Task.isCancelled, Disk.id(url) == id else { return nil }
    let modified =
      (try? URL(filePath: url.path).resourceValues(forKeys: [.contentModificationDateKey]))?
      .contentModificationDate?.timeIntervalSince1970 ?? 0
    let key = "\(id)-\(size)-\(modified)" as NSString
    if let image = cache.object(forKey: key) { return image }
    guard let image = thumbnail(url, size: size) else { return nil }
    cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
    return image
  }
}
@propertyWrapper private struct PreviewImage: DynamicProperty {
  private var storage = SwiftUI.State<CGImage?>(initialValue: nil)
  var wrappedValue: CGImage? {
    get { storage.wrappedValue }
    nonmutating set { storage.wrappedValue = newValue }
  }
}
struct Thumbnail: View {
  let s: Shot
  let size: Int
  @PreviewImage private var image: CGImage?
  var body: some View {
    Group {
      if let image {
        Image(decorative: image, scale: 2).resizable().scaledToFit()
      } else {
        Image(systemName: "photo").foregroundStyle(.tertiary)
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(.quaternary.opacity(0.36), in: .rect(cornerRadius: 5))
      .accessibilityLabel(s.url.lastPathComponent)
      .task(id: "\(s.id)-\(s.url.path)-\(s.status)-\(size)") {
        image = nil
        guard s.status != "Missing" && s.status != "Trashed" else { return }
        let result = await Previews.shared.load(s.url, id: s.id, size: size)
        if !Task.isCancelled { image = result }
      }
  }
}
struct Actions: View {
  @Bindable var m: Model
  let items: [Shot]
  var unavailable: Bool { items.contains { ["Trashed", "Missing"].contains($0.status) } }
  var body: some View {
    Group {
      Button("Undo", systemImage: "arrow.uturn.backward") { m.apply(items, undo: true) }
        .disabled(!items.contains { $0.original != $0.url.lastPathComponent } || unavailable).help(
          "Restore original name")
      Button("Suggest Names…", systemImage: "wand.and.stars") {
        m.collect(items.map(\.url))
      }.disabled(unavailable || m.showBatch || m.preparingNames).help(
        "Suggest names from each whole image")
      Button("Rename…", systemImage: "pencil") {
        m.editing = items.map {
          var s = $0
          s.suggestion = s.url.deletingPathExtension().lastPathComponent
          return s
        }
      }.disabled(unavailable).help("Rename…")
      if m.page == .collections {
        Menu("Change Tag", systemImage: "tag") {
          ForEach(categories, id: \.self) { tag in
            Button(tag.capitalized) {
              for var s in items {
                s.tags = [tag]
                m.save(s)
              }
            }
          }
        }.fixedSize()
      }
      if m.page == .history {
        Button("Remove from History", systemImage: "clock.badge.xmark") { m.forget(items) }.help(
          "Remove from history only")
      }
      Button("Delete…", systemImage: "trash", role: .destructive) { m.deleting = items }.disabled(
        unavailable
      ).help(
        "Move to Trash…")
    }.disabled(items.isEmpty || items.contains { m.busy($0.id) })
  }
}
struct Browser: View {
  @Bindable var m: Model
  let items: [Shot]
  let title: String
  var selection: [Shot] { items.filter { m.selected.contains($0.id) } }
  var body: some View {
    VStack(spacing: 10) {
      HStack {
        Text(title).font(.system(.title3, design: .rounded, weight: .semibold)).lineLimit(1)
          .truncationMode(.middle)
        Text(items.count, format: .number).foregroundStyle(.secondary).monospacedDigit().font(
          .callout)
        if m.page == .overview && m.currentFolder != nil {
          Button("Show all", systemImage: "xmark.circle.fill") { m.focusFolder(nil) }.buttonStyle(
            .plain
          ).labelStyle(.iconOnly).help("Show all folders")
        }
        Spacer()
        if !items.isEmpty {
          Button(selection.count == items.count ? "Clear selection" : "Select All") {
            m.selected = selection.count == items.count ? [] : Set(items.map(\.id))
          }
          .controlSize(.small)
          .help(
            selection.count == items.count ? "Clear selection (Escape)" : "Select every item (⌘A)")
        }
        if m.page == .overview && selection.isEmpty {
          let old = m.shots.filter(CaptureTitle.isLegacy)
          if !old.isEmpty {
            Button("Review Names…", systemImage: "text.cursor") { m.previewReplacements(old) }
              .controlSize(.small).help("Preview capture names for earlier generic filenames.")
              .disabled(m.preparingNames || m.active != nil || !m.jobs.isEmpty)
          }
        }
        if m.page == .overview || m.page == .collections {
          Menu {
            Picker("Order", selection: $m.order) {
              ForEach(LibraryOrder.allCases, id: \.self) { Text($0.rawValue) }
            }
          } label: {
            Label(m.order.rawValue, systemImage: "arrow.up.arrow.down")
          }
          .fixedSize().menuStyle(.borderlessButton).font(.callout)
        }
        DisplaySwitch(m: m)
      }
      if items.isEmpty {
        LibraryEmpty(m: m)
      } else if m.grid {
        grid
      } else {
        table
      }
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if !selection.isEmpty { SelectionBar(m: m, items: selection) }
    }
    .onChange(of: items.map(\.id)) { _, visible in m.selected.formIntersection(visible) }
    .onKeyPress(.escape) {
      guard !selection.isEmpty else { return .ignored }
      m.selected = []
      return .handled
    }
    .onKeyPress(phases: .down) { key in
      let hasCommand = key.modifiers.contains(.command)
      let hasControl = key.modifiers.contains(.control)
      if key.characters.lowercased() == "a", hasCommand || hasControl {
        m.selected = Set(items.map(\.id))
        return .handled
      }
      if key.key == .delete {
        guard !selection.isEmpty else { return .ignored }
        m.deleting = selection
        return .handled
      }
      return .ignored
    }
    .quickLookPreview($m.preview, in: items.map(\.url))
    .onKeyPress(.space) {
      if let s = selection.first {
        m.preview = s.url
        return .handled
      }
      return .ignored
    }
  }
  var dates: [Date] { Set(items.map { Calendar.current.startOfDay(for: $0.seen) }).sorted(by: >) }
  func group(_ date: Date) -> [Shot] {
    items.filter { Calendar.current.isDate($0.seen, inSameDayAs: date) }
  }
  var grid: some View {
    GeometryReader { geo in
      ScrollViewReader { reader in
        ScrollView {
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 144), spacing: 12)], spacing: 14) {
            if m.page == .history {
              ForEach(dates, id: \.self) { date in
                Section(date.formatted(date: .long, time: .omitted)) {
                  ForEach(group(date)) { s in card(s).id(s.id) }
                }
              }
            } else {
              ForEach(items) { s in card(s).id(s.id) }
            }
          }.padding(4)
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { key in
          let columns = max(1, Int((geo.size.width + 4) / 156))
          let delta =
            key.key == .leftArrow
            ? -1 : key.key == .rightArrow ? 1 : key.key == .upArrow ? -columns : columns
          let current = items.firstIndex { m.selected.contains($0.id) }
          let next = items[min(items.count - 1, max(0, (current ?? -delta) + delta))]
          m.selected = [next.id]
          reader.scrollTo(next.id)
          return .handled
        }
      }
    }
  }
  func card(_ s: Shot) -> some View {
    let selected = m.selected.contains(s.id)
    let busy = m.busy(s.id)
    return VStack(alignment: .leading, spacing: 5) {
      Thumbnail(s: s, size: 384).padding(5).frame(height: 84).background(.primary.opacity(0.045))
        .clipShape(.rect(cornerRadius: 10))
        .overlay {
          RoundedRectangle(cornerRadius: 10).strokeBorder(
            selected ? Color.accentColor : Color.secondary.opacity(0.18),
            lineWidth: selected ? 2 : 1)
        }
        .overlay(alignment: busy ? .bottomLeading : .bottomTrailing) {
          if busy {
            ItemStatus(m: m, s: s)
              .labelStyle(.iconOnly)
              .frame(width: 24, height: 24)
              .background(.regularMaterial, in: .circle)
              .padding(5)
          } else if ["Review", "Failed", "Trashed", "Missing", "Undone"].contains(s.status) {
            ItemStatus(m: m, s: s).padding(2).background(.regularMaterial, in: .capsule).padding(4)
          }
        }
      HStack(spacing: 4) {
        GridCaption(shot: s)
        Spacer(minLength: 0)
        more(s)
      }.frame(height: 16)
      if m.page == .search, let snippet = m.hits[s.id] { Snippet(value: snippet) }
    }
    .overlay(alignment: .topLeading) {
      if selected {
        Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(
          .white, Color.accentColor
        ).font(.title3).padding(6)
      }
    }
    .accessibilityAddTraits(selected ? .isSelected : [])
    .help(details(s))
    .contentShape(Rectangle())
    .onTapGesture(count: 2) {
      m.selected = [s.id]
      m.preview = s.url
    }
    .onTapGesture {
      if NSEvent.modifierFlags.contains(.command) {
        m.selected.formSymmetricDifference([s.id])
      } else {
        m.selected = [s.id]
      }
    }
    .contextMenu { Actions(m: m, items: m.selected.contains(s.id) ? selection : [s]) }
  }
  func details(_ s: Shot) -> String {
    var lines = [s.url.lastPathComponent, s.folder, s.seen.formatted(), s.status]
    if s.original != s.url.lastPathComponent { lines.insert(s.original, at: 1) }
    if let time = s.elapsed { lines.append(String(format: "%.2f s", time)) }
    return lines.joined(separator: "\n")
  }
  func more(_ s: Shot) -> some View {
    Menu("Actions for " + s.url.lastPathComponent, systemImage: "ellipsis") {
      Button("Quick Look", systemImage: "eye") { m.preview = s.url }
      Actions(m: m, items: m.selected.contains(s.id) ? selection : [s])
    }.labelStyle(.iconOnly).menuIndicator(.hidden).menuStyle(.borderlessButton).fixedSize().frame(
      width: 20, height: 16)
  }
  var table: some View {
    Table(of: Shot.self, selection: $m.selected) {
      TableColumn("") { s in
        Thumbnail(s: s, size: 120).frame(width: 52, height: 32).padding(.vertical, 4)
      }.width(56)
      TableColumn("Name") { s in
        VStack(alignment: .leading, spacing: 1) {
          Text(s.url.lastPathComponent).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
          if m.page == .history && s.original != s.url.lastPathComponent {
            Text(s.original).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(
              .middle)
          }
          Text(s.url.deletingLastPathComponent().lastPathComponent)
            .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(
              s.folder)
          if m.page == .search, let hit = m.hits[s.id] { Snippet(value: hit) }
        }.help(details(s))
      }
      TableColumn("Added") { s in
        VStack(alignment: .leading, spacing: 1) {
          Text(s.seen.formatted(date: .abbreviated, time: .omitted))
          Text(s.seen.formatted(date: .omitted, time: .shortened)).foregroundStyle(.secondary)
        }.font(.callout)
      }.width(min: 96, ideal: 106, max: 132)
      TableColumn("Status") { s in ItemStatus(m: m, s: s) }.width(84)
      TableColumn("") { s in more(s) }.width(24)
    } rows: {
      if m.page == .history {
        ForEach(dates, id: \.self) { date in
          Section(date.formatted(date: .long, time: .omitted)) {
            ForEach(group(date)) { TableRow($0) }
          }
        }
      } else {
        ForEach(items) { TableRow($0) }
      }
    }.scrollContentBackground(.hidden).tableStyle(.inset(alternatesRowBackgrounds: false))
      .contextMenu(forSelectionType: String.self) { ids in
        Actions(m: m, items: items.filter { ids.contains($0.id) })
      } primaryAction: { ids in
        m.preview = items.first { ids.contains($0.id) }?.url
      }
  }
}
struct Editor: View {
  @Bindable var m: Model
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Rename images").font(.title2.bold())
      ScrollView {
        ForEach($m.editing) { $s in
          HStack {
            Text(s.url.lastPathComponent).lineLimit(1)
            Image(systemName: "arrow.right")
            TextField("New name", text: $s.suggestion)
          }
          Text(m.style.name(s.suggestion, at: s.seen) + "." + s.url.pathExtension).foregroundStyle(
            .secondary)
        }
      }.frame(maxHeight: 320)
      HStack {
        Spacer()
        Button("Cancel") { m.editing = [] }.keyboardShortcut(.cancelAction)
        Button("Rename") {
          m.apply(m.editing)
          m.editing = []
        }.keyboardShortcut(.defaultAction).disabled(
          m.editing.contains { $0.suggestion.isEmpty || Privacy.risky($0.suggestion) })
      }
    }.padding(24).frame(width: 580)
  }
}
