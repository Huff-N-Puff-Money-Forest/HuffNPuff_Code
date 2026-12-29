import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huff_n_puff/native_shell/bgm_arbiter.dart';
import 'package:huff_n_puff/native_shell/bridge_gateway.dart';
import 'package:huff_n_puff/native_shell/eval_container.dart';
import 'package:huff_n_puff/native_shell/shell_coordinator.dart';

import '../../tool/hnp_config_sync.dart' show rewriteRemoteEntryConsts;
import '../../tool/hnp_evc_builder.dart' as builder;
import 'fixtures/aes_reference.dart';

const String _v2Secret = 'ios-platform-api-v2';

List<int> _compileRemoteWith({
  required String apiBase,
  required String channel,
}) {
  final sources = builder.collectDartSources(Directory('evc_remote'));
  sources['entry.dart'] = rewriteRemoteEntryConsts(
    sources['entry.dart']!,
    apiBaseUrl: apiBase,
    channelCode: channel,
  );
  return builder.compileHnpSources(sources);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => HttpOverrides.global = null);

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test('EVC byte-matrix AES-256-CBC matches PointyCastle at block boundaries', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final receivedPlaintexts = <String>[];
    final testValues = <String>[
      '',
      'a',
      '123456789012345',
      '1234567890123456',
      '12345678901234567',
      '森林测试🚀12345678901234567890123456789012',
    ];
    var replyIndex = 0;

    server.listen((req) async {
      final raw = await utf8.decoder.bind(req).join();
      final body = jsonDecode(raw) as Map<String, dynamic>;
      final sealed = body['payload'] as String;
      expect(sealed.startsWith('v2:'), isTrue);
      receivedPlaintexts.add(
        ReferenceAes256.decryptText(_v2Secret, sealed.substring(3)),
      );
      final sample = testValues[replyIndex++ % testValues.length];
      final responseMap = <String, String>{
        'su': 'https://portal.hnp.test/open',
        'player_info_1': sample,
      };
      final enc = ReferenceAes256.encryptText(_v2Secret, jsonEncode(responseMap));
      req.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(<String, String>{'data': 'v2:$enc'}));
      await req.response.close();
    });

    final evc = _compileRemoteWith(
      apiBase: 'http://127.0.0.1:${server.port}',
      channel: 'hnp-alpha',
    );
    final storeDir = await Directory.systemTemp.createTemp('hnp-aes-test-');
    addTearDown(() => storeDir.delete(recursive: true));

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(shellBridgeChannel, (call) async {
      calls.add(call);
      if (call.method == ShellIpcMethods.askTrackingConsent) return 3;
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(shellBridgeChannel, null),
    );

    for (var i = 0; i < testValues.length; i++) {
      final container = EvalPatchContainer.hydrate(
        evc,
        <String, String>{
          'language': 'en-US',
          'region': 'US',
          'timezone': 'UTC',
          'storePath': storeDir.path,
        },
      );
      await container.executeBoot();
      await container.dispose();
    }

    expect(receivedPlaintexts, hasLength(testValues.length));
    final first = jsonDecode(receivedPlaintexts.first) as Map<String, dynamic>;
    expect(first['channel'], 'hnp-alpha');
    expect(first['language'], 'en-US');
    expect(first['region'], 'US');
    expect(first['timezone'], 'UTC');
    expect(
      calls.where((c) => c.method == ShellIpcMethods.showOverlayBrowser),
      hasLength(testValues.length),
    );
  });

  test(
    'Remote EVC executes ATT -> config -> Meta -> overlay -> JS bridge -> dismiss',
    () async {
      final keyPair = await Ed25519().newKeyPair();
      final pubKey = base64Encode((await keyPair.extractPublicKey()).bytes);

      final apiServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(apiServer.close);
      apiServer.listen((req) async {
        expect(req.uri.path, '/platform/config');
        final encrypted = ReferenceAes256.encryptText(
          _v2Secret,
          jsonEncode(<String, String>{
            'su': 'https://portal.hnp.test/landing',
            'platform_id': '123456789012',
            'platform_token': 'client_secret_token_xyz',
            'privacyurl': 'https://portal.hnp.test/privacy',
          }),
        );
        req.response
          ..statusCode = HttpStatus.ok
          ..write(jsonEncode(<String, String>{'data': 'v2:$encrypted'}));
        await req.response.close();
      });

      final evc = _compileRemoteWith(
        apiBase: 'http://127.0.0.1:${apiServer.port}',
        channel: 'hnp-prod',
      );
      final signed = await builder.signHnpBytecode(evc, keyPair);

      final patchServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(patchServer.close);
      patchServer.listen((req) async {
        req.response
          ..statusCode = HttpStatus.ok
          ..add(signed);
        await req.response.close();
      });

      final storeDir = await Directory.systemTemp.createTemp('hnp-flow-');
      addTearDown(() => storeDir.delete(recursive: true));

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      String? mountedToken;
      messenger.setMockMethodCallHandler(shellBridgeChannel, (call) async {
        calls.add(call);
        if (call.method == ShellIpcMethods.fetchHostEnv) {
          return <String, String>{
            'HnpPatchEndpoint': 'http://127.0.0.1:${patchServer.port}/hnp.evc',
            'language': 'en-US',
            'region': 'US',
            'timezone': 'America/New_York',
            'storePath': storeDir.path,
          };
        }
        if (call.method == ShellIpcMethods.askTrackingConsent) return 3;
        if (call.method == ShellIpcMethods.showOverlayBrowser) {
          mountedToken = (call.arguments as Map)['token'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(shellBridgeChannel, null),
      );

      BgmArbiter.shared.setUserPreference(true);
      addTearDown(() => BgmArbiter.shared.setUserPreference(false));

      final coordinator = ShellCoordinator(overridePublicKeyBase64: pubKey);
      addTearDown(coordinator.dispose);

      final outcome = await coordinator.launch();
      expect(outcome, ShellBootOutcome.ready);
      expect(BgmArbiter.shared.isMutedByOverlay, isTrue);
      expect(BgmArbiter.shared.activeState.value, isFalse);

      final methods = calls.map((c) => c.method).toList();
      expect(methods, <String>[
        ShellIpcMethods.fetchHostEnv,
        ShellIpcMethods.askTrackingConsent,
        ShellIpcMethods.bootMetaSdk,
        ShellIpcMethods.showOverlayBrowser,
      ]);

      final metaArgs = calls[2].arguments as Map;
      expect(metaArgs['metaAppId'], '123456789012');
      expect(metaArgs['metaClientToken'], 'client_secret_token_xyz');

      final overlayArgs = calls[3].arguments as Map;
      expect(overlayArgs['targetUrl'], 'https://portal.hnp.test/landing');
      expect(
        (overlayArgs['injectedJs'] as String).contains('hnpBridge'),
        isTrue,
      );

      Future<Map<Object?, Object?>> sendJsEvent(Map<String, Object> body) async {
        final raw = await messenger.handlePlatformMessage(
          shellBridgeChannel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(ShellIpcMethods.onWebBridgeEvent, body),
          ),
          (_) {},
        );
        return const StandardMethodCodec().decodeEnvelope(raw!) as Map;
      }

      final openRes = await sendJsEvent(<String, Object>{
        'name': 'openWindow',
        'parameters': <String, Object>{'url': 'https://ext.example/deal'},
      });
      expect(openRes, <String, Object>{
        'action': 'launchExternal',
        'target': 'https://ext.example/deal',
      });

      final purchaseRes = await sendJsEvent(<String, Object>{
        'name': 'purchased',
        'parameters': <String, Object>{'value': '9.99', 'currency': 'USD'},
      });
      expect(purchaseRes, <String, Object>{
        'action': 'trackRevenue',
        'event': 'purchased',
        'amount': 9.99,
        'isoCurrency': 'USD',
      });

      final regRes = await sendJsEvent(<String, Object>{
        'name': 'completeRegistration',
        'parameters': <String, Object>{'value': 1},
      });
      expect(regRes['action'], 'trackSignal');
      expect(regRes['event'], 'fb_mobile_complete_registration');

      await messenger.handlePlatformMessage(
        shellBridgeChannel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(ShellIpcMethods.onOverlayDismissed, mountedToken),
        ),
        (_) {},
      );
      expect(BgmArbiter.shared.isMutedByOverlay, isFalse);
      expect(BgmArbiter.shared.activeState.value, isTrue);

      final cachedFile = File('${storeDir.path}/cached_portal_url');
      expect(cachedFile.existsSync(), isTrue);
      expect(
        cachedFile.readAsStringSync(),
        'https://portal.hnp.test/landing',
      );
    },
  );
}
