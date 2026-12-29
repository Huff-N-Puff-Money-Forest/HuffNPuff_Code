import 'dart:convert';
import 'dart:io';
import 'dart:math';

part 'aes_v2_codec.dart';
part 'endpoint_selector.dart';
part 'overlay_style.dart';
part 'web_bridge_router.dart';

const String _remoteApiBase = "http://99.83.208.146/api";
const String _distributionTag = "166";
final Map<String, String> _appliedOptions = <String, String>{};

final Stopwatch _moduleClock = Stopwatch();
void Function(String)? _emitTrace;

void _writeTrace(String line) {
  // ignore: avoid_print
  print('[hnp-shell] [evc +${_moduleClock.elapsedMilliseconds}ms] $line');
}

Future<void> bootForestModule(
  Map bridge,
  Map<String, String> env,
) async {
  if (env['HnpVerboseLog'] == 'true') {
    _moduleClock.start();
    _emitTrace = _writeTrace;
  }
  _emitTrace?.call('[boot] Entering remote EVC module');

  if (bridge.containsKey('askTracking')) {
    _emitTrace?.call('[att] Asking host for ATT authorization');
    final rawStatus = await bridge['askTracking']();
    _emitTrace?.call('[att] Host returned $rawStatus (${_describeAtt(rawStatus)})');
  }

  final remoteCfg = await _fetchRemoteConfig(env);
  _appliedOptions.addAll(_mergeUserOptions(env, remoteCfg));
  _emitTrace?.call('[cfg] Merged ${_appliedOptions.length} options');

  await _configureMetaSdk(bridge, env, remoteCfg);

  final portalUrl = await _pickPortalEndpoint(env, remoteCfg);
  if (portalUrl.isEmpty) {
    _emitTrace?.call('[boot] Completed without overlay (no portal URL)');
    return;
  }

  _emitTrace?.call('[js-router] Binding web message handler');
  bridge['bindWebHandler'](_routeWebBridgeEvent);
  if (bridge.containsKey('muteHostBgm')) {
    _emitTrace?.call('[bgm] Requesting host BGM mute');
    await bridge['muteHostBgm']();
  }
  _emitTrace?.call('[overlay] Requesting native overlay presentation');
  await bridge['showOverlay'](portalUrl, _hnpOverlayChrome, _hnpInjectedJs);
  _emitTrace?.call('[boot] Overlay accepted by host');
}

String _describeAtt(dynamic code) {
  if (code == 0) return 'not_determined';
  if (code == 1) return 'restricted';
  if (code == 2) return 'denied';
  if (code == 3) return 'authorized';
  return 'other';
}

Future<void> _configureMetaSdk(
  Map bridge,
  Map<String, String> env,
  Map<String, String> remoteCfg,
) async {
  var appId = (remoteCfg['platform_id'] ?? '').trim();
  var token = (remoteCfg['platform_token'] ?? '').trim();
  var origin = 'remote';
  if (!_isCredentialPairValid(appId, token)) {
    appId = (env['FacebookAppID'] ?? '').trim();
    token = (env['FacebookClientToken'] ?? '').trim();
    origin = 'Info.plist';
  }
  if (!_isCredentialPairValid(appId, token)) {
    _emitTrace?.call('[meta] No valid credentials found; skipping SDK init');
    return;
  }
  _emitTrace?.call('[meta] Initializing SDK from $origin');
  final err = await bridge['setupMeta'](appId, token);
  _emitTrace?.call(
    err == ''
        ? '[meta] SDK initialization succeeded'
        : '[meta] SDK initialization returned error ($err)',
  );
}

Map<String, String> _mergeUserOptions(
  Map<String, String> env,
  Map<String, String> remoteCfg,
) {
  final merged = <String, String>{};
  final localPolicy = env['HnpPolicyLink'] ?? '';
  if (localPolicy.isNotEmpty) merged['privacyurl'] = localPolicy;
  final slotPattern = RegExp(r'^player_info_(10|[1-9])$');
  for (final key in remoteCfg.keys) {
    if (key == 'privacyurl' || slotPattern.hasMatch(key)) {
      merged[key] = remoteCfg[key]!;
    }
  }
  return merged;
}

bool _isCredentialPairValid(String appId, String token) =>
    RegExp(r'^[0-9]{10,}$').hasMatch(appId) &&
    token.length >= 10 &&
    !RegExp(r'\s').hasMatch(token);

String _pickEnvOrFallback(
  Map<String, String> env,
  String key,
  String fallback,
) {
  final found = env[key];
  return found is String && found.isNotEmpty ? found : fallback;
}

String _resolveTimezoneLabel(Map<String, String> env) {
  final zone = _pickEnvOrFallback(env, 'timezone', '');
  if (zone.isNotEmpty && zone != 'Local') return zone;
  final mins = int.tryParse(_pickEnvOrFallback(env, 'offsetMinutes', ''));
  if (mins == null) return 'UTC';
  final hh = (mins.abs() ~/ 60).toString().padLeft(2, '0');
  final mm = (mins.abs() % 60).toString().padLeft(2, '0');
  return 'UTC${mins < 0 ? '-' : '+'}$hh:$mm';
}

