import CoreServices
import Foundation

package final class Watcher {
  private var stream: FSEventStreamRef?
  private let changed: @Sendable () -> Void
  package init?(_ root: URL, changed: @escaping @Sendable () -> Void) {
    self.changed = changed
    var context = FSEventStreamContext(
      version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil,
      copyDescription: nil)
    guard
      let stream = FSEventStreamCreate(
        nil,
        { _, info, _, _, _, _ in
          guard let info else { return }
          Unmanaged<Watcher>.fromOpaque(info).takeUnretainedValue().changed()
        }, &context, [root.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
        0.3,
        FSEventStreamCreateFlags(
          kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagWatchRoot))
    else { return nil }
    self.stream = stream
    FSEventStreamSetDispatchQueue(stream, .main)
    guard FSEventStreamStart(stream) else { return nil }
  }
  deinit {
    if let stream {
      FSEventStreamStop(stream)
      FSEventStreamInvalidate(stream)
      FSEventStreamRelease(stream)
    }
  }
}
extension Disk {
  package static let formats = ["png", "jpeg", "jpg", "heic", "tiff", "tif", "gif", "webp"]
  static let key = "com.soumen.Captionary.processed"
  package static func marked(_ url: URL) -> Bool {
    getxattr(url.path, key, nil, 0, 0, XATTR_NOFOLLOW) >= 0
  }
  package static func mark(_ url: URL) {
    var byte: UInt8 = 1
    _ = setxattr(url.path, key, &byte, 1, 0, XATTR_NOFOLLOW)
  }
  package static func capture(_ url: URL) -> Bool {
    getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, XATTR_NOFOLLOW) >= 0
      || url.lastPathComponent.range(
        of: #"(?i)^(screen ?shot|screen ?capture|cleanShot)[ _-]+\d{4}[-.]"#,
        options: .regularExpression) != nil
  }
  package static func source(_ url: URL) -> String {
    guard let item = MDItemCreate(nil, url.path as CFString),
      let apps = MDItemCopyAttribute(item, kMDItemCreator) as? String
    else { return "" }
    return Privacy.safe(apps)
  }
  package static func images(_ root: URL, recursive: Bool) -> [String: URL] {
    var files = [String: URL]()
    var options: FileManager.DirectoryEnumerationOptions = [
      .skipsHiddenFiles, .skipsPackageDescendants,
    ]
    if !recursive { options.insert(.skipsSubdirectoryDescendants) }
    if let list = FileManager.default.enumerator(
      at: root, includingPropertiesForKeys: nil, options: options)
    {
      for case let url as URL in list where formats.contains(url.pathExtension.lowercased()) {
        if let id = id(url) { files[id] = url }
      }
    }
    return files
  }
}
