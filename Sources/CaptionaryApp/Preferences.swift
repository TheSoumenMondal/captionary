import CaptionaryCore
import ServiceManagement
import SwiftUI
import UserNotifications

extension Model {
  func login(_ enable: Bool) {
    Task {
      do {
        if enable {
          try SMAppService.mainApp.register()
        } else {
          try await SMAppService.mainApp.unregister()
        }
        if SMAppService.mainApp.status == .requiresApproval {
          SMAppService.openSystemSettingsLoginItems()
        }
      } catch { self.error = error.localizedDescription }
      launch = SMAppService.mainApp.status == .enabled
    }
  }
  func notifications(_ value: Bool) {
    Task {
      do {
        if value {
          notify = try await UNUserNotificationCenter.current().requestAuthorization(options: [
            .alert
          ])
          if !notify { error = "Allow notifications for Captionary in System Settings." }
        } else {
          notify = false
        }
        UserDefaults.standard.set(notify, forKey: "notify")
      } catch { self.error = error.localizedDescription }
    }
  }
  func announce() {
    guard notify else { return }
    let content = UNMutableNotificationContent()
    content.title = "Captionary"
    content.body = "\(done) processed, \(failed) failed. \(review.count) waiting for review."
    UNUserNotificationCenter.current().add(
      UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
  }
  func clear() {
    cancel()
    do {
      try db?.clear(indexOnly: clearIndex)
      shots = try db?.all() ?? []
      selected = []
      drafts = [:]
      query = ""
      saved = []
    } catch { self.error = error.localizedDescription }
  }
  func recursive(_ f: Folder, _ enabled: Bool) {
    guard let i = folders.firstIndex(where: { $0.id == f.id }) else { return }
    folders[i].recursive = enabled
    persist()
    scan(f.id, fresh: true)
  }
}
struct Preferences: View {
  @Bindable var m: Model
  var body: some View {
    VStack(spacing: 12) {
      Picker("Settings", selection: $m.preferencesTab) {
        ForEach(["General", "Naming", "Folders", "Privacy"], id: \.self) { Text($0) }
      }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 420)
      Form {
        if m.preferencesTab == "General" {
          Section("General") {
            Toggle("Launch at Login", isOn: Binding(get: { m.launch }, set: m.login))
            Text("Captionary keeps running in the background when its window is closed.")
              .font(.callout).foregroundStyle(.secondary)
            Toggle(
              "Notify when processing finishes",
              isOn: Binding(get: { m.notify }, set: m.notifications))
            Picker("Default view", selection: $m.grid) {
              Text("Grid").tag(true)
              Text("List").tag(false)
            }
          }
        } else if m.preferencesTab == "Naming" {
          Section("Naming") {
            Picker("Name from", selection: $m.contentTitles) {
              Text("Capture shape and time").tag(false)
              Text("Whole image").tag(true)
            }
            Text("Blank images always use shape and time. Text recognition stays on for search.")
              .foregroundStyle(.secondary).font(.callout)
            Picker("Style", selection: $m.style.format) {
              ForEach(["kebab-case", "Title Case", "Spaces", "Underscores"], id: \.self) {
                Text($0)
              }
            }
            Picker("Date", selection: $m.style.date) {
              ForEach(["None", "Prefix", "Suffix"], id: \.self) { Text($0) }
            }
            Stepper("Maximum length  \(m.style.limit)", value: $m.style.limit, in: 16...120)
            LabeledContent(
              "Example",
              value: m.style.name(m.contentTitles ? "Summer garden plans" : "Landscape 09h 42m 30s")
                + ".png")
          }
        } else if m.preferencesTab == "Folders" {
          Section("Folders") {
            Folders(m: m, interactive: false)
            ForEach(m.folders.filter { !$0.watched }) { f in
              HStack {
                Text("Import access · " + f.path)
                Spacer()
                Button("Reauthorize") { m.pick(replace: f) }
                Button("Remove") { m.remove(f) }
              }
            }
          }
        } else if m.preferencesTab == "Privacy" {
          Section("Privacy") {
            Label(
              "All recognition and naming happen on this Mac. No images or text are sent over the network.",
              systemImage: "lock.shield")
            Text(LocalModel.problem ?? "On-device model available")
            HStack {
              Button("Clear Search Index…") {
                m.clearIndex = true
                m.confirmClear = true
              }
              Button("Clear History…", role: .destructive) {
                m.clearIndex = false
                m.confirmClear = true
              }
            }
          }
        }
      }.formStyle(.grouped).scrollContentBackground(.hidden).toggleStyle(.switch)
    }.padding(.top, 18).frame(maxWidth: 680)
      .alert(
        m.clearIndex ? "Clear search index?" : "Clear all history?", isPresented: $m.confirmClear
      ) {
        Button("Cancel", role: .cancel) {}
        Button("Clear", role: .destructive) { m.clear() }
      } message: {
        Text(
          "Processing will stop. Saved searches and indexed content will be cleared. Your image files will stay in place."
        )
      }
  }
}
struct Welcome: View {
  @Bindable var m: Model
  var body: some View {
    VStack(spacing: 16) {
      Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 68, height: 68)
      Text("Welcome to Captionary").font(.system(.title, design: .rounded, weight: .bold))
      Text(
        "Name new screenshots automatically and search the words inside them. Everything stays on this Mac."
      ).multilineTextAlignment(.center)
      Label(
        LocalModel.problem ?? "On-device model available",
        systemImage: LocalModel.problem == nil ? "checkmark.circle" : "exclamationmark.triangle")
      Text(
        "Press Shift-Command-5 and select the same folder under Options → Save to. Existing files keep their names."
      ).foregroundStyle(.secondary).multilineTextAlignment(.center)
      Divider()
      Button("Choose Screenshot Folder…", systemImage: "folder.badge.plus") {
        m.pick()
        if m.folders.contains(where: { $0.watched }) { m.welcome = false }
      }.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
      Button("Set Up Later") { m.welcome = false }.buttonStyle(.plain)
    }.padding(36).frame(width: 470)
  }
}
struct MenuContent: View {
  @Bindable var m: Model
  @Environment(\.openWindow) var openWindow
  private var statusLabel: String {
    if m.active != nil {
      return "Processing \(min(m.done + 1, max(1, m.total))) of \(max(1, m.total))…"
    }
    if m.paused {
      return "Paused · running in background"
    }
    let activeFolders = m.watched.filter { !$0.paused && m.watchers[$0.id] != nil }.count
    if activeFolders > 0 {
      return "Watching \(activeFolders) \(activeFolders == 1 ? "folder" : "folders") in background"
    }
    return "Running in background"
  }
  var body: some View {
    Text(statusLabel)
    Divider()
    Button("Open Captionary") {
      openWindow(id: "library")
      NSApp.activate(ignoringOtherApps: true)
    }
    Menu("Auto-Rename") {
      if m.watched.isEmpty { Text("No watched folders") }
      ForEach(m.watched) { f in Toggle(m.folderLabel(f), isOn: m.autoBinding(f)) }
    }
    Button(m.paused ? "Resume processing" : "Pause processing") { m.paused.toggle() }
    Divider()
    ForEach(m.renamed.filter { $0.status == "Renamed" }.prefix(5)) { s in
      Button("Undo · " + s.url.lastPathComponent) { m.apply([s], undo: true) }
    }
    Divider()
    Button("Quit Captionary") { NSApp.terminate(nil) }.keyboardShortcut("q")
  }
}
