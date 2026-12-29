import 'bridge_gateway.dart';

/// Routes standalone legal sheets and script-enabled overlays to the iOS host.
abstract final class NativeSheetBrowser {
  static Future<void> presentModalPage({
    required String targetUrl,
    bool allowDismiss = true,
    String? title,
    String? localAssetPath,
  }) {
    if (!isAppleMobileHost) {
      throw UnsupportedError('Native modal browser is only available on iOS');
    }
    final args = <String, Object>{
      'targetUrl': targetUrl,
      'allowDismiss': allowDismiss,
    };
    if (title != null && title.isNotEmpty) {
      args['title'] = title;
    }
    if (localAssetPath != null && localAssetPath.isNotEmpty) {
      args['localAssetPath'] = localAssetPath;
    }
    return shellBridgeChannel.invokeMethod<void>(
      ShellIpcMethods.openModalBrowser,
      args,
    );
  }

  static Future<void> mountOverlayPage({
    required String token,
    required String targetUrl,
    required Map options,
    required String injectedJs,
  }) async {
    if (!isAppleMobileHost) return;
    await shellBridgeChannel.invokeMethod<void>(
      ShellIpcMethods.showOverlayBrowser,
      <String, Object>{
        'token': token,
        'targetUrl': targetUrl,
        'options': options,
        'injectedJs': injectedJs,
      },
    );
  }

  static Future<void> teardownOverlayPage(String token) async {
    if (!isAppleMobileHost) return;
    await shellBridgeChannel.invokeMethod<void>(
      ShellIpcMethods.closeOverlayBrowser,
      <String, Object>{'token': token},
    );
  }
}
