import CaptionaryCore
import SwiftUI

enum LibraryOrder: String, CaseIterable {
  case recent = "Newest first"
  case earliest = "Oldest first"
  case name = "Filename"
  func arrange(_ items: [Shot]) -> [Shot] {
    switch self {
    case .recent: items
    case .earliest: Array(items.reversed())
    case .name:
      items.sorted {
        $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent)
          == .orderedAscending
      }
    }
  }
}

extension Model {
  var currentFolder: Folder? { watched.first { $0.id == folderFilter } }
  private func animateNavigation(_ update: () -> Void) {
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      update()
    } else {
      withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
        update()
      }
    }
  }
  func openPage(_ p: Page) {
    animateNavigation {
      page = p
      if p == .overview { folderFilter = nil }
      if p == .collections { collection = "" }
      selected.removeAll()
      preview = nil
    }
  }
  func focusFolder(_ folder: Folder?) {
    animateNavigation {
      page = .overview
      folderFilter = folder?.id
      selected.removeAll()
      preview = nil
    }
  }
  func chooseTag(_ tag: String) {
    animateNavigation {
      collection = tag
      page = .collections
      selected.removeAll()
      preview = nil
    }
  }
  var tagCounts: [String: Int] {
    shots.reduce(into: [:]) { counts, shot in
      for tag in Set(shot.tags) { counts[tag, default: 0] += 1 }
    }
  }
}

struct TagMark: View {
  let tag: String
  var color: Color {
    switch tag {
    case "code": .indigo
    case "receipts": .orange
    case "chats": .teal
    case "documents": .blue
    case "design": .pink
    case "web": .cyan
    case "photos": .purple
    default: .secondary
    }
  }
  var body: some View {
    Circle().fill(color.gradient).frame(width: 8, height: 8).accessibilityHidden(true)
  }
}

private enum NavItem: Hashable {
  case page(Page)
  case tag(String)
}

struct Sidebar: View {
  @Bindable var m: Model
  @Namespace private var navSelection
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var activeNav: NavItem {
    if m.page == .collections && !m.collection.isEmpty {
      return .tag(m.collection)
    }
    return .page(m.page ?? .overview)
  }

  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 3) {
          ForEach(Page.allCases) { p in
            let item = NavItem.page(p)
            let active = activeNav == item
            SidebarRow(active: active, namespace: navSelection, reduceMotion: reduceMotion) {
              m.openPage(p)
            } label: {
              HStack(spacing: 10) {
                Image(systemName: p.icon).frame(width: 16)
                Text(p.rawValue).lineLimit(1)
                Spacer(minLength: 0)
                if p == .settings { Text("⌘,").font(.caption).foregroundStyle(.secondary) }
                if p == .review && !m.review.isEmpty {
                  Text(m.review.count, format: .number).font(.caption.bold()).padding(
                    .horizontal, 6
                  ).padding(.vertical, 1).background(.quaternary, in: .capsule)
                }
              }
            }
          }
          let counts = m.tagCounts
          if !counts.isEmpty {
            Text("Tags").foregroundStyle(.secondary).font(.caption.weight(.semibold)).padding(
              .leading, 11
            ).padding(.top, 17).padding(.bottom, 3)
            ForEach(categories.filter { counts[$0] != nil }, id: \.self) { tag in
              let item = NavItem.tag(tag)
              let active = activeNav == item
              SidebarRow(active: active, namespace: navSelection, reduceMotion: reduceMotion) {
                m.chooseTag(tag)
              } label: {
                HStack(spacing: 10) {
                  TagMark(tag: tag).frame(width: 16)
                  Text(tag.capitalized).lineLimit(1)
                  Spacer(minLength: 0)
                  Text(counts[tag, default: 0], format: .number).monospacedDigit().font(.caption)
                    .foregroundStyle(.secondary)
                }
              }
            }
          }
        }
        .padding(.horizontal, 10).padding(.top, 6)
        .animation(
          reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.86),
          value: activeNav
        )
      }
      ProgressPanel(m: m)
      Divider().padding(.horizontal, 10)
      UpdateControl(m: m)
    }
  }
}

private struct SidebarRow<Label: View>: View {
  let active: Bool
  let namespace: Namespace.ID
  let reduceMotion: Bool
  let action: () -> Void
  @ViewBuilder let label: () -> Label
  @ViewState private var hovered = false

  var body: some View {
    Button(action: action) {
      label()
        .font(.body.weight(active ? .semibold : .regular))
        .foregroundStyle(active ? .primary : .secondary)
        .padding(.horizontal, 11)
        .frame(height: 31)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect(cornerRadius: 8))
    }
    .buttonStyle(.plain)
    .background {
      ZStack {
        if hovered && !active {
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(.primary.opacity(0.05))
        }
        if active {
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(.primary.opacity(0.10))
            .matchedGeometryEffect(id: "activeNavPill", in: namespace)
        }
      }
      .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
    }
    .onHover { hovered = $0 }
    .accessibilityAddTraits(active ? .isSelected : [])
  }
}

