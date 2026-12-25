#if DEBUG
  import SwiftUI
  import CaptionaryCore
  extension Model {
    private func smokeUpdate(token: String) async throws {
      let result = FileManager.default.temporaryDirectory.appendingPathComponent(token)
      let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
      updates.check()
      var last: UpdateStatus?
      for _ in 0..<350 {
        try await Task.sleep(for: .milliseconds(100))
        let status = updates.status
        if status != last {
          last = status
          print("Update test", build ?? "", status)
          try "\(build ?? "") \(status)".write(to: result, atomically: true, encoding: .utf8)
        }
        switch status {
        case .available where build == "1":
          preparingNames = true
          updates.install()
          guard updates.status == status else { return }
          preparingNames = false
          updates.install()
        case .upToDate where build == "2":
          try await Task.sleep(for: .seconds(3.5))
          if updates.status == .idle {
            try "Restarted and up to date".write(to: result, atomically: true, encoding: .utf8)
          }
          return
        case .failed: return
        default: break
        }
      }
    }

    func smoke() async {
      guard Bundle.main.bundleIdentifier == "com.soumen.Captionary.Smoke" else { return }
      defer { NSApp.terminate(nil) }
      do {
        if let token = Bundle.main.infoDictionary?["CaptionaryUpdateTest"] as? String {
          try await smokeUpdate(token: token)
          return
        }
        if CommandLine.arguments.contains("--check-bookmark") {
          guard let data = UserDefaults.standard.data(forKey: "smokeBookmark") else { return }
          var saved = try JSONDecoder().decode(Folder.self, from: data)
          let scope = try Access(&saved)
          print(
            "Relaunch bookmark",
            scope.url.path == saved.path
              && FileManager.default.isReadableFile(atPath: scope.url.path))
          UserDefaults.standard.removeObject(forKey: "smokeBookmark")
          return
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        if CommandLine.arguments.contains("--compact-light") {
          NSApp.appearance = NSAppearance(named: .aqua)
          NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain })?.setContentSize(
            .init(width: 920, height: 640))
        }
        if CommandLine.arguments.contains("--check-list") { grid = false } else { grid = true }
        paused = true
        grant(dir, watched: true)
        guard let f = folders.first(where: { $0.path == dir.path }), watchers[f.id] != nil else {
          print("Folder failed", error ?? "")
          return
        }
        recursive(f, true)
        let off = dir.appendingPathComponent("Reference")
        try FileManager.default.createDirectory(at: off, withIntermediateDirectories: true)
        grant(off, watched: true)
        guard let second = folders.first(where: { $0.path == off.path }) else { return }
        setAutomatic(false, for: second.id)
        var copy = f
        guard try Access(&copy).url.path == dir.path else {
          print("Bookmark failed")
          return
        }
        print("Bookmark resolved")
        let root = try Folder(FileManager.default.temporaryDirectory, watched: false)
        UserDefaults.standard.set(try JSONEncoder().encode(root), forKey: "smokeBookmark")
        let canvas = NSImage(size: NSSize(width: 960, height: 480))
        canvas.lockFocus()
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 960, height: 480).fill()
        ("Botanical garden\nOrchid exhibition\nGreenhouse entrance" as NSString).draw(
          at: NSPoint(x: 75, y: 160),
          withAttributes: [.font: NSFont.systemFont(ofSize: 46), .foregroundColor: NSColor.black])
        canvas.unlockFocus()
        let bytes = NSBitmapImageRep(data: canvas.tiffRepresentation!)!.representation(
          using: .png, properties: [:])!
        let untouched = off.appendingPathComponent("Screenshot 2026-12-25 at 10.00.10.png")
        try bytes.write(to: untouched)
        for i in 0..<10 {
          try bytes.write(
            to: dir.appendingPathComponent("Screenshot 2026-12-25 at 10.00.0\(i).png"))
        }
        try await Task.sleep(for: .seconds(2))
        print("Queued while paused", jobs.count)
        guard jobs.count == 10 else {
          print("Scan failed")
          return
        }
        paused = false
        for _ in 0..<300 where active != nil || !jobs.isEmpty {
          try await Task.sleep(for: .seconds(1))
        }
        print("Results", done, failed, renamed.count, "OCR hits", try db!.search("Orchid").count)
        setAutomatic(true, for: second.id)
        scan(f.id)
        print(
          "Independent folders",
          Disk.id(untouched) != nil && !shots.contains { $0.url.path == untouched.path }
            && jobs.isEmpty && active == nil)
        if CommandLine.arguments.contains("--check-list") {
          selected = Set(renamed.prefix(2).map(\.id))
          try await Task.sleep(for: .seconds(18))
          selected = []
        }
        print("Seconds", shots.compactMap(\.elapsed))
        if let s = renamed.first {
          apply([s], undo: true)
          let original = dir.appendingPathComponent(s.original)
          print("Undo", Disk.id(original) == s.id)
          let external = dir.appendingPathComponent("External.png")
          try FileManager.default.moveItem(at: original, to: external)
          try await Task.sleep(for: .seconds(1))
          print("External rename", shots.first { $0.id == s.id }?.url.path == external.path)
          let board = NSPasteboard.withUniqueName()
          board.writeObjects([external as NSURL, untouched as NSURL])
          var issue: NSString?
          photoService.renamePhotos(board, userData: nil, error: &issue)
          board.releaseGlobally()
          await Task.yield()
          for _ in 0..<60 where active != nil { try await Task.sleep(for: .seconds(1)) }
          print("Preview preserved file", showBatch && Disk.id(external) == s.id)
          print(
            "Multi-folder service",
            photoService.responds(to: NSSelectorFromString("renamePhotos:userData:error:"))
              && issue == nil && proposals.count == 2 && checked.count == 2
              && Disk.id(untouched) != nil
              && proposals.allSatisfy { !$0.suggestion.hasPrefix("Landscape ") })
          apply(proposals)
          print(
            "Batch applied",
            proposals.count == 2
              && proposals.allSatisfy { item in
                shots.contains {
                  $0.id == item.id && $0.status == "Renamed" && $0.url != item.url
                    && Disk.id($0.url) == item.id
                }
              })
          showBatch = false
          let old = dir.appendingPathComponent("Screenshot 2026-12-24 at 10.12.10.png")
          watchers[f.id] = nil
          try bytes.write(to: old)
          watch(f, launch: true)
          for _ in 0..<60 where active != nil { try await Task.sleep(for: .seconds(1)) }
          print(
            "Relaunch review", review.contains { $0.url.path == old.path } && Disk.id(old) != nil)
        }
        let empty = NSImage(size: NSSize(width: 640, height: 360))
        empty.lockFocus()
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 640, height: 360).fill()
        empty.unlockFocus()
        let blank = dir.appendingPathComponent("Screenshot 2026-12-25 at 11.00.00.png")
        try NSBitmapImageRep(data: empty.tiffRepresentation!)!.representation(
          using: .png, properties: [:])!.write(to: blank)
        let blankID = Disk.id(blank)
        for _ in 0..<80 where !renamed.contains(where: { $0.id == blankID }) {
          try await Task.sleep(for: .milliseconds(250))
        }
        print(
          "Blank renamed",
          renamed.contains { $0.id == blankID && $0.url.lastPathComponent.hasPrefix("landscape-") })
        for (index, label) in [
          "Calendar 2026\n1920 × 1080\nGarden Exhibition", "Payment card\n4111 1111 1111 1111",
        ].enumerated() {
          let example = NSImage(size: .init(width: 960, height: 480))
          example.lockFocus()
          NSColor.white.setFill()
          NSRect(x: 0, y: 0, width: 960, height: 480).fill()
          (label as NSString).draw(
            at: .init(x: 60, y: 140),
            withAttributes: [.font: NSFont.systemFont(ofSize: 48), .foregroundColor: NSColor.black])
          example.unlockFocus()
          let url = dir.appendingPathComponent("Screenshot 2026-12-25 at 11.10.0\(index).png")
          try NSBitmapImageRep(data: example.tiffRepresentation!)!.representation(
            using: .png, properties: [:])!.write(to: url)
          let id = Disk.id(url)
          for _ in 0..<120 where !shots.contains(where: { $0.id == id && $0.status != "Pending" }) {
            try await Task.sleep(for: .milliseconds(250))
          }
          if index == 0 {
            print("Ordinary numbers", renamed.contains { $0.id == id })
          } else {
            let matches = try db!.search("4111")
            print(
              "Card protected",
              Disk.id(url) == id && matches.isEmpty
                && review.contains {
                  $0.id == id && $0.text.isEmpty && $0.detail.isEmpty
                    && $0.suggestion.hasPrefix("Landscape ")
                })
          }
        }
        remove(f)
      } catch { print("Smoke test failed", error.localizedDescription) }
    }
  }
#endif
