import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huff_n_puff/native_shell/bridge_gateway.dart';
import 'package:huff_n_puff/native_shell/shell_coordinator.dart';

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
    'Retries transient HTTP errors and executes verified signed EVC on 3rd attempt',
    () async {
      final keyPair = await Ed25519().newKeyPair();
      final pubKey = base64Encode((await keyPair.extractPublicKey()).bytes);
      final evc = builder.compileHnpSources(
        builder.collectDartSources(Directory('evc_stub')),
      );
      final signed = await builder.signHnpBytecode(evc, keyPair);

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      var attempts = 0;
      server.listen((req) async {
        attempts++;
        if (attempts < 3) {
          req.response.statusCode = HttpStatus.serviceUnavailable;
          await req.response.close();
          return;
        }
        req.response
          ..statusCode = HttpStatus.ok
          ..add(signed);
        await req.response.close();
      });

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(shellBridgeChannel, (call) async {
        if (call.method == ShellIpcMethods.fetchHostEnv) {
          return <String, String>{
            'HnpPatchEndpoint': 'http://127.0.0.1:${server.port}/patch.evc',
          };
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(shellBridgeChannel, null),
      );

      final coordinator = ShellCoordinator(overridePublicKeyBase64: pubKey);
      addTearDown(coordinator.dispose);
      final outcome = await coordinator.launch();

      expect(attempts, 3);
      expect(outcome, ShellBootOutcome.ready);
    },
  );

  test(
    'Rejects unsigned HTTP EVC and tampered payloads without retrying',
    () async {
      final keyPair = await Ed25519().newKeyPair();
      final otherKeyPair = await Ed25519().newKeyPair();
      final pubKey = base64Encode((await keyPair.extractPublicKey()).bytes);
      final evc = builder.compileHnpSources(
        builder.collectDartSources(Directory('evc_stub')),
      );
      final wrongSigned = await builder.signHnpBytecode(evc, otherKeyPair);
      final tampered = List<int>.from(await builder.signHnpBytecode(evc, keyPair));
      tampered[0] ^= 0xff;

      final payloads = <String, List<int>>{
        '/unsigned': evc,
        '/wrong': wrongSigned,
        '/tampered': tampered,
      };
      final counts = <String, int>{};

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) async {
        counts[req.uri.path] = (counts[req.uri.path] ?? 0) + 1;
        req.response
          ..statusCode = HttpStatus.ok
          ..add(payloads[req.uri.path]!);
        await req.response.close();
      });

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(
        () => messenger.setMockMethodCallHandler(shellBridgeChannel, null),
      );

      for (final path in payloads.keys) {
        messenger.setMockMethodCallHandler(shellBridgeChannel, (call) async {
          if (call.method == ShellIpcMethods.fetchHostEnv) {
            return <String, String>{
              'HnpPatchEndpoint': 'http://127.0.0.1:${server.port}$path',
            };
          }
          return null;
        });
        final coordinator = ShellCoordinator(overridePublicKeyBase64: pubKey);
        addTearDown(coordinator.dispose);
        final outcome = await coordinator.launch();
        expect(outcome, ShellBootOutcome.decodeError);
        expect(counts[path], 1);
      }
    },
  );

  test(
    'Rejects oversized responses immediately without retry',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      var hugeCalls = 0;
      server.listen((req) async {
        hugeCalls++;
        req.response.statusCode = HttpStatus.ok;
        final chunk = List<int>.filled(1024 * 1024, 1);
        for (var i = 0; i < 5; i++) {
          req.response.add(chunk);
        }
        await req.response.close();
      });

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(shellBridgeChannel, (call) async {
        if (call.method == ShellIpcMethods.fetchHostEnv) {
          return <String, String>{
            'HnpPatchEndpoint': 'http://127.0.0.1:${server.port}/huge',
          };
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(shellBridgeChannel, null),
      );

      final coordinator = ShellCoordinator();
      addTearDown(coordinator.dispose);
      final outcome = await coordinator.launch();

      expect(outcome, ShellBootOutcome.fetchError);
      expect(hugeCalls, 1);
    },
  );
}
