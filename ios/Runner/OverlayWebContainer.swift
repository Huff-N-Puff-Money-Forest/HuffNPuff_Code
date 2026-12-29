import UIKit
import WebKit

struct OverlayAppearance: Decodable {
  let edgeToEdge: Bool
  let respectSafeArea: Bool
  let bgHex: Int
  let tintHex: Int
  let lightChrome: Bool
  let allowJs: Bool
  let swipeNav: Bool
  let dismissLabel: String
  let reloadLabel: String

  init(modalDismissable: Bool) {
    edgeToEdge = true
    respectSafeArea = true
    bgHex = 0x080D1C
    tintHex = 0xFFF3D4
    lightChrome = true
    allowJs = true
    swipeNav = true
    dismissLabel = modalDismissable ? "Close" : ""
    reloadLabel = "Retry"
  }

  init?(rawDictionary: Any?) {
    guard let map = rawDictionary as? [String: Any],
          JSONSerialization.isValidJSONObject(map),
          let encoded = try? JSONSerialization.data(withJSONObject: map),
          let decoded = try? JSONDecoder().decode(Self.self, from: encoded),
          (0...0xFFFFFF).contains(decoded.bgHex),
          (0...0xFFFFFF).contains(decoded.tintHex) else {
      return nil
    }
    self = decoded
  }

  func makeColor(_ hex: Int) -> UIColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return UIColor(red: r, green: g, blue: b, alpha: 1.0)
  }
}

struct TrustedOriginPolicy {
  let baseOrigin: URL

  func permits(isMainFrame: Bool, scheme: String, host: String, port: Int) -> Bool {
    guard isMainFrame else { return false }
    let expectedScheme = baseOrigin.scheme?.lowercased() ?? ""
    let fallbackPort = expectedScheme == "https" ? 443 : 80
    let effectivePort = port == 0 ? fallbackPort : port
    let expectedPort = baseOrigin.port ?? fallbackPort
    return scheme.lowercased() == expectedScheme
      && host.lowercased() == (baseOrigin.host?.lowercased() ?? "")
      && effectivePort == expectedPort
  }
}

@MainActor
final class HnpScriptReceiver: NSObject, WKScriptMessageHandler {
  private let policy: TrustedOriginPolicy
  private let sink: ([String: Any], URL?) -> Void

  init(origin: URL, sink: @escaping ([String: Any], URL?) -> Void) {
    self.policy = TrustedOriginPolicy(baseOrigin: origin)
    self.sink = sink
  }

  func permits(isMainFrame: Bool, scheme: String, host: String, port: Int) -> Bool {
    policy.permits(isMainFrame: isMainFrame, scheme: scheme, host: host, port: port)
  }

  func userContentController(
    _ userContentController: WKUserContentController,
    didReceive message: WKScriptMessage
  ) {
    let origin = message.frameInfo.securityOrigin
    guard policy.permits(
      isMainFrame: message.frameInfo.isMainFrame,
      scheme: origin.protocol,
      host: origin.host,
      port: origin.port
    ) else {
      ShellTrace.emit("[js] Blocked message from untrusted origin or subframe")
      return
    }
    guard let wrapper = message.body as? [String: Any],
          let body = wrapper["body"] as? [String: Any],
          JSONSerialization.isValidJSONObject(body) else {
      ShellTrace.emit("[js] Blocked malformed script packet")
      return
    }
    let requested = OverlayWebViewController.parseSafeWebURL(wrapper["requestedURL"])
    ShellTrace.emit("[js] Forwarding script packet to Dart")
    sink(body, requested)
  }
}

/// Separate placeholder view shown when main-frame navigation fails.
final class WebFailurePlaceholderView: UIView {
  let reloadButton = UIButton(type: .system)

  init(title: String, tintColor: UIColor, target: Any?, action: Selector) {
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    let stack = UIStackView(arrangedSubviews: [reloadButton])
    stack.axis = .vertical
    stack.alignment = .center
    stack.translatesAutoresizingMaskIntoConstraints = false
    reloadButton.setTitle(title, for: .normal)
    reloadButton.setTitleColor(tintColor, for: .normal)
    reloadButton.addTarget(target, action: action, for: .touchUpInside)
    reloadButton.translatesAutoresizingMaskIntoConstraints = false
    addSubview(stack)
    NSLayoutConstraint.activate([
      stack.centerXAnchor.constraint(equalTo: centerXAnchor),
      stack.centerYAnchor.constraint(equalTo: centerYAnchor),
      reloadButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 64),
      reloadButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
    ])
  }

  required init?(coder: NSCoder) { fatalError("Unsupported") }
}

