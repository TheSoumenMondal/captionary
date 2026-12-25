import CryptoKit
import Foundation
import SwiftUI

private struct GitHubRelease: Decodable, Sendable {
  struct Asset: Decodable, Sendable {
    let name: String
    let browserDownloadURL: URL

    enum CodingKeys: String, CodingKey {
      case name
      case browserDownloadURL = "browser_download_url"
    }
  }

  let tagName: String
  let prerelease: Bool
  let assets: [Asset]

  enum CodingKeys: String, CodingKey {
    case tagName = "tag_name"
    case prerelease
    case assets
  }
}

enum UpdateStatus: Equatable {
  case idle
  case checking
  case downloading
  case upToDate
  case installerOpened(String)
  case failed(String)

  var isBusy: Bool {
    self == .checking || self == .downloading
  }

  var title: String {
    switch self {
    case .idle: "Check for Updates"
    case .checking: "Checking for Updates…"
    case .downloading: "Downloading Update…"
    case .upToDate: "Up to date"
    case .installerOpened: "Installer Opened"
    case .failed: "Update Check Failed"
    }
  }

  var detail: String {
    switch self {
    case .idle: "Check GitHub for the latest Captionary release."
    case .checking: "Looking for a newer Captionary release…"
    case .downloading: "Verifying and downloading the installer…"
    case .upToDate: "You're using the latest version of Captionary. Returning to Check for Updates…"
    case .installerOpened(let version):
      "Captionary \(version) is open. Quit Captionary, then drag it to Applications and choose Replace."
    case .failed(let message): message
    }
  }

  var symbol: String {
    switch self {
    case .idle: "arrow.down.circle"
    case .checking, .downloading: "arrow.triangle.2.circlepath"
    case .upToDate: "checkmark.circle"
    case .installerOpened: "checkmark.circle.fill"
    case .failed: "exclamationmark.triangle"
    }
  }
}

extension Model {
  func scheduleUpdateReset() {
    updateResetTask?.cancel()
    updateResetTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .seconds(3))
      guard !Task.isCancelled else { return }
      self?.updateStatus = .idle
      self?.updateResetTask = nil
    }
  }

  func checkForUpdates() {
    guard !updateStatus.isBusy else { return }
    updateResetTask?.cancel()
    updateResetTask = nil
    updateStatus = .checking
    updateTask = Task { [weak self] in
      await self?.performUpdateCheck()
    }
  }

  private func performUpdateCheck() async {
    do {
      let release = try await latestRelease()
      let currentVersion =
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
      guard !release.prerelease, isNewer(release.tagName, than: currentVersion) else {
        updateStatus = .upToDate
        scheduleUpdateReset()
        updateTask = nil
        return
      }

      let dmgName = "Captionary-\(release.tagName)-arm64.dmg"
      guard let dmgAsset = release.assets.first(where: { $0.name == dmgName }),
        let checksumAsset = release.assets.first(where: { $0.name == "SHA256SUMS.txt" }),
        dmgAsset.browserDownloadURL.host == "github.com",
        checksumAsset.browserDownloadURL.host == "github.com"
      else {
        throw UpdateError.missingAssets
      }

      updateStatus = .downloading
      let checksumText = try await downloadText(from: checksumAsset.browserDownloadURL)
      guard let expectedHash = checksum(for: dmgName, in: checksumText) else {
        throw UpdateError.missingChecksum
      }
      let downloadedURL = try await downloadFile(from: dmgAsset.browserDownloadURL)
      guard try sha256(of: downloadedURL) == expectedHash else {
        try? FileManager.default.removeItem(at: downloadedURL)
        throw UpdateError.checksumMismatch
      }

      let downloadsURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
      try FileManager.default.createDirectory(
        at: downloadsURL, withIntermediateDirectories: true)
      var destination = downloadsURL.appendingPathComponent(dmgName)
      if FileManager.default.fileExists(atPath: destination.path) {
        if try sha256(of: destination) == expectedHash {
          try? FileManager.default.removeItem(at: downloadedURL)
        } else {
          let safeHash = String(expectedHash.prefix(8))
          destination = downloadsURL.appendingPathComponent(
            "Captionary-\(release.tagName)-arm64-\(safeHash).dmg")
          try FileManager.default.moveItem(at: downloadedURL, to: destination)
        }
      } else {
        try FileManager.default.moveItem(at: downloadedURL, to: destination)
      }

      guard NSWorkspace.shared.open(destination) else {
        throw UpdateError.cannotOpenInstaller
      }
      updateStatus = .installerOpened(
        release.tagName.hasPrefix("v") ? String(release.tagName.dropFirst()) : release.tagName)
      scheduleUpdateReset()
    } catch is CancellationError {
      updateStatus = .idle
    } catch {
      updateStatus = .failed(error.localizedDescription)
    }
    updateTask = nil
  }

  private func latestRelease() async throws -> GitHubRelease {
    let url = URL(
      string: "https://api.github.com/repos/TheSoumenMondal/captionary/releases/latest")!
    var request = URLRequest(url: url)
    request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
    request.setValue("Captionary macOS updater", forHTTPHeaderField: "User-Agent")
    request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
    let (data, response) = try await URLSession.shared.data(for: request)
    try validate(response)
    return try JSONDecoder().decode(GitHubRelease.self, from: data)
  }

  private func downloadText(from url: URL) async throws -> String {
    let (data, response) = try await URLSession.shared.data(from: url)
    try validate(response)
    guard let text = String(data: data, encoding: .utf8) else {
      throw UpdateError.invalidChecksumFile
    }
    return text
  }

  private func downloadFile(from url: URL) async throws -> URL {
    let (file, response) = try await URLSession.shared.download(from: url)
    try validate(response)
    return file
  }

  private func validate(_ response: URLResponse) throws {
    guard let response = response as? HTTPURLResponse,
      (200..<300).contains(response.statusCode)
    else { throw UpdateError.httpFailure }
  }

  private func checksum(for filename: String, in text: String) -> String? {
    for line in text.split(whereSeparator: \.isNewline) {
      let fields = line.split(whereSeparator: \.isWhitespace)
      guard fields.count >= 2,
        fields[fields.count - 1].trimmingCharacters(in: CharacterSet(charactersIn: "*")) == filename
      else { continue }
      let hash = String(fields[0]).lowercased()
      guard hash.count == 64, hash.allSatisfy(\.isHexDigit) else { return nil }
      return hash
    }
    return nil
  }

  private func sha256(of url: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    var hasher = SHA256()
    while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
      hasher.update(data: chunk)
    }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
  }

  private func isNewer(_ candidate: String, than current: String) -> Bool {
    func parse(_ version: String) -> (components: [Int], prerelease: Bool)? {
      let normalized = version.hasPrefix("v") ? String(version.dropFirst()) : version
      let core = normalized.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
      guard let versionCore = core.first else { return nil }
      let components = versionCore.split(separator: ".")
      let numbers = components.compactMap { Int($0) }
      guard !numbers.isEmpty, numbers.count == components.count else {
        return nil
      }
      return (numbers, core.count > 1)
    }
    guard let new = parse(candidate), let old = parse(current) else { return false }
    for index in 0..<max(new.components.count, old.components.count) {
      let newPart = index < new.components.count ? new.components[index] : 0
      let oldPart = index < old.components.count ? old.components[index] : 0
      if newPart != oldPart { return newPart > oldPart }
    }
    return old.prerelease && !new.prerelease
  }
}

