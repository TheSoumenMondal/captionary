import AppKit
import CaptionaryCore
import Foundation

func check(
  _ ok: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String = "",
  _ line: Int = #line
) throws {
  if try !ok() {
    let detail = message()
    fatalError("Failed at line \(line)\(detail.isEmpty ? "" : ": \(detail)")")
  }
}
let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: dir) }
let style = Style()
try check(style.name(".. A:/ Hello 🥹\n World") == "a-hello-world")
for value in [
  "4111 1111 1111 1111", "password: example", "OTP 193827", "sk-testexample", "123-45-6789",
  "ＡＰＩ key foo",
] {
  try check(Privacy.risky(value))
  try check(style.name(value) == "screenshot")
}
let file = dir.appendingPathComponent("original.PNG")
try Data([1]).write(to: file)
let id = Disk.id(file)!
try Data([2]).write(to: dir.appendingPathComponent("copy.PNG"))
let moved = try Disk.move(file, id: id, stem: "copy")
try check(moved.lastPathComponent == "copy-2.PNG" && Disk.id(moved) == id)
try check(Data(contentsOf: dir.appendingPathComponent("copy.PNG")) == Data([2]))
let db = try Library(":memory:")
var item = Shot(moved, id: id)
item.text = "visible only in pixels"
item.detail = "4111111111111111"
try db.save(item)
try check(db.search("pixels").first?.1.contains("⟦pixels⟧") == true)
try check(db.search("4111").isEmpty)
try check(db.all()[0].detail.isEmpty)
try db.clear(indexOnly: true)
try check(db.search("pixels").isEmpty && db.all().count == 1)
try db.remove(id)
try check(db.all().isEmpty && FileManager.default.fileExists(atPath: moved.path))
print("Safety and database tests passed")
actor Mock: Captioning {
  var calls = 0
  func caption(_ image: CGImage, excerpt: String) async throws -> Caption {
    calls += 1
    if calls == 1 { throw CocoaError(.fileReadUnknown) }
    try check(excerpt.isEmpty)
    return Caption("Blue test square", "A blue square.", ["design"], false)
  }
}
let mock = Mock()
let pic = dir.appendingPathComponent("Screenshot 2026-12-25 at 10.00.00.png")
let context = CGContext(
  data: nil, width: 500, height: 500, bitsPerComponent: 8, bytesPerRow: 0,
  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
context.setFillColor(NSColor.blue.cgColor)
context.fill(CGRect(x: 0, y: 0, width: 500, height: 500))
let blank = dir.appendingPathComponent("blank.png")
try NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
  .write(to: blank)
let plain = await Pipeline(mock).run(Shot(blank, id: Disk.id(blank)!), contentTitles: true) { _ in }
try check(plain.status == "Ready" && plain.suggestion.hasPrefix("Square ") && plain.reason.isEmpty)
let callsBeforeImage = await mock.calls
try check(callsBeforeImage == 0)
var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(secondsFromGMT: 0)!
let capture = CaptureTitle.make(
  width: 800, height: 450, date: Date(timeIntervalSince1970: 34950), calendar: calendar)
try check(style.name(capture) == "landscape-09h-42m-30s")
try check(!Privacy.risky(style.name(capture) + ".png"))
context.setFillColor(NSColor.white.cgColor)
context.fill(CGRect(x: 0, y: 0, width: 200, height: 300))
try NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
  .write(to: pic)
try check(Disk.capture(pic))
let distributed = Pipeline.context(
  "Start " + String(repeating: "photos ", count: 250) + "Middle "
    + String(repeating: "beach ", count: 250) + "End")
try check(
  distributed.count <= 900 && distributed.hasPrefix("Start") && distributed.contains("Middle")
    && distributed.hasSuffix("End"))
let output = await Pipeline(mock).run(Shot(pic, id: Disk.id(pic)!)) { _ in }
try check(
  output.suggestion == "Blue test square",
  "status=\(output.status) suggestion='\(output.suggestion)' reason='\(output.reason)'")
let metadata = await Pipeline(mock).run(Shot(pic, id: Disk.id(pic)!), contentTitles: false) { _ in }
try check(metadata.suggestion.hasPrefix("Square ") && metadata.detail == "A blue square.")
print("Blank and capture naming tests passed")
Disk.mark(pic)
try check(Disk.marked(pic))
print("Pipeline retry and screenshot tests passed")

var custom = Style()
custom.format = "Title Case"
custom.date = "Suffix"
custom.limit = 30
try check(custom.name("summer garden concert").count <= 30)
custom.format = "Underscores"
custom.date = "None"
try check(custom.name("two words") == "two_words")
try check(Privacy.safe("botanical-garden-orchid-exhibition.png").contains("orchid"))
try check(Privacy.risky("4111·1111·1111·1111"))
let other = dir.appendingPathComponent("copy.PNG")
do {
  _ = try Disk.move(other, id: id, stem: "wrong-file")
  fatalError("Identity guard failed")
} catch {}
let oldName = try Disk.move(moved, id: id, stem: "original")
try check(oldName == file && Data(contentsOf: file) == Data([1]))
let privateURL = dir.appendingPathComponent("4111111111111111.png")
var sensitive = Shot(privateURL, id: "private")
sensitive.detail = "sk-test-example"
sensitive.text = "4111-1111-1111-1111"
sensitive.tags = ["design", "4111111111111111"]
try db.save(sensitive)
try check(db.search("4111").isEmpty && db.search("example").isEmpty)
try check(db.all().first?.text == "")
try check(db.search("design").count == 1)
let persistent = dir.appendingPathComponent("test.db").path
do {
  let first = try Library(persistent)
  try first.save(item)
}
let reopened = try Library(persistent)
try check(reopened.all().count == 1 && reopened.search("pixels").count == 1)
print("Naming, identity, redaction and persistence tests passed")

for ordinary in [
  "Dec 25, 2026 at 10:15", "1920 × 1080", "Text 12:20\nCPU 45%\nRAM 32 GB\nBuild 2026",
  "Forgot password?", "Pin this message", "Updated 2025-12-10", "Version 27.3.1",
  "Open 12 windows 345 items 679 files 4321 rows",
] {
  try check(!Privacy.requiresReview(ordinary))
}
for secret in [
  "password: example", "4111 1111 1111 1111", "4111\n1111\n1111\n1111", "123-45-6789", "OTP 172934",
  "sk-testexample", "API key: example", "verification code 1234", "A1234567",
] {
  try check(Privacy.requiresReview(secret))
  try check(Privacy.searchable(secret).isEmpty)
}
try check(Privacy.searchable("Garden Calendar 2026\nOrchid exhibition").contains("Orchid"))
try check(!Privacy.searchable("Order 398201").contains("398201"))
try check(!Privacy.searchable("Password\nexample").contains("example"))
print("Privacy classification and safe indexing tests passed")
let legacy = dir.appendingPathComponent("private-screenshot-2.png")
try FileManager.default.copyItem(at: blank, to: legacy)
var record = Shot(legacy, id: Disk.id(legacy)!)
try check(!CaptureTitle.isLegacy(record))
record.renamed = Date()
record.status = "Renamed"
let proposal = CaptureTitle.replacement(record)
try check(proposal?.suggestion.hasPrefix("Square ") == true && Disk.id(legacy) == record.id)
try check(proposal?.text == record.text && proposal?.detail == record.detail)
print("Legacy preview preserved the original file and index fields")
