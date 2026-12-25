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
private enum WindowLayout {
  static let minWidth: CGFloat = 768  // md
  static let defaultWidth: CGFloat = 960
  static let maxWidth: CGFloat = 1024  // lg
  static let minHeight: CGFloat = 540
  static let defaultHeight: CGFloat = 660
  static let maxContentWidth: CGFloat = 768  // md
}

private struct WindowWidthClamp: NSViewRepresentable {
  func makeNSView(context: Context) -> ClampView { ClampView() }
  func updateNSView(_ view: ClampView, context: Context) { view.apply() }

  final class ClampView: NSView {
    private weak var observedWindow: NSWindow?
    private var resizeObserver: NSObjectProtocol?

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      guard observedWindow !== window else { return }
      if let resizeObserver { NotificationCenter.default.removeObserver(resizeObserver) }
      resizeObserver = nil
      observedWindow = window
      guard let window else { return }
      apply(to: window)
      resizeObserver = NotificationCenter.default.addObserver(
        forName: NSWindow.didResizeNotification, object: window, queue: .main
      ) { [weak self, weak window] _ in
        MainActor.assumeIsolated {
          guard let self, let window else { return }
          if window.frame.width > WindowLayout.maxWidth { self.apply(to: window) }
        }
      }
      DispatchQueue.main.async { [weak self, weak window] in
        guard let self, let window else { return }
        self.apply(to: window)
      }
    }

    func apply() {
      if let window { apply(to: window) }
    }

    private func apply(to window: NSWindow) {
      let minSize = NSSize(width: WindowLayout.minWidth, height: WindowLayout.minHeight)
      let maxSize = NSSize(width: WindowLayout.maxWidth, height: 10000)
      if window.minSize != minSize { window.minSize = minSize }
      if window.maxSize != maxSize { window.maxSize = maxSize }
      if window.contentMinSize != minSize { window.contentMinSize = minSize }
      if window.contentMaxSize != maxSize { window.contentMaxSize = maxSize }
      if !window.collectionBehavior.contains(.fullScreenNone) {
        window.collectionBehavior.remove(.fullScreenPrimary)
        window.collectionBehavior.insert(.fullScreenNone)
      }
      if window.frame.width > WindowLayout.maxWidth {
        var frame = window.frame
        let centerX = frame.midX
        frame.size.width = WindowLayout.maxWidth
        frame.origin.x = centerX - frame.size.width / 2
        if let visible = window.screen?.visibleFrame {
          frame.origin.x = min(max(frame.origin.x, visible.minX), visible.maxX - frame.size.width)
        }
        window.setFrame(frame, display: true)
      }
    }

    isolated deinit {
      if let resizeObserver { NotificationCenter.default.removeObserver(resizeObserver) }
    }
  }
}

@main struct Captionary: App {
  let model = Model()
  var body: some Scene {
    Window("Captionary", id: "library") {
      Root(m: model)
        .frame(
          minWidth: WindowLayout.minWidth, maxWidth: WindowLayout.maxWidth,
          minHeight: WindowLayout.minHeight
        )
        .background(WindowWidthClamp())
        #if DEBUG
          .task { await model.smoke() }
        #endif
    }
    .windowResizability(.contentSize)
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
    .defaultSize(width: WindowLayout.defaultWidth, height: WindowLayout.defaultHeight)
    MenuBarExtra("Captionary", systemImage: "captions.bubble") { MenuContent(m: model) }
  }
}
struct Root: View {
  @Environment(\.openWindow) private var openWindow
  @Bindable var m: Model
  var body: some View {
    NavigationSplitView {
      Sidebar(m: m).navigationSplitViewColumnWidth(min: 184, ideal: 204, max: 232)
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
      .frame(maxWidth: WindowLayout.maxContentWidth, maxHeight: .infinity)
      .padding([.horizontal, .bottom], 8)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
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