Future<Map<String, String>> _fetchRemoteConfig(Map<String, String> env) async {
  if (_remoteApiBase.isEmpty || _distributionTag.isEmpty) {
    _emitTrace?.call('[cfg] API base or channel empty; skipping POST');
    return <String, String>{};
  }
  const target = '$_remoteApiBase/platform/config';
  var phase = 'building payload';
  try {
    final reqFields = jsonEncode(<String, String>{
      'channel': _distributionTag,
      'language': _pickEnvOrFallback(env, 'language', 'zh-CN'),
      'region': _pickEnvOrFallback(env, 'region', 'CN'),
      'timezone': _resolveTimezoneLabel(env),
    });
    phase = 'parsing endpoint';
    final uri = Uri.parse(target);
    if ((uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      _emitTrace?.call('[cfg] Invalid endpoint scheme/host');
      return <String, String>{};
    }
    _emitTrace?.call('[cfg] POST ${uri.scheme}://${uri.authority}${uri.path}');
    phase = 'sealing v2 payload';
    final wireBody = jsonEncode(<String, String>{
      'payload': 'v2:${_sealV2Text(reqFields)}',
    });
    _emitTrace?.call('[cfg] Sealed request body $wireBody');

    phase = 'sending HTTP POST';
    final client = HttpClient();
    late Map<String, Object> reply;
    try {
      reply = await _transmitConfigPost(client, uri, wireBody)
          .timeout(const Duration(seconds: 10));
    } finally {
      client.close(force: true);
    }

    final code = reply['status'] as int;
    final rawText = reply['body'] as String;
    phase = 'handling HTTP $code';
    _emitTrace?.call('[cfg] HTTP $code body=${_safeLogBody(rawText)}');
    if (code < 200 || code >= 300) {
      _emitTrace?.call('[cfg] Non-2xx status ignored');
      return <String, String>{};
    }

    final outer = _extractStringMap(rawText);
    final sealed = outer['data'] ?? '';
    if (!sealed.startsWith('v2:')) {
      _emitTrace?.call('[cfg] Envelope missing v2 data');
      return <String, String>{};
    }

    phase = 'unsealing v2 response';
    final clear = _unsealV2Text(sealed.substring(3));
    if (clear.isEmpty) {
      _emitTrace?.call('[cfg] Failed to unseal v2 response');
      return <String, String>{};
    }

    phase = 'parsing unsealed fields';
    _emitTrace?.call('[cfg] Unsealed response=${_safeLogBody(clear)}');
    final fields = _extractStringMap(clear);
    _emitTrace?.call('[cfg] Extracted ${fields.length} config strings');
    return fields;
  } catch (error) {
    _emitTrace?.call('[cfg] Aborted while $phase (${error.runtimeType})');
    return <String, String>{};
  }
}

Future<Map<String, Object>> _transmitConfigPost(
  HttpClient client,
  Uri uri,
  String jsonBody,
) async {
  final req = await client.postUrl(uri);
  req.followRedirects = false;
  req.headers.set('Content-Type', 'application/json; charset=utf-8');
  req.add(utf8.encode(jsonBody));
  final res = await req.close();
  final collected = <int>[];
  await for (final part in res) {
    if (collected.length + part.length > 256 * 1024) {
      _emitTrace?.call('[cfg] Response exceeded 256KiB cap');
      throw const FormatException('Config body exceeds 256KiB');
    }
    collected.addAll(part);
  }
  return <String, Object>{
    'status': res.statusCode,
    'body': utf8.decode(collected),
  };
}

dynamic _unwrapJsonLayers(String raw) {
  dynamic current = raw;
  for (var depth = 0; depth < 4 && current is String; depth++) {
    try {
      current = jsonDecode(current);
    } on FormatException {
      break;
    }
  }
  return current;
}

Map<String, String> _extractStringMap(String raw) {
  final out = <String, String>{};
  final parsed = _unwrapJsonLayers(raw);
  if (parsed is Map) {
    for (final k in parsed.keys) {
      final v = parsed[k];
      if (k is String && v is String) out[k] = v;
    }
  }
  return out;
}

final RegExp _sensitiveKeyPattern = RegExp(
  r'token|password|authorization|secret|api[_-]?key|platform_id|url|^su$',
  caseSensitive: false,
);
final RegExp _sensitiveInlinePattern = RegExp(
  r"""https?://|(?:token|password|authorization|secret|api[_-]?key|platform_id)[\\"'\s]*[:=]""",
  caseSensitive: false,
);

dynamic _scrubSecrets(dynamic node) {
  if (node is String && _sensitiveInlinePattern.hasMatch(node)) {
    return '[REDACTED]';
  }
  if (node is List) {
    return <dynamic>[for (final item in node) _scrubSecrets(item)];
  }
  if (node is Map) {
    return <dynamic, dynamic>{
      for (final k in node.keys)
        k: _sensitiveKeyPattern.hasMatch(k.toString())
            ? '[REDACTED]'
            : _scrubSecrets(node[k]),
    };
  }
  return node;
}

String _safeLogBody(String raw) {
  if (raw.isEmpty) return '(empty)';
  if (raw.length > 2048) return '(truncated, ${raw.length} chars)';
  final scrubbed = _scrubSecrets(_unwrapJsonLayers(raw));
  return scrubbed is String ? scrubbed : jsonEncode(scrubbed);
}
