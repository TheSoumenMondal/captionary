import Foundation

package struct Folder: Codable, Identifiable {
  package var id = UUID(), path: String, bookmark: Data
  package var recursive = false, paused = false, watched = true
  package var baseline: Set<String> = []
  package init(_ url: URL, watched: Bool) throws {
    path = url.path
    self.watched = watched
    bookmark = try url.bookmarkData(
      options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
  }
}
package final class Access {
  package let url: URL
  package init(_ folder: inout Folder) throws {
    var stale = false
    let resolved = try URL(
      resolvingBookmarkData: folder.bookmark, options: [.withSecurityScope, .withoutUI],
      relativeTo: nil, bookmarkDataIsStale: &stale)
    guard resolved.startAccessingSecurityScopedResource() else {
      throw CocoaError(.fileReadNoPermission)
    }
    url = resolved
    folder.path = url.path
    if stale {
      folder.bookmark = try resolved.bookmarkData(
        options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
    }
  }
  deinit { url.stopAccessingSecurityScopedResource() }
}