private enum UpdateError: LocalizedError {
  case missingAssets
  case missingChecksum
  case invalidChecksumFile
  case checksumMismatch
  case httpFailure
  case cannotOpenInstaller

  var errorDescription: String? {
    switch self {
    case .missingAssets:
      "The latest release is missing its Apple Silicon installer or checksum file."
    case .missingChecksum:
      "The release checksum file does not contain a valid checksum for the installer."
    case .invalidChecksumFile: "The release checksum file could not be read."
    case .checksumMismatch:
      "The downloaded installer failed its SHA-256 integrity check and was discarded."
    case .httpFailure:
      "GitHub could not be reached or returned an unsuccessful response. Check your internet connection and try again."
    case .cannotOpenInstaller:
      "The installer downloaded successfully, but macOS could not open it. Find it in Downloads and open it manually."
    }
  }
}

struct UpdateControl: View {
  @Bindable var m: Model

  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      Button(action: m.checkForUpdates) {
        HStack(spacing: 7) {
          if m.updateStatus.isBusy {
            ProgressView().controlSize(.small).frame(width: 14)
          } else {
            Image(systemName: m.updateStatus.symbol).frame(width: 14)
          }
          Text(m.updateStatus.title).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 3)
      }
      .buttonStyle(.bordered)
      .controlSize(.regular)
      .disabled(m.updateStatus.isBusy)
      .help(m.updateStatus.detail)
      .accessibilityHint(m.updateStatus.detail)

      switch m.updateStatus {
      case .failed:
        Text(m.updateStatus.detail)
          .font(.caption2)
          .foregroundStyle(.red)
          .lineLimit(3)
          .padding(.horizontal, 11)
      case .installerOpened:
        Text(m.updateStatus.detail)
          .font(.caption2)
          .foregroundStyle(.secondary)
          .lineLimit(3)
          .padding(.horizontal, 11)
      default:
        EmptyView()
      }
    }
    .padding(.horizontal, 10)
    .padding(.top, 7)
    .padding(.bottom, 8)
  }

}
