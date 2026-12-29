import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huff_n_puff/native_shell/bgm_arbiter.dart';
import 'package:huff_n_puff/native_shell/bridge_gateway.dart';
import 'package:huff_n_puff/native_shell/eval_container.dart';
import 'package:huff_n_puff/native_shell/shell_coordinator.dart';
import 'package:huff_n_puff/native_shell/shell_gate.dart';

import '../../tool/hnp_evc_builder.dart' as builder;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Stub EVC runs cleanly without touching ATT, Meta, BGM, or overlay', () async {
    final stubSources = builder.collectDartSources(Directory('evc_stub'));
    final bytecode = builder.compileHnpSources(stubSources);
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(shellBridgeChannel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(shellBridgeChannel, null),
    );

    final container = EvalPatchContainer.hydrate(bytecode, <String, String>{});
    await container.executeBoot();
    expect(container.acceptsWebEvents, isFalse);
    expect(calls, isEmpty);
    await container.dispose();
  });

  test('ATT wait suspends execution budget timer', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final bytecode = builder.compileHnpSources(<String, String>{
      'entry.dart': '''
Future<void> bootForestModule(Map bridge, Map<String, String> env) async {
  await bridge['askTracking']();
}
''',
    });

    final attCompleter = Completer<int>();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(shellBridgeChannel, (call) {
      if (call.method == ShellIpcMethods.askTrackingConsent) {
        return attCompleter.future;
      }
      return Future<Object?>.value(null);
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(shellBridgeChannel, null),
    );

    final container = EvalPatchContainer.hydrate(bytecode, <String, String>{});
    final future = container.executeBoot(
      budget: const Duration(milliseconds: 120),
    );
    await Future<void>.delayed(const Duration(milliseconds: 220));
    attCompleter.complete(3);
    await future;
    await container.dispose();
  });

  testWidgets('ShellLaunchGate shows ForestBootLoader then unlocks child once', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var envCalls = 0;
    messenger.setMockMethodCallHandler(shellBridgeChannel, (call) async {
      if (call.method == ShellIpcMethods.fetchHostEnv) {
        envCalls++;
        return <String, String>{};
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(shellBridgeChannel, null),
    );

    var hostStarts = 0;
    final coordinator = ShellCoordinator();
    await tester.pumpWidget(
      ShellLaunchGate(
        coordinator: coordinator,
        onHostReady: () async => hostStarts++,
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: Text('ForestReady'),
        ),
      ),
    );
    expect(find.byType(ForestBootLoader), findsOneWidget);
    expect(find.text('ForestReady'), findsNothing);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(envCalls, 1);
    expect(hostStarts, 1);
    expect(find.text('ForestReady'), findsOneWidget);
    expect(await coordinator.launch(), ShellBootOutcome.bypassed);
    expect(envCalls, 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  test('BgmArbiter isolates overlay mutes per owner', () {
    final arbiter = BgmArbiter();
    final a = Object();
    final b = Object();

    arbiter.setUserPreference(true);
    expect(arbiter.activeState.value, isTrue);

    arbiter.acquireMute(a);
    arbiter.acquireMute(b);
    expect(arbiter.activeState.value, isFalse);
    expect(arbiter.userAllowsPlayback, isTrue);

    arbiter.releaseMute(a);
    expect(arbiter.activeState.value, isFalse);

    arbiter.releaseMute(b);
    expect(arbiter.activeState.value, isTrue);
  });
}