/// Manages a scene-scoped overlay UIWindow above the Flutter host window.
@MainActor
final class SceneOverlayWindow {
  private(set) var overlayWindow: UIWindow?
  private(set) var activeToken: String?
  private weak var underlyingWindow: UIWindow?
  var onTeardown: ((String) -> Void)?

  func attach(
    _ controller: OverlayWebViewController,
    above hostWindow: UIWindow,
    token: String
  ) -> Bool {
    guard overlayWindow == nil, let scene = hostWindow.windowScene else {
      return false
    }
    let win = UIWindow(windowScene: scene)
    win.windowLevel = UIWindow.Level(rawValue: hostWindow.windowLevel.rawValue + 1)
    underlyingWindow = hostWindow
    overlayWindow = win
    activeToken = token

    controller.onDismissCallback = { [weak self] in
      self?.detach(token: token)
    }
    if ShellTrace.isEnabled {
      controller.navigationObserver = { ShellTrace.emit("[web] \($0)") }
    }

    if controller.modalPresentationStyle == .fullScreen {
      win.rootViewController = controller
      win.makeKeyAndVisible()
    } else {
      let backdrop = UIViewController()
      win.rootViewController = backdrop
      win.makeKeyAndVisible()
      backdrop.present(controller, animated: false)
      controller.presentationController?.delegate = controller
    }
    return true
  }

  func detach(token: String) {
    guard token == activeToken, let win = overlayWindow else { return }
    let wasKey = win.isKeyWindow
    activeToken = nil
    overlayWindow = nil
    win.isHidden = true
    win.rootViewController = nil
    if wasKey, let host = underlyingWindow, !host.isHidden {
      host.makeKey()
    }
    underlyingWindow = nil
    ShellTrace.emit("[web] Overlay window detached")
    onTeardown?(token)
  }
}

