import CaptionaryCore
import SwiftUI

extension Model {
  func forget(_ items: [Shot]) {
    do {
      for s in items {
        try db?.remove(s.id)
        shots.removeAll { $0.id == s.id }
        selected.remove(s.id)
      }
    } catch { self.error = error.localizedDescription }
  }
  func choose(index: Bool = false) {
    let panel = NSOpenPanel()
    panel.canChooseFiles = !index
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = true
    panel.prompt = index ? "Index" : "Suggest Names"
    if panel.runModal() == .OK { collect(panel.urls, index: index) }
  }
  func collect(_ urls: [URL], index: Bool = false) {
    guard !showBatch, !preparingNames else {
      error = "Finish reviewing the current names first."
      return
    }
    var requested = Set<String>()
    var denied = Set<String>()
    for url in urls {
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      guard
        Disk.formats.contains(url.pathExtension.lowercased())
          || (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
      else { continue }
      let folder = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
      let root = folder ? url : url.deletingLastPathComponent()
      if !access.values.contains(where: {
        root.path == $0.url.path || root.path.hasPrefix($0.url.path + "/")
      }) {
        if !folder {
          if denied.contains(root.path) { continue }
          let panel = NSOpenPanel()
          panel.canChooseFiles = false
          panel.canChooseDirectories = true
          panel.directoryURL = root
          panel.message = "Allow access to \(root.lastPathComponent) to rename files in place."
          guard panel.runModal() == .OK,
            panel.url?.standardizedFileURL.path == root.standardizedFileURL.path
          else {
            denied.insert(root.path)
            error = "Parent folder access is required."
            continue
          }
          grant(panel.url!, watched: false)
        } else {
          grant(root, watched: false)
        }
      }
      guard
        access.values.contains(where: {
          root.path == $0.url.path || root.path.hasPrefix($0.url.path + "/")
        })
      else { continue }
      let images = folder ? Array(Disk.images(root, recursive: true).values) : [url]
      for image in images where Disk.formats.contains(image.pathExtension.lowercased()) {
        guard let id = Disk.id(image), requested.insert(id).inserted else { continue }
        guard !busy(id), !proposals.contains(where: { $0.id == id }) else {
          error = "Some images are already being processed."
          continue
        }
        var s = shots.first { $0.id == id } ?? Shot(image, id: id)
        s.url = image
        if !shots.contains(where: { $0.id == id }) { save(s) }
        enqueue(s, index ? .index : .preview)
      }
    }
    if requested.isEmpty && error == nil {
      error = "Choose PNG, JPEG, HEIC, TIFF, GIF or WebP images."
    }
  }
}
struct Batch: View {
  @Bindable var m: Model
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Review proposed names").font(.system(.title2, design: .rounded, weight: .bold))
      Text("Choose which names to apply. Unchecked files stay as they are.").foregroundStyle(
        .secondary)
      Toggle(
        "Select all",
        isOn: Binding(
          get: { m.checked.count == m.proposals.count },
          set: { m.checked = $0 ? Set(m.proposals.map(\.id)) : [] })
      ).toggleStyle(.checkbox)
      List($m.proposals) { $s in
        HStack {
          Toggle(
            "",
            isOn: Binding(
              get: { m.checked.contains(s.id) },
              set: { if $0 { m.checked.insert(s.id) } else { m.checked.remove(s.id) } })
          ).labelsHidden()
          Thumbnail(s: s, size: 128).frame(width: 48, height: 32)
          VStack(alignment: .leading) {
            Text(s.url.lastPathComponent).lineLimit(1)
            if !s.reason.isEmpty { Text(s.reason).font(.caption).foregroundStyle(.orange) }
          }
          Image(systemName: "arrow.right")
          VStack(alignment: .leading) {
            TextField("Title", text: $s.suggestion).textFieldStyle(.roundedBorder)
            Text(m.style.name(s.suggestion, at: s.seen) + "." + s.url.pathExtension).font(.caption)
          }
        }.padding(.vertical, 4)
      }
      HStack {
        Button("Cancel") { m.showBatch = false }.keyboardShortcut(.cancelAction)
        Spacer()
        let chosen = m.proposals.filter { m.checked.contains($0.id) }
        Button("Rename \(chosen.count)") {
          m.apply(chosen)
          m.showBatch = false
        }.keyboardShortcut(.defaultAction).disabled(
          chosen.isEmpty
            || chosen.contains { Privacy.risky($0.suggestion) || $0.suggestion.isEmpty })
      }
    }.padding(20).frame(width: 720, height: 480)
  }
}

