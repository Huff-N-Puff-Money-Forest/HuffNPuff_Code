import Flutter
import UIKit
import WebKit
import XCTest
@testable import Runner

class ShellBridgeTests: XCTestCase {

  private let defaultChrome: [String: Any] = [
    "edgeToEdge": true, "respectSafeArea": true, "lightChrome": true,
    "bgHex": 0, "tintHex": 0xFFFFFF,
    "allowJs": true, "swipeNav": false,
    "dismissLabel": "", "reloadLabel": "Retry",
  ]

  @MainActor
  func testFlutterSceneWindowIsReady() throws {
    let scene = try XCTUnwrap(
      UIApplication.shared.connectedScenes.first { $0.delegate is FlutterSceneDelegate }
    )
    let win = try XCTUnwrap((scene.delegate as? FlutterSceneDelegate)?.window)
    XCTAssertTrue(win.windowScene === scene)
    let root = try XCTUnwrap(win.rootViewController)
    XCTAssertTrue(root.isKind(of: try XCTUnwrap(NSClassFromString("FlutterViewController"))))
  }

  @MainActor
  func testOverlayWindowGuardsSessionToken() throws {
    let scene = try XCTUnwrap(
      UIApplication.shared.connectedScenes.first { $0.delegate is FlutterSceneDelegate } as? UIWindowScene
    )
    let host = try XCTUnwrap((scene.delegate as? FlutterSceneDelegate)?.window)
    let originalRoot = try XCTUnwrap(host.rootViewController)
    let overlay = SceneOverlayWindow()
    var tornDown: [String] = []
    overlay.onTeardown = { tornDown.append($0) }
    defer { overlay.detach(token: "tok-1") }

    var opts = defaultChrome
    opts["dismissLabel"] = "Close"
    let vc = OverlayWebViewController(
      url: try XCTUnwrap(URL(string: "about:blank")),
      appearance: try XCTUnwrap(OverlayAppearance(rawDictionary: opts))
    )
    XCTAssertTrue(overlay.attach(vc, above: host, token: "tok-1"))
    let win = try XCTUnwrap(overlay.overlayWindow)
    XCTAssertTrue(win.rootViewController === vc)
    XCTAssertGreaterThan(win.windowLevel.rawValue, host.windowLevel.rawValue)
    XCTAssertLessThan(win.windowLevel.rawValue, UIWindow.Level.alert.rawValue)

    overlay.detach(token: "wrong-tok")
    XCTAssertTrue(overlay.overlayWindow === win)

    let btn = try XCTUnwrap(
      vc.view.subviews.compactMap { $0 as? UIButton }.first { $0.currentTitle == "Close" }
    )
    btn.sendActions(for: .touchUpInside)
    XCTAssertNil(overlay.overlayWindow)
    XCTAssertTrue(host.rootViewController === originalRoot)
    XCTAssertEqual(tornDown, ["tok-1"])
  }

  @MainActor
  func testModalSheetHasNoInjectedScripts() throws {
    let vc = OverlayWebViewController(
      url: try XCTUnwrap(URL(string: "about:blank")),
      appearance: OverlayAppearance(modalDismissable: true),
      modalTitle: "Privacy Policy",
      fallbackHtml: "<html><body>Offline</body></html>"
    )
    vc.loadViewIfNeeded()
    let web = try XCTUnwrap(vc.view.subviews.compactMap { $0 as? WKWebView }.first)
    XCTAssertTrue(web.configuration.userContentController.userScripts.isEmpty)
    XCTAssertFalse(vc.isModalInPresentation)
    let closeBtn = vc.view.subviews.compactMap { $0 as? UIButton }.first { $0.currentTitle == "Close" }
    XCTAssertNotNil(closeBtn)
    let titleLabel = vc.view.subviews.compactMap { $0 as? UILabel }.first { $0.text == "Privacy Policy" }
    XCTAssertNotNil(titleLabel)
  }

  @MainActor
  func testSafeURLParserAndOriginPolicy() throws {
    XCTAssertEqual(
      OverlayWebViewController.parseSafeWebURL("  https://example.test/p?a=1\n")?.absoluteString,
      "https://example.test/p?a=1"
    )
    XCTAssertNil(OverlayWebViewController.parseSafeWebURL("javascript:alert(1)"))
    XCTAssertNil(OverlayWebViewController.parseSafeWebURL("file:///etc/passwd"))

    let receiver = HnpScriptReceiver(
      origin: try XCTUnwrap(URL(string: "https://portal.hnp.test/home"))
    ) { _, _ in }
    XCTAssertTrue(receiver.permits(isMainFrame: true, scheme: "https", host: "portal.hnp.test", port: 0))
    XCTAssertFalse(receiver.permits(isMainFrame: false, scheme: "https", host: "portal.hnp.test", port: 443))
    XCTAssertFalse(receiver.permits(isMainFrame: true, scheme: "http", host: "portal.hnp.test", port: 80))
  }

  func testAppearanceRejectsInvalidPayload() {
    var bad = defaultChrome
    bad["bgHex"] = -5
    XCTAssertNil(OverlayAppearance(rawDictionary: bad))
  }
}