final class OverlayWebViewController: UIViewController,
  WKNavigationDelegate,
  UIAdaptivePresentationControllerDelegate
{
  static func parseSafeWebURL(_ rawValue: Any?) -> URL? {
    guard let text = rawValue as? String else { return nil }
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
          let parts = URLComponents(string: trimmed),
          let scheme = parts.scheme?.lowercased(),
          scheme == "http" || scheme == "https",
          let host = parts.host, !host.isEmpty,
          host.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
          (0...65535).contains(parts.port ?? 0) else {
      return nil
    }
    return parts.url
  }

  private let appearance: OverlayAppearance
  private let modalTitle: String
  private var cachedFallbackHtml: String?
  private let fallbackHtmlProvider: (() -> String?)?
  private var currentTargetURL: URL
  private var isShowingFallback = false
  private var fallbackTimer: DispatchWorkItem?
  private let browserView: WKWebView
  private let activitySpinner = UIActivityIndicatorView(style: .large)
  private lazy var failureView = WebFailurePlaceholderView(
    title: appearance.reloadLabel,
    tintColor: appearance.makeColor(appearance.tintHex),
    target: self,
    action: #selector(handleReloadTap)
  )

  var onDismissCallback: (() -> Void)?
  var navigationObserver: ((String) -> Void)?

  init(
    url: URL,
    appearance: OverlayAppearance,
    injectedScript: String = "",
    modalTitle: String = "",
    fallbackHtml: String? = nil,
    fallbackHtmlProvider: (() -> String?)? = nil,
    onBridgePacket: @escaping ([String: Any], URL?) -> Void = { _, _ in }
  ) {
    self.appearance = appearance
    self.modalTitle = modalTitle
    self.cachedFallbackHtml = fallbackHtml
    self.fallbackHtmlProvider = fallbackHtmlProvider
    self.currentTargetURL = url

    let wkConfig = WKWebViewConfiguration()
    wkConfig.allowsInlineMediaPlayback = true
    wkConfig.mediaTypesRequiringUserActionForPlayback = []
    if appearance.allowJs && !injectedScript.isEmpty {
      let receiver = HnpScriptReceiver(origin: url, sink: onBridgePacket)
      wkConfig.userContentController.add(receiver, name: "hnpBridge")
      wkConfig.userContentController.addUserScript(
        WKUserScript(
          source: injectedScript,
          injectionTime: .atDocumentStart,
          forMainFrameOnly: true
        )
      )
    }
    if #available(iOS 14, *) {
      wkConfig.defaultWebpagePreferences.allowsContentJavaScript = appearance.allowJs
    } else {
      wkConfig.preferences.javaScriptEnabled = appearance.allowJs
    }
    browserView = WKWebView(frame: .zero, configuration: wkConfig)
    super.init(nibName: nil, bundle: nil)
    modalPresentationStyle = appearance.edgeToEdge ? .fullScreen : .pageSheet
    if #available(iOS 13, *) {
      isModalInPresentation = appearance.dismissLabel.isEmpty
    }
  }

  deinit {
    fallbackTimer?.cancel()
  }

  required init?(coder: NSCoder) { fatalError("Use designated initializer") }

  override var preferredStatusBarStyle: UIStatusBarStyle {
    if appearance.lightChrome { return .lightContent }
    if #available(iOS 13, *) { return .darkContent }
    return .default
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    let bgColor = appearance.makeColor(appearance.bgHex)
    let fgColor = appearance.makeColor(appearance.tintHex)
    view.backgroundColor = bgColor

    browserView.allowsBackForwardNavigationGestures = appearance.swipeNav
    browserView.navigationDelegate = self
    browserView.isOpaque = false
    browserView.backgroundColor = bgColor
    browserView.scrollView.backgroundColor = bgColor
    browserView.scrollView.contentInsetAdjustmentBehavior = .never
    if #available(iOS 15, *) {
      browserView.underPageBackgroundColor = bgColor
    }
    browserView.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(browserView)

    failureView.isHidden = true
    view.addSubview(failureView)

    activitySpinner.color = fgColor
    activitySpinner.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(activitySpinner)

    let safeGuide = view.safeAreaLayoutGuide
    var contentTopAnchor: NSLayoutYAxisAnchor =
      appearance.respectSafeArea ? safeGuide.topAnchor : view.topAnchor

    if !appearance.dismissLabel.isEmpty {
      let dismissBtn = UIButton(type: .system)
      dismissBtn.setTitle(appearance.dismissLabel, for: .normal)
      dismissBtn.setTitleColor(fgColor, for: .normal)
      dismissBtn.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
      dismissBtn.backgroundColor = .clear
      dismissBtn.addTarget(self, action: #selector(handleDismissTap), for: .touchUpInside)
      dismissBtn.translatesAutoresizingMaskIntoConstraints = false
      view.addSubview(dismissBtn)

      let divider = UIView()
      divider.backgroundColor = fgColor.withAlphaComponent(0.18)
      divider.translatesAutoresizingMaskIntoConstraints = false
      view.addSubview(divider)

      var barConstraints: [NSLayoutConstraint] = [
        dismissBtn.trailingAnchor.constraint(equalTo: safeGuide.trailingAnchor, constant: -12),
        dismissBtn.topAnchor.constraint(equalTo: safeGuide.topAnchor),
        dismissBtn.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
        dismissBtn.heightAnchor.constraint(equalToConstant: 44),
        divider.leadingAnchor.constraint(equalTo: view.leadingAnchor),
        divider.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        divider.topAnchor.constraint(equalTo: dismissBtn.bottomAnchor),
        divider.heightAnchor.constraint(equalToConstant: 1.0 / UIScreen.main.scale),
      ]

      if !modalTitle.isEmpty {
        let titleLabel = UILabel()
        titleLabel.text = modalTitle
        titleLabel.textColor = fgColor
        titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .bold)
        titleLabel.textAlignment = .center
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)
        barConstraints.append(contentsOf: [
          titleLabel.centerXAnchor.constraint(equalTo: safeGuide.centerXAnchor),
          titleLabel.centerYAnchor.constraint(equalTo: dismissBtn.centerYAnchor),
          titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: safeGuide.leadingAnchor, constant: 68),
          titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: dismissBtn.leadingAnchor, constant: -8),
        ])
      }

      NSLayoutConstraint.activate(barConstraints)
      contentTopAnchor = divider.bottomAnchor
    }

    NSLayoutConstraint.activate([
      browserView.topAnchor.constraint(equalTo: contentTopAnchor),
      browserView.bottomAnchor.constraint(
        equalTo: appearance.respectSafeArea ? safeGuide.bottomAnchor : view.bottomAnchor
      ),
      browserView.leadingAnchor.constraint(
        equalTo: appearance.respectSafeArea ? safeGuide.leadingAnchor : view.leadingAnchor
      ),
      browserView.trailingAnchor.constraint(
        equalTo: appearance.respectSafeArea ? safeGuide.trailingAnchor : view.trailingAnchor
      ),
      failureView.topAnchor.constraint(equalTo: contentTopAnchor),
      failureView.bottomAnchor.constraint(equalTo: safeGuide.bottomAnchor),
      failureView.leadingAnchor.constraint(equalTo: safeGuide.leadingAnchor),
      failureView.trailingAnchor.constraint(equalTo: safeGuide.trailingAnchor),
      activitySpinner.centerXAnchor.constraint(equalTo: safeGuide.centerXAnchor),
      activitySpinner.centerYAnchor.constraint(equalTo: safeGuide.centerYAnchor),
    ])

    handleReloadTap()
  }

  @objc private func handleDismissTap() {
    cancelFallbackTimer()
    if presentingViewController != nil {
      dismiss(animated: true, completion: onDismissCallback)
    } else {
      onDismissCallback?()
    }
  }

  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    cancelFallbackTimer()
    onDismissCallback?()
  }

  private func cancelFallbackTimer() {
    fallbackTimer?.cancel()
    fallbackTimer = nil
  }

  private var hasOfflineFallbackConfigured: Bool {
    (cachedFallbackHtml?.isEmpty == false) || fallbackHtmlProvider != nil
  }

  private func resolveFallbackHtml() -> String? {
    if let existing = cachedFallbackHtml, !existing.isEmpty {
      return existing
    }
    if let loaded = fallbackHtmlProvider?(), !loaded.isEmpty {
      cachedFallbackHtml = loaded
      return loaded
    }
    return nil
  }

  private func scheduleFallbackTimer() {
    cancelFallbackTimer()
    guard hasOfflineFallbackConfigured, !isShowingFallback else { return }
    let work = DispatchWorkItem { [weak self] in
      guard let self = self, !self.isShowingFallback else { return }
      self.navigationObserver?("Remote load timed out; switching to offline copy")
      self.loadOfflineFallback()
    }
    fallbackTimer = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 6.0, execute: work)
  }

  @discardableResult
  private func loadOfflineFallback() -> Bool {
    guard !isShowingFallback, let html = resolveFallbackHtml() else { return false }
    cancelFallbackTimer()
    isShowingFallback = true
    browserView.stopLoading()
    failureView.isHidden = true
    browserView.isHidden = false
    activitySpinner.stopAnimating()
    browserView.loadHTMLString(html, baseURL: nil)
    navigationObserver?("Loaded bundled offline HTML copy")
    return true
  }

  @objc private func handleReloadTap() {
    if !failureView.isHidden {
      navigationObserver?("Retrying failed page")
    }
    cancelFallbackTimer()
    isShowingFallback = false
    failureView.isHidden = true
    browserView.isHidden = false
    scheduleFallbackTimer()
    browserView.load(URLRequest(url: currentTargetURL))
  }

  private func displayFailureState(fallbackURL: URL?) {
    cancelFallbackTimer()
    activitySpinner.stopAnimating()
    if loadOfflineFallback() {
      return
    }
    guard !appearance.reloadLabel.isEmpty else { return }
    if let valid = Self.parseSafeWebURL(fallbackURL?.absoluteString) {
      currentTargetURL = valid
    }
    browserView.isHidden = true
    failureView.isHidden = false
    navigationObserver?("Displayed retry placeholder")
  }

  private func handleNavigationError(_ error: Error) {
    let nsErr = error as NSError
    if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled { return }
    if isShowingFallback { return }
    navigationObserver?("Load failed (\(nsErr.domain), code=\(nsErr.code))")
    displayFailureState(fallbackURL: nsErr.userInfo[NSURLErrorFailingURLErrorKey] as? URL)
  }

  func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
    navigationObserver?("Load started")
    if !isShowingFallback {
      activitySpinner.startAnimating()
    }
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    cancelFallbackTimer()
    navigationObserver?("Load finished")
    activitySpinner.stopAnimating()
  }

  func webView(
    _ webView: WKWebView,
    decidePolicyFor navigationResponse: WKNavigationResponse,
    decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
  ) {
    guard navigationResponse.isForMainFrame,
          let http = navigationResponse.response as? HTTPURLResponse else {
      decisionHandler(.allow)
      return
    }
    navigationObserver?("Main frame status \(http.statusCode)")
    if http.statusCode >= 400 && (!appearance.reloadLabel.isEmpty || hasOfflineFallbackConfigured) {
      displayFailureState(fallbackURL: http.url)
      decisionHandler(.cancel)
    } else {
      decisionHandler(.allow)
    }
  }

  func webView(
    _ webView: WKWebView,
    didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: Error
  ) {
    handleNavigationError(error)
  }

  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
    handleNavigationError(error)
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    navigationObserver?("Content process terminated")
    if isShowingFallback, let html = resolveFallbackHtml() {
      browserView.loadHTMLString(html, baseURL: nil)
      return
    }
    displayFailureState(fallbackURL: webView.url)
  }
}