private struct BatchProgressBar: View {
  let m: Model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let completed = Double(m.done) + (m.active == nil ? 0 : m.stage.progress)
    let progress = min(1, completed / Double(max(1, m.total)))
    let percent = "\(Int(progress * 100))%"
    let pauseLabel = m.paused ? "Resume" : "Pause"

    HStack(spacing: 2) {
      Text(percent)
        .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
        .contentTransition(.numericText(value: progress * 100))
        .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: progress)
        .accessibilityLabel(m.paused || m.active == nil ? "On hold" : m.stage.rawValue)
        .accessibilityValue(percent)
      Spacer(minLength: 0)
      Button {
        m.paused.toggle()
      } label: {
        Label(pauseLabel, systemImage: m.paused ? "play.fill" : "pause.fill")
          .frame(width: 28, height: 30).contentShape(.rect)
      }.help(pauseLabel)
      Button {
        m.cancel()
      } label: {
        Label("Cancel", systemImage: "xmark")
          .frame(width: 28, height: 30).contentShape(.rect)
      }.help("Cancel")
    }
    .font(.callout.weight(.semibold)).labelStyle(.iconOnly).buttonStyle(.plain)
    .padding(.leading, 12).padding(.trailing, 5)
    .frame(height: 38)
    .background {
      LinearGradient(
        colors: [
          Color(red: 0.12, green: 0.39, blue: 0.86), Color(red: 0.35, green: 0.78, blue: 1),
        ],
        startPoint: .leading, endPoint: .trailing
      )
      .opacity(0.42)
      .scaleEffect(x: progress, anchor: .leading)
      .animation(reduceMotion ? nil : .smooth(duration: 0.32), value: progress)
    }
    .clipShape(.rect(cornerRadius: 8))
  }
}

struct ProgressPanel: View {
  let m: Model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let processing = m.active != nil || !m.jobs.isEmpty
    VStack(alignment: .leading, spacing: 6) {
      if processing {
        BatchProgressBar(m: m)
      } else {
        HStack(spacing: 9) {
          Image(systemName: m.paused ? "pause.circle.fill" : "checkmark.circle.fill")
            .font(.title2).symbolRenderingMode(.hierarchical).foregroundStyle(.tint)
            .symbolEffect(.bounce, options: .nonRepeating, isActive: !reduceMotion && m.done > 0)
          VStack(alignment: .leading, spacing: 3) {
            Text(m.paused ? "On hold" : "Up to date").fontWeight(.semibold)
            Text(
              "\(m.renamed.count) total · \(m.renamed.filter{Calendar.current.isDateInToday($0.renamed!)}.count) today"
            ).font(.caption).foregroundStyle(.secondary)
          }
        }
        if m.failed > 0 { Text("\(m.failed) failed").foregroundStyle(.orange) }
      }
    }
    .font(.callout).frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, processing ? 0 : 12)
    .padding(.vertical, processing ? 0 : 8)
    .background { Color.clear.glassEffect(.regular, in: .rect(cornerRadius: 8)) }
    .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: processing)
    .padding(.horizontal, 10)
    .padding(.bottom, 8)
  }
}

@MainActor final class PhotoService: NSObject {
  private weak var model: Model?
  init(_ model: Model) { self.model = model }

  @objc func renamePhotos(
    _ board: NSPasteboard, userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString?>
  ) {
    guard let model,
      let urls = board.readObjects(
        forClasses: [NSURL.self],
        options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty
    else {
      error.pointee = "Select image files in Finder."
      return
    }
    guard !model.showBatch, model.editing.isEmpty, model.deleting.isEmpty else {
      error.pointee = "Finish the open dialog in Captionary first."
      return
    }
    model.reveal?()
    model.welcome = false
    Task { @MainActor in model.collect(urls) }
  }
}
