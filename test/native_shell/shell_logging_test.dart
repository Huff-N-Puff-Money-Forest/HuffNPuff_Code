import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huff_n_puff/native_shell/bridge_gateway.dart';
import 'package:huff_n_puff/native_shell/eval_container.dart';

import '../../tool/hnp_config_sync.dart' show rewriteRemoteEntryConsts;
import '../../tool/hnp_evc_builder.dart' as builder;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => HttpOverrides.global = null);

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'Failed config POST still falls back to Info.plist Meta creds and preview URL while scrubbing secrets',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) async {
        req.response
          ..statusCode = HttpStatus.internalServerError
          ..write(
            '{"token":"super-secret-token","su":"https://secret.example/x"}',
          );
        await req.response.close();
      });

      final sources = builder.collectDartSources(Directory('evc_remote'));
      sources['entry.dart'] = rewriteRemoteEntryConsts(
        sources['entry.dart']!,
        apiBaseUrl: 'http://127.0.0.1:${server.port}',
        channelCode: 'hnp-log-test',
      );
      final bytecode = builder.compileHnpSources(sources);

      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(shellBridgeChannel, (call) async {
        calls.add(call);
        if (call.method == ShellIpcMethods.askTrackingConsent) return 2;
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(shellBridgeChannel, null),
      );

      final logs = <String>[];
      await runZoned(
        () async {
          final container = EvalPatchContainer.hydrate(
            bytecode,
            <String, String>{
              'HnpVerboseLog': 'true',
              'FacebookAppID': '987654321098',
              'FacebookClientToken': 'plist_token_abcdefghij',
              'HnpPreviewTarget': 'https://preview.hnp.test/demo',
            },
          );
          await container.executeBoot();
          await container.dispose();
        },
        zoneSpecification: ZoneSpecification(
          print: (_, _, _, line) => logs.add(line),
        ),
      );

      expect(
        calls.any((c) => c.method == ShellIpcMethods.bootMetaSdk),
        isTrue,
      );
      final overlayCall = calls.firstWhere(
        (c) => c.method == ShellIpcMethods.showOverlayBrowser,
      );
      expect(
        (overlayCall.arguments as Map)['targetUrl'],
        'https://preview.hnp.test/demo',
      );
      final combinedLog = logs.join('\n');
      expect(combinedLog.contains('[REDACTED]'), isTrue);
      expect(combinedLog.contains('super-secret-token'), isFalse);
      expect(combinedLog.contains('https://secret.example/x'), isFalse);
    },
  );
}
