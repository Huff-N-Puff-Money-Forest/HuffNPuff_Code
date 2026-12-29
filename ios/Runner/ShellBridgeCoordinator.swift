import Flutter
import UIKit

enum ShellTrace {
  static let isEnabled =
    Bundle.main.object(forInfoDictionaryKey: "HnpVerboseLog") as? Bool ?? false
  private static let bootUptime = ProcessInfo.processInfo.systemUptime

  static func emit(_ text: String) {
    guard isEnabled else { return }
    let ms = Int((ProcessInfo.processInfo.systemUptime - bootUptime) * 1000)
    NSLog("[hnp-shell] [ios +%ldms] %@", ms, text)
  }
}

/// Primary iOS native bridge coordinating IPC routes, ATT, Meta SDK, and overlays.
@MainActor
final class ShellBridgeCoordinator: NSObject {
  private typealias RouteAction = (
    [String: Any],
    @escaping FlutterResult,
    UIViewController?
  ) -> Void

  private let consentGate = TrackingConsentGate()
  private let metaAdapter = MetaEventAdapter()
  private let sceneOverlay = SceneOverlayWindow()
  private var ipcChannel: FlutterMethodChannel?
  private var pluginRegistrar: FlutterPluginRegistrar?
  private lazy var routes: [String: RouteAction] = [
    "fetchHostEnv": { [weak self] _, reply, _ in
      guard let self = self else { return }
      ShellTrace.emit("[shell] Building host env snapshot")
      reply(self.collectHostEnvironment())
    },
    "askTrackingConsent": { [weak self] _, reply, _ in
      self?.consentGate.enqueueRequest { status in reply(status) }
    },
    "bootMetaSdk": { [weak self] args, reply, _ in
      self?.handleBootMeta(args: args, reply: reply)
    },
    "openModalBrowser": { [weak self] args, reply, presenter in
      self?.handleModalBrowser(args: args, reply: reply, presenter: presenter)
    },
    "showOverlayBrowser": { [weak self] args, reply, presenter in
      self?.handleOverlayBrowser(args: args, reply: reply, presenter: presenter)
    },
    "closeOverlayBrowser": { [weak self] args, reply, _ in
      if let token = args["token"] as? String {
        self?.sceneOverlay.detach(token: token)
      }
      reply(nil)
    },
  ]

  func attachLaunchOptions(_ launchOptions: [UIApplication.LaunchOptionsKey: Any]?) {
    metaAdapter.storeLaunchOptions(launchOptions)
    consentGate.onForegroundStatus = { [weak self] status in
      self?.metaAdapter.syncConsent(status)
    }
    consentGate.startObservingForeground()
  }

  func bindEngine(_ registry: FlutterPluginRegistry) {
    guard ipcChannel == nil else { return }
    guard let registrar = registry.registrar(forPlugin: "hnp.native/shell_bridge") else {
      return
    }
    let ch = FlutterMethodChannel(
      name: "hnp.native/shell_bridge",
      binaryMessenger: registrar.messenger()
    )
    ipcChannel = ch
    pluginRegistrar = registrar
    sceneOverlay.onTeardown = { [weak self] token in
      self?.ipcChannel?.invokeMethod("onOverlayDismissed", arguments: token)
    }
    ch.setMethodCallHandler { [weak self] call, reply in
      guard let self = self else {
        reply(FlutterError(code: "bridge_gone", message: "Bridge unavailable.", details: nil))
        return
      }
      guard let action = self.routes[call.method] else {
        reply(FlutterMethodNotImplemented)
        return
      }
      let args = call.arguments as? [String: Any] ?? [:]
      action(args, reply, registrar.viewController)
    }
  }

  private func handleBootMeta(args: [String: Any], reply: @escaping FlutterResult) {
    guard let appId = args["metaAppId"] as? String, !appId.isEmpty,
          let token = args["metaClientToken"] as? String, !token.isEmpty else {
      reply(FlutterError(code: "bad_meta_creds", message: "Missing Meta credentials.", details: nil))
      return
    }
    metaAdapter.configure(appId: appId, clientToken: token)
    reply(nil)
  }

