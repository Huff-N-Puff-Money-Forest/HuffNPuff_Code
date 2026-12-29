import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huff_n_puff/app.dart';
import 'package:huff_n_puff/data/game_constants.dart';
import 'package:huff_n_puff/data/save_state.dart';
import 'package:huff_n_puff/native_shell/bgm_arbiter.dart';
import 'package:huff_n_puff/native_shell/bridge_gateway.dart';
import 'package:huff_n_puff/platform_bootstrap.dart';
import 'package:huff_n_puff/services/audio_service.dart';
import 'package:huff_n_puff/widgets/legal_webview_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('iOS native shell host integration', () {
    testWidgets(
      'iOS startup runs once and Privacy/Support open via openModalBrowser',
      (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final calls = <MethodCall>[];
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(shellBridgeChannel, (call) async {
          calls.add(call);
          if (call.method == ShellIpcMethods.fetchHostEnv) {
            return <String, String>{};
          }
          if (call.method == ShellIpcMethods.openModalBrowser) {
            return null;
          }
          return null;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(shellBridgeChannel, null),
        );

        final store = GameStore();
        await store.load();
        final requestedBefore = BgmArbiter.shared.userAllowsPlayback;
        final mutedBefore = BgmArbiter.shared.isMutedByOverlay;
        final activeBefore = BgmArbiter.shared.activeState.value;

        await tester.pumpWidget(
          ShellLaunchGate(
            child: HuffNPuffApp(storeOverride: store, skipLoading: true),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(
          calls.where((c) => c.method == ShellIpcMethods.fetchHostEnv),
          hasLength(1),
        );
        expect(find.text('ENTER FOREST'), findsOneWidget);

        await tester.tap(find.text('Privacy Policy'));
        await tester.pump(const Duration(milliseconds: 200));

        var webCalls = calls
            .where((c) => c.method == ShellIpcMethods.openModalBrowser)
            .toList();
        expect(webCalls, hasLength(1));
        expect(webCalls.single.arguments, <String, Object>{
          'targetUrl': GameConst.privacyRemoteUrl,
          'allowDismiss': true,
          'title': 'Privacy Policy',
          'localAssetPath': GameConst.privacyLocalAsset,
        });
        expect(find.byType(LegalWebViewPage), findsNothing);
        expect(BgmArbiter.shared.userAllowsPlayback, requestedBefore);
        expect(BgmArbiter.shared.isMutedByOverlay, mutedBefore);
        expect(BgmArbiter.shared.activeState.value, activeBefore);

        await tester.tap(find.text('ENTER FOREST'));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('ADVENTURE'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.settings_rounded));
        await tester.pump(const Duration(milliseconds: 400));

        await tester.ensureVisible(find.text('Privacy Policy'));
        await tester.tap(find.text('Privacy Policy'));
        await tester.pump(const Duration(milliseconds: 200));

        webCalls = calls
            .where((c) => c.method == ShellIpcMethods.openModalBrowser)
            .toList();
        expect(webCalls, hasLength(2));
        expect(webCalls[1].arguments, <String, Object>{
          'targetUrl': GameConst.privacyRemoteUrl,
          'allowDismiss': true,
          'title': 'Privacy Policy',
          'localAssetPath': GameConst.privacyLocalAsset,
        });
        expect(find.byType(LegalWebViewPage), findsNothing);

        await tester.ensureVisible(find.text('Support'));
        await tester.tap(find.text('Support'));
        await tester.pump(const Duration(milliseconds: 200));

        webCalls = calls
            .where((c) => c.method == ShellIpcMethods.openModalBrowser)
            .toList();
        expect(webCalls, hasLength(3));
        expect(webCalls[2].arguments, <String, Object>{
          'targetUrl': GameConst.supportRemoteUrl,
          'allowDismiss': true,
          'title': 'Support',
          'localAssetPath': GameConst.supportLocalAsset,
        });
        expect(find.byType(LegalWebViewPage), findsNothing);
        expect(BgmArbiter.shared.userAllowsPlayback, requestedBefore);
        expect(BgmArbiter.shared.isMutedByOverlay, mutedBefore);
        expect(BgmArbiter.shared.activeState.value, activeBefore);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'iOS WebView host error surfaces SnackBar feedback without pushing fallback page',
      (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(shellBridgeChannel, (call) async {
          if (call.method == ShellIpcMethods.fetchHostEnv) {
            return <String, String>{};
          }
          if (call.method == ShellIpcMethods.openModalBrowser) {
            throw PlatformException(
              code: 'presenter_busy',
              message: 'Another page is currently open',
            );
          }
          return null;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(shellBridgeChannel, null),
        );

        final store = GameStore();
        await store.load();

        await tester.pumpWidget(
          ShellLaunchGate(
            child: HuffNPuffApp(storeOverride: store, skipLoading: true),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        await tester.tap(find.text('Privacy Policy'));
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('Another page is currently open'), findsOneWidget);
        expect(find.byType(LegalWebViewPage), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'Non-iOS preserves LegalWebViewPage and does not invoke iOS shell channel',
      (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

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

        final store = GameStore();
        await store.load();

        await tester.pumpWidget(
          ShellLaunchGate(
            child: HuffNPuffApp(storeOverride: store, skipLoading: true),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));

        await tester.tap(find.text('Privacy Policy'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.byType(LegalWebViewPage), findsOneWidget);
        expect(calls, isEmpty);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    test('AudioService respects BgmArbiter mute without mutating user setting', () async {
      final store = GameStore();
      await store.load();
      await AudioService.instance.init();

      final owner = Object();
      addTearDown(() {
        BgmArbiter.shared.releaseMute(owner);
        AudioService.instance.updateSettings(
          sfx: true,
          music: true,
          haptic: true,
        );
      });

      expect(store.music, isTrue);
      expect(AudioService.instance.musicEnabled, isTrue);
      expect(BgmArbiter.shared.userAllowsPlayback, isTrue);
      expect(BgmArbiter.shared.activeState.value, isTrue);

      BgmArbiter.shared.acquireMute(owner);
      expect(BgmArbiter.shared.activeState.value, isFalse);
      expect(AudioService.instance.musicEnabled, isTrue);
      expect(store.music, isTrue);

      store.toggleSetting('music');
      expect(store.music, isFalse);
      expect(AudioService.instance.musicEnabled, isFalse);
      expect(BgmArbiter.shared.userAllowsPlayback, isFalse);

      BgmArbiter.shared.releaseMute(owner);
      expect(BgmArbiter.shared.isMutedByOverlay, isFalse);
      expect(BgmArbiter.shared.activeState.value, isFalse);

      store.toggleSetting('music');
      expect(store.music, isTrue);
      expect(BgmArbiter.shared.activeState.value, isTrue);
    });
  });
}
