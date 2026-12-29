import AppTrackingTransparency
import FacebookCore
import UIKit

struct MetaEventRecord {
  enum Kind {
    case revenue
    case signal
  }

  let kind: Kind
  let eventName: String
  let amount: Double
  let isoCurrency: String

  static func parse(from payload: [String: Any]) -> MetaEventRecord? {
    guard let action = payload["action"] as? String else { return nil }
    let kind: Kind
    if action == "trackRevenue" {
      kind = .revenue
    } else if action == "trackSignal" {
      kind = .signal
    } else {
      return nil
    }
    guard let eventName = payload["event"] as? String, !eventName.isEmpty,
          let amountNum = payload["amount"] as? NSNumber, amountNum.doubleValue.isFinite,
          let isoCurrency = payload["isoCurrency"] as? String else {
      return nil
    }
    if kind == .revenue && isoCurrency.isEmpty {
      return nil
    }
    return MetaEventRecord(
      kind: kind,
      eventName: eventName,
      amount: amountNum.doubleValue,
      isoCurrency: isoCurrency
    )
  }
}

/// Encapsulates FacebookCore configuration, ATT consent syncing, and event dispatch.
@MainActor
final class MetaEventAdapter {
  private var launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  private(set) var isActivated = false

  func storeLaunchOptions(_ options: [UIApplication.LaunchOptionsKey: Any]?) {
    launchOptions = options
  }

  func configure(appId: String, clientToken: String) {
    guard !isActivated else {
      ShellTrace.emit("[meta] SDK already active")
      return
    }
    Settings.shared.appID = appId
    Settings.shared.clientToken = clientToken
    _ = ApplicationDelegate.shared.application(
      UIApplication.shared,
      didFinishLaunchingWithOptions: launchOptions
    )
    syncConsent(ATTrackingManager.trackingAuthorizationStatus)
    isActivated = true
    AppEvents.shared.activateApp()
    ShellTrace.emit("[meta] SDK activated")
  }

  func syncConsent(_ status: ATTrackingManager.AuthorizationStatus) {
    guard isActivated || Settings.shared.appID != nil else { return }
    let granted = (status == .authorized)
    Settings.shared.isAdvertiserIDCollectionEnabled = granted
    if #unavailable(iOS 17.0) {
      Settings.shared.isAdvertiserTrackingEnabled = granted
    }
  }

  func forward(_ record: MetaEventRecord) {
    guard isActivated else {
      ShellTrace.emit("[meta] Skipped event; SDK inactive")
      return
    }
    switch record.kind {
    case .revenue:
      AppEvents.shared.logPurchase(amount: record.amount, currency: record.isoCurrency)
      ShellTrace.emit("[meta] Dispatched revenue event")
    case .signal:
      let params: [AppEvents.ParameterName: Any] =
        record.isoCurrency.isEmpty ? [:] : [.currency: record.isoCurrency]
      AppEvents.shared.logEvent(
        AppEvents.Name(rawValue: record.eventName),
        valueToSum: record.amount,
        parameters: params
      )
      ShellTrace.emit("[meta] Dispatched standard/custom signal")
    }
  }
}