  private func handleModalBrowser(
    args: [String: Any],
    reply: @escaping FlutterResult,
    presenter: UIViewController?
  ) {
    guard let url = OverlayWebViewController.parseSafeWebURL(args["targetUrl"]) else {
      reply(FlutterError(code: "bad_url", message: "Expected an HTTP(S) URL.", details: nil))
      return
    }
    guard let presenter = presenter, resolveHostWindow(from: presenter) != nil else {
      reply(FlutterError(code: "no_window", message: "No active window.", details: nil))
      return
    }
    guard presenter.presentedViewController == nil else {
      reply(FlutterError(code: "presenter_busy", message: "Another sheet is active.", details: nil))
      return
    }
    let allowDismiss = args["allowDismiss"] as? Bool ?? true
    let modalTitle = (args["title"] as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let localAssetPath = (args["localAssetPath"] as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let fallbackProvider: (() -> String?)? = localAssetPath.isEmpty
      ? nil
      : { [weak self] in
        self?.loadBundledAssetHtml(localAssetPath)
      }
    let vc = OverlayWebViewController(
      url: url,
      appearance: OverlayAppearance(modalDismissable: allowDismiss),
      modalTitle: modalTitle,
      fallbackHtmlProvider: fallbackProvider
    )
    presenter.present(vc, animated: true) { reply(nil) }
  }

  private func loadBundledAssetHtml(_ localAssetPath: String) -> String? {
    guard !localAssetPath.isEmpty,
          !localAssetPath.contains(".."),
          let registrar = pluginRegistrar else {
      return nil
    }
    let key = registrar.lookupKey(forAsset: localAssetPath)
    if let path = Bundle.main.path(forResource: key, ofType: nil),
       let html = try? String(contentsOfFile: path, encoding: .utf8),
       !html.isEmpty {
      return html
    }
    return nil
  }

  private func handleOverlayBrowser(
    args: [String: Any],
    reply: @escaping FlutterResult,
    presenter: UIViewController?
  ) {
    guard let url = OverlayWebViewController.parseSafeWebURL(args["targetUrl"]) else {
      reply(FlutterError(code: "bad_url", message: "Expected an HTTP(S) URL.", details: nil))
      return
    }
    guard let presenter = presenter, let hostWindow = resolveHostWindow(from: presenter) else {
      reply(FlutterError(code: "no_window", message: "No active window.", details: nil))
      return
    }
    guard let appearance = OverlayAppearance(rawDictionary: args["options"]),
          let script = args["injectedJs"] as? String,
          let token = args["token"] as? String, !token.isEmpty else {
      reply(FlutterError(code: "bad_options", message: "Invalid overlay options.", details: nil))
      return
    }
    if sceneOverlay.activeToken == token {
      reply(nil)
      return
    }
    let vc = OverlayWebViewController(
      url: url,
      appearance: appearance,
      injectedScript: script
    ) { [weak self] packet, requestedURL in
      guard self?.sceneOverlay.activeToken == token else { return }
      self?.ipcChannel?.invokeMethod("onWebBridgeEvent", arguments: packet) { response in
        guard self?.sceneOverlay.activeToken == token,
              let command = response as? [String: Any] else { return }
        self?.executeNativeDirective(command, requestedURL: requestedURL)
      }
    }
    guard sceneOverlay.attach(vc, above: hostWindow, token: token) else {
      reply(FlutterError(code: "overlay_busy", message: "Unable to mount overlay.", details: nil))
      return
    }
    reply(nil)
  }

  private func executeNativeDirective(_ directive: [String: Any], requestedURL: URL?) {
    if directive["action"] as? String == "launchExternal" {
      guard let target = OverlayWebViewController.parseSafeWebURL(directive["target"]),
            target == requestedURL else {
        ShellTrace.emit("[js] Rejected mismatched external URL")
        return
      }
      UIApplication.shared.open(target, options: [:]) { ok in
        ShellTrace.emit("[js] External open result=\(ok)")
      }
      return
    }
    if let record = MetaEventRecord.parse(from: directive) {
      metaAdapter.forward(record)
    }
  }

  private func resolveHostWindow(from controller: UIViewController) -> UIWindow? {
    var cursor: UIViewController? = controller
    while let node = cursor {
      if let win = node.viewIfLoaded?.window { return win }
      cursor = node.presentedViewController
    }
    return nil
  }

  private func collectHostEnvironment() -> [String: String] {
    let tz = TimeZone.autoupdatingCurrent
    let lang = Locale.preferredLanguages.first ?? Locale.current.identifier
    var env: [String: String] = [
      "language": lang,
      "region": Locale(identifier: lang).regionCode ?? Locale.current.regionCode ?? "",
      "timezone": tz.identifier,
      "offsetMinutes": String(tz.secondsFromGMT() / 60),
      "HnpVerboseLog": String(ShellTrace.isEnabled),
    ]
    let plistKeys = [
      "HnpPatchEndpoint",
      "HnpPreviewTarget",
      "HnpPolicyLink",
      "FacebookAppID",
      "FacebookClientToken",
    ]
    for key in plistKeys {
      env[key] = Bundle.main.object(forInfoDictionaryKey: key) as? String
    }
    if let bid = Bundle.main.bundleIdentifier,
       let domain = UserDefaults.standard.persistentDomain(forName: bid) {
      for (k, v) in domain where k.hasPrefix("hnp_legacy.") {
        env[k] = v as? String
      }
    }
    do {
      env["storePath"] = try ensureModuleStoreDirectory().path
    } catch {
      ShellTrace.emit("[store] Directory setup failed (\((error as NSError).code))")
    }
    return env
  }

  private func ensureModuleStoreDirectory() throws -> URL {
    let fm = FileManager.default
    let appSupport = try fm.url(
      for: .applicationSupportDirectory,
      in: .userDomainMask,
      appropriateFor: nil,
      create: true
    )
    let dir = appSupport.appendingPathComponent("HnpModuleStore", isDirectory: true)
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }
}