// A paper tab and a folded front edge distinguish folders from screenshot previews.
struct FolderMark: View {
  var color: Color = .blue
  var body: some View {
    ZStack(alignment: .bottom) {
      Image(systemName: "folder.fill").resizable().foregroundStyle(color.gradient).frame(
        width: 31, height: 24)
      RoundedRectangle(cornerRadius: 2).fill(.white).frame(width: 24, height: 16).offset(y: -3)
        .rotationEffect(.degrees(-5))
      RoundedRectangle(cornerRadius: 3).fill(color.gradient).frame(width: 31, height: 15)
        .overlay(alignment: .top) {
          Capsule().fill(.white.opacity(0.45)).frame(width: 27, height: 1)
        }
    }.shadow(color: .black.opacity(0.12), radius: 1, y: 1).accessibilityHidden(true)
  }
}

struct Folders: View {
  @Bindable var m: Model
  var interactive: Bool = true
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("Watched folders").font(.headline)
        Spacer()
        Button("Add Folder", systemImage: "plus") { m.pick() }
          .buttonStyle(.borderedProminent)
          .tint(.blue)
          .controlSize(.small)
      }
      if m.watched.isEmpty {
        Button {
          m.pick()
        } label: {
          HStack(spacing: 12) {
            FolderMark()
            VStack(alignment: .leading, spacing: 3) {
              Text("Choose a screenshot folder").fontWeight(.medium)
              Text("Only new screenshots will be named.").font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.secondary)
          }.padding(12).contentShape(.rect).overlay {
            RoundedRectangle(cornerRadius: 12).strokeBorder(
              .secondary.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
          }
        }.buttonStyle(.plain)
      } else {
        ScrollView(.horizontal) {
          HStack(spacing: 10) {
            ForEach(m.watched) { f in chip(f) }
          }.padding(.vertical, 2)
        }.fixedSize(horizontal: false, vertical: true)
      }
    }
  }
  func chip(_ f: Folder) -> some View {
    let selected = interactive && m.folderFilter == f.id
    let missing = m.access[f.id] == nil || m.watchers[f.id] == nil
    let name = m.folderLabel(f)
    return HStack(spacing: 10) {
      Button {
        if interactive { m.focusFolder(selected ? nil : f) } else { m.recursive(f, !f.recursive) }
      } label: {
        HStack(spacing: 10) {
          FolderMark(color: f.paused ? .gray : .blue)
          VStack(alignment: .leading, spacing: 3) {
            Text(name).font(.callout.weight(.semibold)).lineLimit(1).truncationMode(.middle).frame(
              maxWidth: 144, alignment: .leading)
            Text(
              missing
                ? "Access needed"
                : interactive
                  ? (f.paused ? "Auto-Rename off" : "Auto-Rename on")
                  : (f.recursive ? "Includes subfolders" : "Top level only")
            )
            .font(.caption).foregroundStyle(.secondary)
          }
        }.contentShape(.rect)
      }.buttonStyle(.plain).help(
        interactive ? "Filter by " + f.path : "Toggle subfolders in " + f.path)
      if missing {
        Button("Reconnect") { m.pick(replace: f) }.controlSize(.small)
      } else {
        Toggle("Auto-Rename in " + name, isOn: m.autoBinding(f)).toggleStyle(.switch).labelsHidden()
          .controlSize(.mini).help("Auto-Rename in " + name)
      }
      Menu("Options for " + name, systemImage: "ellipsis") {
        Text(f.path)
        Toggle("Auto-Rename", isOn: m.autoBinding(f))
        Toggle(
          "Include subfolders", isOn: Binding(get: { f.recursive }, set: { m.recursive(f, $0) }))
        Divider()
        Button("Reauthorize…") { m.pick(replace: f) }
        Button("Remove Folder", role: .destructive) { m.remove(f) }
      }.menuIndicator(.hidden).menuStyle(.borderlessButton).labelStyle(.iconOnly).fixedSize()
    }
    .padding(.horizontal, 12).frame(height: 54)
    .background(
      selected ? Color.accentColor.opacity(0.09) : Color.primary.opacity(0.035),
      in: .rect(cornerRadius: 12)
    )
    .overlay {
      RoundedRectangle(cornerRadius: 12).strokeBorder(
        selected ? Color.accentColor : Color.secondary.opacity(0.2))
    }
  }
}

