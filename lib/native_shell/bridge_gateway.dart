import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const MethodChannel shellBridgeChannel = MethodChannel(
  'hnp.native/shell_bridge',
);

bool get isAppleMobileHost =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

abstract final class ShellIpcMethods {
  static const String fetchHostEnv = 'fetchHostEnv';
  static const String askTrackingConsent = 'askTrackingConsent';
  static const String bootMetaSdk = 'bootMetaSdk';
  static const String openModalBrowser = 'openModalBrowser';
  static const String showOverlayBrowser = 'showOverlayBrowser';
  static const String closeOverlayBrowser = 'closeOverlayBrowser';
  static const String onWebBridgeEvent = 'onWebBridgeEvent';
  static const String onOverlayDismissed = 'onOverlayDismissed';
}
