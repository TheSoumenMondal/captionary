import CaptionaryCore
import QuickLook
import SwiftUI

struct Filters: Codable, Identifiable {
  var id = UUID(), query = "", folder = "", source = "", kind = "", tag = "", useDates = false
  var start = Date.now.addingTimeInterval(-30 * 86400), end = Date.now
  var label: String {
    [
      query, folder, source, kind, tag,
      useDates
        ? start.formatted(date: .numeric, time: .omitted) + " – "
          + end.formatted(date: .numeric, time: .omitted) : "",
    ].filter { !$0.isEmpty }.joined(separator: " · ")
  }
  func includes(_ s: Shot) -> Bool {
    let cal = Calendar.current
    return (folder.isEmpty || folder == s.folder) && (source.isEmpty || source == s.source)
      && (kind.isEmpty || kind == s.url.pathExtension.lowercased())
      && (tag.isEmpty || s.tags.contains(tag))
      && (!useDates || (s.seen >= cal.startOfDay(for: start) && cal.startOfDay(for: s.seen) <= end))
  }
}
extension Model {
  var results: [Shot] {
    let filtered = shots.filter(filters.includes)
    if query.isEmpty { return filtered }
    let lookup = Dictionary(uniqueKeysWithValues: filtered.map { ($0.id, $0) })
    return rank.compactMap { lookup[$0] }
  }
}
struct SearchView: View {
  @Bindable var m: Model
  @FocusState private var focused: Bool
  func filter(_ name: String, _ options: [String], _ binding: Binding<String>) -> some View {
    Picker(name, selection: binding) {
      Text("Any " + name).tag("")
      ForEach(Set(options).filter { !$0.isEmpty }.sorted(), id: \.self) { value in
        Text(value).tag(value)
      }
    }.labelsHidden().frame(maxWidth: .infinity)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(spacing: 10) {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
        TextField("Search names, text and descriptions", text: $m.query).textFieldStyle(.plain)
          .focused($focused).onAppear { focused = true }
        if !m.query.isEmpty {
          Button("Clear query", systemImage: "xmark.circle.fill") { m.query = "" }.labelStyle(
            .iconOnly
          ).buttonStyle(.plain)
        }
        Divider().frame(height: 18)
        Button("Filters", systemImage: "line.3.horizontal.decrease") { m.showFilters.toggle() }
          .buttonStyle(.borderless).foregroundStyle(
            m.showFilters ? Color.accentColor : Color.secondary)
      }.padding(.horizontal, 12).frame(height: 40).background(
        .quaternary.opacity(0.45), in: .rect(cornerRadius: 10)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 10).strokeBorder(
          focused ? Color.accentColor.opacity(0.7) : Color.secondary.opacity(0.2))
      }
      HStack(spacing: 12) {
        Button("Save") {
          var f = m.filters
          f.query = m.query
          f.id = UUID()
          m.saved.append(f)
        }.disabled(Privacy.risky(m.query) || (m.query.isEmpty && m.filters.label.isEmpty))
        Menu("Saved") {
          ForEach(m.saved) { f in
            Button(f.label) {
              m.filters = f
              m.query = f.query
              m.showFilters = true
            }
          }
          Divider()
          Button("Clear Saved Searches") { m.saved = [] }
        }.fixedSize()
        Spacer()
        Button("Index Existing Images…", systemImage: "folder.badge.plus") { m.choose(index: true) }
      }.controlSize(.small).buttonStyle(.borderless)
      if m.showFilters {
        VStack(alignment: .leading, spacing: 10) {
          HStack {
            filter("folder", m.shots.map(\.folder), $m.filters.folder)
            filter("source app", m.shots.map(\.source), $m.filters.source)
            filter("type", Disk.formats, $m.filters.kind)
            filter("tag", categories, $m.filters.tag)
            Button("Reset") {
              m.filters = Filters()
              m.query = ""
            }
          }
          HStack {
            Toggle("Date range", isOn: $m.filters.useDates)
            if m.filters.useDates {
              DatePicker("From", selection: $m.filters.start, displayedComponents: .date)
              DatePicker("To", selection: $m.filters.end, displayedComponents: .date)
            }
            Spacer()
          }
        }.controlSize(.small).padding(12).background(
          .quaternary.opacity(0.35), in: .rect(cornerRadius: 10))
      } else if !m.filters.folder.isEmpty || !m.filters.source.isEmpty || !m.filters.kind.isEmpty
        || !m.filters.tag.isEmpty || m.filters.useDates
      {
        Button("Clear active filters", systemImage: "xmark.circle") { m.filters = Filters() }
          .buttonStyle(.borderless)
      }
      let results = m.results
      Browser(m: m, items: results, title: "Matches")
    }.padding()
  }
}
struct Snippet: View {
  let value: String
  var body: some View {
    let parts = value.components(separatedBy: CharacterSet(charactersIn: "⟦⟧"))
    let string = parts.enumerated().reduce(into: AttributedString()) { result, part in
      var segment = AttributedString(part.element)
      if part.offset % 2 == 1 {
        segment.backgroundColor = Color.yellow.opacity(0.5)
        segment.inlinePresentationIntent = .stronglyEmphasized
      }
      result.append(segment)
    }
    Text(string).font(.caption).lineLimit(3)
  }
}
struct CollectionsView: View {
  @Bindable var m: Model
  var body: some View {
    let counts = m.tagCounts
    VStack(alignment: .leading, spacing: 18) {
      ScrollView(.horizontal) {
        HStack(spacing: 7) {
          ForEach([""] + categories, id: \.self) { tag in
            let active = m.collection == tag
            Button {
              m.chooseTag(tag)
            } label: {
              HStack(spacing: 6) {
                if tag.isEmpty { Image(systemName: "square.stack") } else { TagMark(tag: tag) }
                Text(tag.isEmpty ? "All" : tag.capitalized)
                Text(tag.isEmpty ? m.shots.count : counts[tag, default: 0], format: .number)
                  .monospacedDigit().foregroundStyle(.secondary)
              }.font(.callout.weight(active ? .semibold : .regular)).padding(.horizontal, 11).frame(
                height: 30
              )
              .background(.primary.opacity(active ? 0.10 : 0.035), in: .capsule)
            }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
          }
        }.padding(.vertical, 3)
      }.fixedSize(horizontal: false, vertical: true)
      Browser(
        m: m,
        items: m.order.arrange(
          m.shots.filter { m.collection.isEmpty || $0.tags.contains(m.collection) }),
        title: m.collection.isEmpty ? "All captures" : m.collection.capitalized)
    }.padding(18)
  }
}
struct ReviewView: View {
  @Bindable var m: Model
  var body: some View {
    if m.review.isEmpty {
      VStack(spacing: 10) {
        Image(systemName: "tray").font(.largeTitle).foregroundStyle(.secondary)
        Text("Nothing to review").font(.headline)
        Text("Captures that need a decision will appear here.").foregroundStyle(.secondary)
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      VStack(spacing: 8) {
        HStack {
          Text("\(m.review.count) to review").font(.title3.weight(.semibold))
          Spacer()
          Button("Recheck All", systemImage: "arrow.clockwise") {
            for s in m.review where m.drafts[s.id] == nil { m.enqueue(s, .review) }
          }.disabled(m.review.allSatisfy { m.busy($0.id) || m.drafts[$0.id] != nil })
            .help("Refresh suggestions without changing files. Edited drafts are skipped.")
        }.padding(.horizontal, 16)
        List(m.review) { s in
          HStack(spacing: 12) {
            Button {
              m.preview = s.url
            } label: {
              Thumbnail(s: s, size: 220).frame(width: 96, height: 64).clipShape(
                .rect(cornerRadius: 8))
            }
            .buttonStyle(.plain).help("Quick Look")
            VStack(alignment: .leading, spacing: 5) {
              Text(s.url.lastPathComponent).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
              Text(s.reason).font(.caption).foregroundStyle(.secondary).lineLimit(2)
              let name = m.drafts[s.id] ?? s.suggestion
              HStack {
                TextField(
                  "Title",
                  text: Binding(
                    get: { m.drafts[s.id] ?? s.suggestion }, set: { m.drafts[s.id] = $0 })
                ).textFieldStyle(.roundedBorder)
                  .help(m.style.name(name, at: s.seen) + "." + s.url.pathExtension)
                if m.busy(s.id) {
                  ItemStatus(m: m, s: s)
                } else {
                  Button("Accept") {
                    var item = s
                    item.suggestion = name
                    m.apply([item])
                    m.drafts[s.id] = nil
                  }.disabled(name.isEmpty || Privacy.risky(name)).buttonStyle(.borderedProminent)
                  Button("Retry") {
                    m.drafts[s.id] = nil
                    m.enqueue(s, .review)
                  }
                  Button("Skip") {
                    var item = s
                    item.status = "Skipped"
                    item.reason = ""
                    m.save(item)
                    m.drafts[s.id] = nil
                  }
                }
              }.buttonStyle(.bordered)
            }
          }.padding(.vertical, 9)
        }.listStyle(.inset).scrollContentBackground(.hidden)
      }.padding(.top, 12).controlSize(.small).quickLookPreview($m.preview)
    }
  }
}
