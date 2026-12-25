import Foundation
import SQLite3

package let categories = [
  "code", "receipts", "chats", "documents", "design", "web", "photos", "other",
]
package struct Shot: Identifiable, Codable, Hashable {
  package let id: String, original: String, seen: Date
  package var url: URL
  package var status = "Pending", suggestion = "", detail = "", text = "", tags = [String](),
    source = "", reason = ""
  package var renamed: Date?, elapsed: Double?, previousStatus: String?
  package init(_ url: URL, id: String) {
    self.id = id
    self.url = url
    original = url.lastPathComponent
    seen = Date()
  }
  package var folder: String { url.deletingLastPathComponent().path }
}
package final class Library {
  private var db: OpaquePointer?
  package init(_ path: String) throws {
    guard sqlite3_open(path, &db) == SQLITE_OK else { throw CocoaError(.fileWriteUnknown) }
    try sql("PRAGMA secure_delete=ON")
    try sql("CREATE TABLE IF NOT EXISTS shots(id TEXT PRIMARY KEY, record TEXT)")
    try sql(
      "CREATE VIRTUAL TABLE IF NOT EXISTS search USING fts5(id UNINDEXED, name, tags, description, ocr)"
    )
    try sql("INSERT INTO search(search,rank) VALUES('secure-delete',1)")
  }
  deinit { sqlite3_close(db) }
  @discardableResult private func sql(_ query: String, _ values: [String] = []) throws -> [[String]]
  {
    var stmt: OpaquePointer?
    defer { sqlite3_finalize(stmt) }
    guard sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK else {
      throw CocoaError(.fileReadCorruptFile)
    }
    for (i, value) in values.enumerated() {
      guard
        sqlite3_bind_text(
          stmt, Int32(i + 1), value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
          == SQLITE_OK
      else { throw CocoaError(.fileWriteUnknown) }
    }
    var rows = [[String]]()
    while true {
      switch sqlite3_step(stmt) {
      case SQLITE_DONE: return rows
      case SQLITE_ROW:
        rows.append(
          (0..<sqlite3_column_count(stmt)).map { String(cString: sqlite3_column_text(stmt, $0)) })
      default: throw CocoaError(.fileWriteUnknown)
      }
    }
  }
  private func transaction(_ work: () throws -> Void) throws {
    try sql("BEGIN IMMEDIATE")
    do {
      try work()
      try sql("COMMIT")
    } catch {
      try? self.rollback()
      throw error
    }
  }
  private func rollback() throws { try sql("ROLLBACK") }
  package func save(_ shot: Shot) throws {
    var s = shot
    s.text = Privacy.safe(s.text)
    s.detail = Privacy.safe(s.detail)
    s.tags = s.tags.filter(categories.contains)
    try transaction {
      try sql(
        "INSERT OR REPLACE INTO shots VALUES(?,?)",
        [s.id, String(decoding: try JSONEncoder().encode(s), as: UTF8.self)])
      try sql("DELETE FROM search WHERE id=?", [s.id])
      let name = [s.url.lastPathComponent, s.original].map { value in
        let stamp = s.seen.formatted(.iso8601.year().month().day())
        let stem = value.replacingOccurrences(of: stamp, with: " ")
        // Split separators in the trusted timestamp format so collision suffixes remain searchable.
        if stem.range(
          of:
            #"(?i)^\s*[-_]?(landscape|portrait|square)[ _-]\d{2}h[ _-]\d{2}m[ _-]\d{2}s[-_ ]*(?:-\d{1,3})?\.[a-z]{3,4}$"#,
          options: .regularExpression) != nil
        {
          return Privacy.safe(
            stem.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " "))
        }
        return Privacy.safe(stem)
      }.joined(separator: " ")
      try sql(
        "INSERT INTO search VALUES(?,?,?,?,?)",
        [s.id, name, s.tags.joined(separator: " "), s.detail, s.text])
    }
  }
  package func all() throws -> [Shot] {
    try sql("SELECT record FROM shots").map {
      try JSONDecoder().decode(Shot.self, from: Data($0[0].utf8))
    }.sorted { $0.seen > $1.seen }
  }
  package func search(_ query: String) throws -> [(String, String)] {
    let terms = query.split { !$0.isLetter && !$0.isNumber }.prefix(32).map { "\"\($0)\"*" }.joined(
      separator: " AND ")
    guard !terms.isEmpty else { return [] }
    return try sql(
      "SELECT id,snippet(search,-1,'⟦','⟧','…',18) FROM search WHERE search MATCH ? ORDER BY bm25(search,0,6,4,2,1)",
      [terms]
    ).map { ($0[0], $0[1]) }
  }
  package func remove(_ id: String) throws {
    try transaction {
      try sql("DELETE FROM search WHERE id=?", [id])
      try sql("DELETE FROM shots WHERE id=?", [id])
    }
  }
  package func clear(indexOnly: Bool) throws {
    try transaction {
      try sql("DELETE FROM search")
      if indexOnly {
        for var s in try all() {
          s.text = ""
          s.detail = ""
          try sql(
            "UPDATE shots SET record=? WHERE id=?",
            [String(decoding: try JSONEncoder().encode(s), as: UTF8.self), s.id])
        }
      } else {
        try sql("DELETE FROM shots")
      }
    }
  }
}
