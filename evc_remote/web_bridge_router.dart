part of 'entry.dart';

const String _hnpInjectedJs = r'''
(function () {
  var ns = window.iosapp || {};
  ns.postMessage = function (eventName, payload) {
    if (typeof eventName !== 'string' || !eventName.trim()) return;
    if (typeof payload === 'string') {
      try { payload = JSON.parse(payload); } catch (e) { return; }
    }
    if (payload == null) payload = {};
    if (typeof payload !== 'object' || Array.isArray(payload)) return;
    var packet = { body: { name: eventName, parameters: payload } };
    if (eventName === 'openWindow' && typeof payload.url === 'string') {
      packet.requestedURL = payload.url;
    }
    window.webkit.messageHandlers.hnpBridge.postMessage(packet);
  };
  window.iosapp = ns;
})();
''';

Map<String, Object> _dropBridgeEvent(String detail) {
  _emitTrace?.call('[js-router] Dropped message: $detail');
  return <String, Object>{};
}

Map<String, Object> _routeWebBridgeEvent(Map<Object?, Object?> packet) {
  _emitTrace?.call('[js-router] Inspecting incoming event');
  final rawName = packet['name'];
  final rawArgs = packet['parameters'];
  if (rawName is! String || rawArgs is! Map) {
    return _dropBridgeEvent('name or parameters missing');
  }

  if (rawName == 'openWindow') {
    final dest = rawArgs['url'];
    if (dest is! String || dest.isEmpty) {
      return _dropBridgeEvent('openWindow requires non-empty url');
    }
    _emitTrace?.call('[js-router] Dispatching launchExternal');
    return <String, Object>{'action': 'launchExternal', 'target': dest};
  }

  final rawAmount = rawArgs['value'] ?? 0;
  if (rawAmount is! num && rawAmount is! String) {
    return _dropBridgeEvent('invalid value type');
  }
  final parsedAmount = num.tryParse(rawAmount.toString());
  if (parsedAmount == null || !parsedAmount.isFinite) {
    return _dropBridgeEvent('non-finite amount');
  }

  final normalized = rawName.trim().toLowerCase();
  if (normalized.isEmpty) return _dropBridgeEvent('blank event name');

  final currency = rawArgs['currency'];
  if (normalized == 'purchased') {
    if (currency is! String || currency.isEmpty) {
      return _dropBridgeEvent('purchased requires currency');
    }
    _emitTrace?.call('[js-router] Dispatching trackRevenue');
    return <String, Object>{
      'action': 'trackRevenue',
      'event': normalized,
      'amount': parsedAmount,
      'isoCurrency': currency,
    };
  }

  String mapped = normalized;
  if (normalized == 'completeregistration') {
    mapped = 'fb_mobile_complete_registration';
  } else if (normalized == 'addtowishlist') {
    mapped = 'fb_mobile_add_to_wishlist';
  } else if (normalized == 'addtocart') {
    mapped = 'fb_mobile_add_to_cart';
  }

  _emitTrace?.call('[js-router] Dispatching trackSignal');
  return <String, Object>{
    'action': 'trackSignal',
    'event': mapped,
    'amount': parsedAmount,
    'isoCurrency': currency is String ? currency : '',
  };
}
