import CaptionaryCore
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
  case overview = "Overview"
  case history = "History"
  case search = "Advanced Search"
  case review = "Needs Review"
  case collections = "Collections"
  case settings = "Settings"
  var id: Self { self }
  var icon: String {
    switch self {
    case .overview: "square.grid.2x2"
    case .history: "clock"
    case .search: "magnifyingglass"
    case .review: "tray"
    case .collections: "rectangle.stack"
    case .settings: "gearshape"
    }
  }
}
@main struct Captionary: App {
  let model = Model()
  var body: some Scene {
    Window("Captionary", id: "library") {
      Root(m: model).frame(minWidth: 840, maxWidth: 1280, minHeight: 560)
        #if DEBUG
          .task { await model.smoke() }
        #endif
    }
    .commands {
      CommandGroup(after: .newItem) {
        Button("Rename Photos…") {
          model.reveal?()
          model.choose()
        }.keyboardShortcut("i")
          .disabled(model.showBatch || model.welcome || !model.editing.isEmpty)
      }
      CommandGroup(replacing: .appSettings) {
        Button("Settings…") {
          model.page = .settings
          model.reveal?()
        }.keyboardShortcut(",")
      }
    }
    .defaultSize(width: 1040, height: 700)
    MenuBarExtra("Captionary", systemImage: "captions.bubble") { MenuContent(m: model) }
  }
}
struct Root: View {
  @Environment(\.openWindow) private var openWindow
  @Bindable var m: Model
  var body: some View {
    NavigationSplitView {
      Sidebar(m: m).navigationSplitViewColumnWidth(min: 188, ideal: 208, max: 260)
    } detail: {
      Group {
        if m.page == .history {
          Browser(m: m, items: m.shots, title: "All images").padding()
        } else if m.page == .search {
          SearchView(m: m)
        } else if m.page == .review {
          ReviewView(m: m)
        } else if m.page == .collections {
          CollectionsView(m: m)
        } else if m.page == .settings {
          Preferences(m: m)
        } else {
          Overview(m: m)
        }
      }
      .frame(maxWidth: 1052, maxHeight: .infinity)
      .padding([.horizontal, .bottom], 8)
      .background(Color(nsColor: .windowBackgroundColor).ignoresSafeArea())
      .onAppear {
        m.reveal = { [openWindow] in
          openWindow(id: "library")
          NSApp.activate(ignoringOtherApps: true)
        }
        NSApp.servicesProvider = m.photoService
      }
      .toolbar {
        ToolbarItemGroup(placement: .primaryAction) {
          Button("Find", systemImage: "magnifyingglass") { m.page = .search }.keyboardShortcut(
            "f", modifiers: .command
          ).help("Search screenshots")
        }
      }
      .dropDestination(for: URL.self) { urls, _ in
        m.collect(urls)
        return true
      }
      .onChange(of: m.page) {
        m.selected = []
        m.preview = nil
      }
      .sheet(
        isPresented: $m.welcome,
        onDismiss: { UserDefaults.standard.set(true, forKey: "introduced") }
      ) { Welcome(m: m) }
      .sheet(
        isPresented: $m.showBatch,
        onDismiss: {
          m.proposals = []
          m.checked = []
        }
      ) { Batch(m: m) }
      .navigationTitle((m.page ?? .overview).rawValue)
    }
    .sheet(isPresented: Binding(get: { !m.editing.isEmpty }, set: { if !$0 { m.editing = [] } })) {
      Editor(m: m)
    }
    .alert(
      "Move \(m.deleting.count) image(s) to Trash?",
      isPresented: Binding(get: { !m.deleting.isEmpty }, set: { _ in })
    ) {
      Button("Cancel", role: .cancel) { m.deleting = [] }
      Button("Move to Trash", role: .destructive) { m.trash() }
    }
    .alert(
      "Captionary", isPresented: Binding(get: { m.error != nil }, set: { if !$0 { m.error = nil } })
    ) {
      Button("OK") { m.error = nil }
    } message: {
      Text(m.error ?? "")
    }
  }
}
extension Model {
  func folderLabel(_ folder: Folder) -> String {
    let url = URL(filePath: folder.path)
    let name = url.lastPathComponent
    if watched.contains(where: {
      $0.id != folder.id && URL(filePath: $0.path).lastPathComponent == name
    }) {
      return url.deletingLastPathComponent().lastPathComponent + "/" + name
    }
    return name
  }
}
