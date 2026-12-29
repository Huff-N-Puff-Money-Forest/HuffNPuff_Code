import AppTrackingTransparency
import UIKit

/// Coordinates ATT authorization prompts using a block-based active-state observer.
@MainActor
final class TrackingConsentGate {
  private var pendingCallbacks: [(Int) -> Void] = []
  private var promptInFlight = false
  private var activeObserver: NSObjectProtocol?
  var onForegroundStatus: ((ATTrackingManager.AuthorizationStatus) -> Void)?

  func startObservingForeground() {
    guard activeObserver == nil else { return }
    activeObserver = NotificationCenter.default.addObserver(
      forName: UIApplication.didBecomeActiveNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      Task { @MainActor in
        guard let self = self else { return }
        self.onForegroundStatus?(ATTrackingManager.trackingAuthorizationStatus)
        self.pumpQueueIfReady()
      }
    }
  }

  deinit {
    if let observer = activeObserver {
      NotificationCenter.default.removeObserver(observer)
    }
  }

  func enqueueRequest(_ completion: @escaping (Int) -> Void) {
    pendingCallbacks.append(completion)
    pumpQueueIfReady()
  }

  private func pumpQueueIfReady() {
    guard !pendingCallbacks.isEmpty, !promptInFlight else { return }
    let current = ATTrackingManager.trackingAuthorizationStatus
    if current != .notDetermined {
      ShellTrace.emit("[att] Reusing cached authorization decision")
      deliverAll(current)
      return
    }
    guard UIApplication.shared.applicationState == .active else {
      ShellTrace.emit("[att] Deferring consent prompt until app is active")
      return
    }
    promptInFlight = true
    ShellTrace.emit("[att] Presenting system ATT prompt")
    ATTrackingManager.requestTrackingAuthorization { [weak self] resolved in
      DispatchQueue.main.async {
        guard let self = self else { return }
        self.promptInFlight = false
        if resolved == .notDetermined && UIApplication.shared.applicationState != .active {
          ShellTrace.emit("[att] Prompt interrupted while inactive; waiting for foreground")
          return
        }
        self.deliverAll(resolved)
      }
    }
  }

  private func deliverAll(_ status: ATTrackingManager.AuthorizationStatus) {
    let callbacks = pendingCallbacks
    pendingCallbacks.removeAll()
    let raw = Int(status.rawValue)
    callbacks.forEach { $0(raw) }
  }
}