struct SelectionBar: View {
  @Bindable var m: Model
  let items: [Shot]
  var body: some View {
    HStack(spacing: 14) {
      Button("Clear selection", systemImage: "xmark.circle.fill") { m.selected = [] }.help(
        "Clear selection")
      Text("\(items.count) selected").monospacedDigit().fontWeight(.medium)
      Divider().frame(height: 16)
      Button("Quick Look", systemImage: "eye") { m.preview = items.first?.url }.help("Quick Look")
      Actions(m: m, items: items)
    }
    .font(.callout).labelStyle(.iconOnly).buttonStyle(.plain)
    .foregroundStyle(.primary).padding(.horizontal, 18).frame(height: 42)
    .glassEffect(.regular, in: .capsule)
    .shadow(color: .black.opacity(0.14), radius: 8, y: 3).padding(.vertical, 9)
  }
}

struct DisplaySwitch: View {
  @Bindable var m: Model
  var body: some View {
    HStack(spacing: 1) {
      ForEach([true, false], id: \.self) { grid in
        let label = grid ? "Grid" : "List"
        Button(label, systemImage: grid ? "square.grid.2x2" : "list.bullet") { m.grid = grid }
          .labelStyle(.iconOnly).buttonStyle(.plain)
          .frame(width: 30, height: 22).background(
            m.grid == grid ? Color(nsColor: .controlBackgroundColor) : .clear,
            in: .rect(cornerRadius: 6)
          )
          .foregroundStyle(m.grid == grid ? .primary : .secondary)
          .accessibilityAddTraits(m.grid == grid ? .isSelected : []).help(label)
      }
    }.padding(3).glassEffect(.regular, in: .rect(cornerRadius: 9))
  }
}

struct LibraryEmpty: View {
  let m: Model
  var filtered: Bool {
    (m.page == .search && (!m.shots.isEmpty || !m.query.isEmpty))
      || (m.page == .overview && m.currentFolder != nil)
      || (m.page == .collections && !m.collection.isEmpty)
  }
  var body: some View {
    VStack(spacing: 10) {
      if filtered {
        Image(systemName: "doc.text.magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
      } else {
        ArchiveMark()
      }
      Text(filtered ? "No matching screenshots" : "Ready for your first capture").font(
        .system(.title3, design: .rounded, weight: .semibold))
      Text(
        filtered
          ? "Try a different selection."
          : "Drop photos here or press ⌘I to choose images."
      )
      .foregroundStyle(.secondary).font(.callout)
      if filtered {
        Button("Clear filters") {
          m.query = ""
          m.filters = Filters()
          m.folderFilter = nil
          m.collection = ""
        }
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

// Keep the full filename in List, Quick Look and accessibility. Only shorten
// Captionary's timestamp format when a compact tile would hide the time.
struct GridCaption: View {
  let shot: Shot
  var body: some View {
    let stem = shot.url.deletingPathExtension().lastPathComponent
    ViewThatFits(in: .horizontal) {
      Text(stem).fixedSize()
      if let clock = clockLabel(stem) {
        Text(clock).monospacedDigit().fixedSize()
      }
      Text(stem).lineLimit(1).truncationMode(.middle)
    }.font(.callout.weight(.medium)).accessibilityLabel(shot.url.lastPathComponent)
  }
  func clockLabel(_ stem: String) -> String? {
    guard shot.renamed != nil,
      stem.range(
        of: #"^(landscape|portrait|square)-\d\dh-\d\dm-\d\ds(-\d+)?$"#, options: .regularExpression)
        != nil
    else { return nil }
    let components = stem.split(separator: "-")
    let time = components[1...3].map { String($0.dropLast()) }.joined(separator: ":")
    return components.count == 5 ? time + " · " + components[4] : time
  }
}

/// Drawn entirely in SwiftUI, so the empty library needs no sample photos.
struct ArchiveMark: View {
  var body: some View {
    ZStack {
      printCard([.orange, .pink], symbol: "sun.max.fill")
        .rotationEffect(.degrees(-15)).offset(x: -43, y: 6)
      printCard([.mint, .teal], symbol: "leaf.fill")
        .rotationEffect(.degrees(14)).offset(x: 43, y: 6)
      printCard([.cyan, .blue, .indigo], symbol: "mountain.2.fill")
        .offset(y: -3)
    }.frame(width: 184, height: 100).accessibilityHidden(true)
  }
  private func printCard(_ colors: [Color], symbol: String) -> some View {
    ZStack {
      LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
      Circle().fill(.white.opacity(0.13)).frame(width: 68).offset(x: -30, y: 29)
      Circle().fill(.white.opacity(0.12)).frame(width: 58).offset(x: 30, y: -28)
      Image(systemName: symbol).font(.system(size: 27, weight: .semibold)).foregroundStyle(.white)
    }.frame(width: 84, height: 60).clipShape(.rect(cornerRadius: 7))
      .padding(4).background(.white, in: .rect(cornerRadius: 11))
      .shadow(color: .black.opacity(0.16), radius: 6, y: 4)
  }
}
