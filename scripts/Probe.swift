import FoundationModels
import SwiftUI

@Observable class Status { var message = "Testing local image input" }
@main struct Probe: App {
  let status = Status()
  var body: some Scene {
    WindowGroup {
      Text(status.message).padding().task {
        let c = CGContext(
          data: nil, width: 512, height: 512, bitsPerComponent: 8, bytesPerRow: 0,
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(NSColor.systemBlue.cgColor)
        c.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
        print(status.message, SystemLanguageModel.default.availability)
        do {
          let p = Prompt {
            "What color is the square?"
            Attachment(c.makeImage()!)
          }
          _ = try await LanguageModelSession(model: SystemLanguageModel.default).respond(to: p)
          print("Image response received")
        } catch { print(error) }
        NSApp.terminate(nil)
      }
    }
  }
}
