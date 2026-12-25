import Sparkle
import SwiftUI

extension Model {
  var hasPendingWork: Bool {
    active != nil || !jobs.isEmpty || showBatch || preparingNames || !proposals.isEmpty
      || !editing.isEmpty || !deleting.isEmpty
  }
}

enum UpdateStatus: Equatable {
  case idle, checking, upToDate
  case available(String)
  case downloading, verifying, restarting
  case failed(String)

  var title: String {
    switch self {
    case .idle: "Check for Updates"
    case .checking: "Checking…"
    case .upToDate: "Up to date"
    case .available: "Update & Restart"
    case .downloading: "Downloading…"
    case .verifying: "Preparing…"
    case .restarting: "Restarting…"
    case .failed: "Try Again"
    }
  }

  var busy: Bool {
    switch self {
    case .checking, .downloading, .verifying, .restarting: true
    default: false
    }
  }
}

// Sparkle owns verification, the sandbox installer service, and relaunch.
// The sidebar supplies the user decisions for this manual-only update flow.
@MainActor @Observable final class UpdateDriver: NSObject, SPUUserDriver {
  private(set) var status: UpdateStatus = .idle
  @ObservationIgnored private weak var model: Model?
  @ObservationIgnored private var reset: Task<Void, Never>?
  @ObservationIgnored private var choice: ((SPUUserUpdateChoice) -> Void)?
  @ObservationIgnored private var started = false

  init(model: Model) { self.model = model }

  func check() {
    guard let model, !status.busy, choice == nil else { return }
    reset?.cancel()
    do {
      if !started {
        try model.sparkle.start()
        started = true
      }
      status = .checking
      model.sparkle.checkForUpdates()
    } catch {
      status = .failed(error.localizedDescription)
    }
  }

  func install() {
    guard model?.hasPendingWork == false, let choice else { return }
    self.choice = nil
    status = .downloading
    choice(.install)
  }

  func later() {
    guard let choice else { return }
    self.choice = nil
    status = .idle
    choice(.dismiss)
  }

  func show(
    _ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void
  ) {
    reply(SUUpdatePermissionResponse(automaticUpdateChecks: false, sendSystemProfile: false))
  }

  func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
    status = .checking
  }

  func showUpdateFound(
    with item: SUAppcastItem, state: SPUUserUpdateState,
    reply: @escaping (SPUUserUpdateChoice) -> Void
  ) {
    guard item.signingValidationStatus == .succeeded, !item.isInformationOnlyUpdate else {
      status = .failed("No verified in-app update is available. Check GitHub Releases.")
      reply(.dismiss)
      return
    }
    choice = reply
    status = .available(item.displayVersionString)
  }

  func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
    defer { acknowledgement() }
    let reason = (error as NSError).userInfo[SPUNoUpdateFoundReasonKey] as? Int32
    guard
      reason == SPUNoUpdateFoundReason.onLatestVersion.rawValue
        || reason == SPUNoUpdateFoundReason.onNewerThanLatestVersion.rawValue
    else {
      status = .failed((error as NSError).localizedRecoverySuggestion ?? error.localizedDescription)
      return
    }
    status = .upToDate
    reset = Task { [weak self] in
      try? await Task.sleep(for: .seconds(3))
      guard !Task.isCancelled, self?.status == .upToDate else { return }
      self?.status = .idle
    }
  }

  func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
    choice = nil
    status = .failed(error.localizedDescription)
    acknowledgement()
  }

  func showDownloadInitiated(cancellation: @escaping () -> Void) { status = .downloading }
  func showDownloadDidStartExtractingUpdate() { status = .verifying }
  func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
    // A new screenshot or edit can arrive while the update downloads.
    guard model?.hasPendingWork == false else {
      status = .failed("Finish the current work before restarting.")
      reply(.skip)
      return
    }
    status = .restarting
    reply(.install)
  }

  func showInstallingUpdate(
    withApplicationTerminated applicationTerminated: Bool,
    retryTerminatingApplication: @escaping () -> Void
  ) {
    status = .restarting
  }

  func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
    acknowledgement()
  }

  func dismissUpdateInstallation() {
    choice = nil
    if status.busy && status != .restarting { status = .idle }
  }

  // The compact sidebar uses an indeterminate indicator and no remote release notes.
  func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {}
  func showDownloadDidReceiveData(ofLength length: UInt64) {}
  func showExtractionReceivedProgress(_ progress: Double) {}
  func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
  func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}
}

struct UpdateControl: View {
  let m: Model

  var body: some View {
    let driver = m.updates
    let status = driver.status
    VStack(spacing: 6) {
      if case .available(let version) = status {
        Text(
          m.hasPendingWork ? "Finish your work to restart." : "Captionary \(version) is available"
        )
        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        Button(action: driver.install) {
          Label(status.title, systemImage: "arrow.clockwise")
            .frame(maxWidth: .infinity).padding(.vertical, 3)
        }
        .disabled(m.hasPendingWork)
        Button("Later", action: driver.later).buttonStyle(.link).font(.caption)
      } else {
        Button(action: driver.check) {
          HStack(spacing: 7) {
            if status.busy {
              ProgressView().controlSize(.small).frame(width: 14)
            } else {
              Image(systemName: status == .upToDate ? "checkmark.circle" : "arrow.down.circle")
            }
            Text(status.title).lineLimit(1)
          }
          .frame(maxWidth: .infinity).padding(.vertical, 3)
        }
        .disabled(status.busy)
        if case .failed(let message) = status {
          Text(message).font(.caption).foregroundStyle(.secondary)
            .multilineTextAlignment(.center).lineLimit(4).help(message)
          Link(
            "GitHub Releases",
            destination: URL(
              string: "https://github.com/TheSoumenMondal/captionary/releases/latest")!
          )
          .font(.caption)
        }
      }
    }
    .buttonStyle(.bordered)
    .padding(.horizontal, 10)
    .padding(.top, 7)
    .padding(.bottom, 8)
  }
}
