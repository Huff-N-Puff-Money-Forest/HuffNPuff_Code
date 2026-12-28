import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huff_n_puff/app.dart';
import 'package:huff_n_puff/data/game_constants.dart';
import 'package:huff_n_puff/data/i18n.dart';
import 'package:huff_n_puff/data/save_state.dart';
import 'package:huff_n_puff/screens/battle/battle_engine.dart';
import 'package:huff_n_puff/screens/battle/battle_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Game constants & economy', () {
    test('Trials 15 ranks total cost matches design (795 diamonds)', () {
      int total = 0;
      for (int i = 0; i < 15; i++) {
        total += trialCostFor(i);
      }
      expect(total, 795);
      final maxStats = trialStatsFor(14);
      expect(maxStats.hp, greaterThan(200));
      expect(maxStats.rArmor, closeTo(11.2, 0.01));
    });

    test('Wind Workshop 5 gusts total cost matches design (1800 diamonds)', () {
      int total = 0;
      for (final g in kGustDefs) {
        for (int lv = 0; lv < 5; lv++) {
          total += g.costForLevel(lv);
        }
      }
      expect(total, 1800);
    });

    test('Supported languages default to English without Chinese', () {
      expect(GameI18n.supportedLangs.any((e) => e.$1 == 'zh'), isFalse);
      expect(GameI18n.tr('zh', 'ENTER FOREST'), 'ENTER FOREST');
      expect(GameI18n.tr('ja', 'ENTER FOREST'), '森へ入る');
      expect(GameI18n.tr('es', 'ENTER FOREST'), 'Entrar al Bosque');
    });

    test('GameStore daily gift, tasks, achievements, gear & persistence', () async {
      final store = GameStore();
      await store.load();
      expect(store.gems, 60);

      // Daily free forest gift once per day
      expect(store.canClaimDailyGift, isTrue);
      expect(store.claimDailyGift(), isTrue);
      expect(store.gems, 70);
      expect(store.canClaimDailyGift, isFalse);
      expect(store.claimDailyGift(), isFalse);

      // Gear bonus across all 7 slots including Cloak
      store.gear['helm'] = 3; // +17% HP
      store.gear['cloak'] = 2; // +4 Ranged Armor
      expect(store.gearBonus.hp, 17);
      expect(store.gearBonus.rArmor, 4);

      // Daily Task completion & claim
      store.addTaskProgress('boss', 1);
      final bossTask = kTaskDefs.firstWhere((t) => t.id == 'boss');
      expect(store.isTaskReady(bossTask), isTrue);
      expect(store.claimTask(bossTask), 9);
      expect(store.gems, 79);

      // Achievement multi-tier claim
      store.runs = 3; // tiers 1 & 3 -> 6 + 9 = 15 gems
      final regularAch = kAchDefs.firstWhere((a) => a.id == 'runs');
      expect(store.achReadyLevels(regularAch), 2);
      expect(store.claimAchievement(regularAch), 15);
      expect(store.gems, 94);
    });
  });

  group('BattleEngine 60fps simulation', () {
    test('Starts level, spawns dormant foes, handles XP upgrade & free reroll', () async {
      final store = GameStore();
      await store.load();
      store.tutorialDone = true;
      store.gust['ember'] = 2;
      store.gust['frost'] = 2;
      store.gust['poison'] = 2;

      final engine = BattleEngine(store: store);
      engine.startRun(1);

      expect(engine.wave, 1);
      expect(engine.foes.length, greaterThan(40));

      // Move hero right and step several frames
      engine.setMoveInput(1.0, 0.0);
      final startX = engine.px;
      for (int i = 0; i < 30; i++) {
        engine.step(0.016);
      }
      expect(engine.px, greaterThan(startX));

      // Trigger upgrade card modal via XP threshold
      engine.coins.add(CoinDrop(x: engine.px, y: engine.py, vx: 0, vy: 0));
      engine.xp = engine.xpNeed - 1;
      engine.step(0.016);
      expect(engine.modal, BattleModalState.upgradeCards);
      expect(engine.offeredCards.length, 3);
      expect(engine.rerollUsedThisRun, isFalse);

      // Use 1-per-run free reroll
      engine.rerollUpgradeCards();
      expect(engine.rerollUsedThisRun, isTrue);

      // Pick first card and resume combat
      engine.pickUpgradeCard(engine.offeredCards.first);
      expect(engine.modal, BattleModalState.none);
      expect(engine.paused, isFalse);

      engine.dispose();
    });

    test('Diamond revive works once per run and costs 60 gems', () async {
      final store = GameStore();
      await store.load();
      store.tutorialDone = true;
      store.gems = 120;

      final engine = BattleEngine(store: store);
      engine.startRun(1);
      engine.quitRun();
      expect(engine.over, isTrue);
      expect(engine.won, isFalse);

      expect(engine.reviveWithDiamonds(), isTrue);
      expect(engine.over, isFalse);
      expect(engine.reviveUsed, isTrue);
      expect(store.gems, 60);

      // Second revive attempt in same run is blocked
      engine.quitRun();
      expect(engine.reviveWithDiamonds(), isFalse);
      engine.dispose();
    });
  });

  group('Widget flow (offline, no login, no ads)', () {
    testWidgets('Title screen enters Hub without login and opens Settings',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final store = GameStore();
      await store.load();

      await tester.pumpWidget(
        HuffNPuffApp(storeOverride: store, skipLoading: true),
      );
      await tester.pump(const Duration(milliseconds: 400));

      // Offline Title screen has ENTER FOREST and NO login buttons
      expect(find.text('ENTER FOREST'), findsOneWidget);
      expect(find.textContaining('Apple'), findsNothing);
      expect(find.textContaining('Guest'), findsNothing);

      // Tap ENTER FOREST -> enters Hub
      await tester.tap(find.text('ENTER FOREST'));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('ADVENTURE'), findsOneWidget);
      expect(find.text('Huff'), findsOneWidget);

      // Open Settings and verify Privacy Policy, Support & language buttons exist
      await tester.tap(find.byIcon(Icons.settings_rounded));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.text('Support'), findsOneWidget);
      expect(find.text(GameConst.supportEmail), findsOneWidget);
      expect(find.text('Terms of Service'), findsNothing);
      expect(find.text('ZH'), findsNothing);
      expect(find.text('EN'), findsOneWidget);

      // Verify remote-first URLs & local HTML fallback assets are configured
      expect(
        GameConst.privacyRemoteUrl,
        'https://huff-n-puff-money-forest.github.io/HuffNPuff/privacy-policy.html',
      );
      expect(
        GameConst.supportRemoteUrl,
        'https://huff-n-puff-money-forest.github.io/HuffNPuff/support.html',
      );
      expect(GameConst.privacyLocalAsset, 'assets/legal/privacy.html');
      expect(GameConst.supportLocalAsset, 'assets/legal/support.html');

      // Close Settings, open Adventure levels, launch Level 1 Battle
      await tester.tap(find.text('Done'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('ADVENTURE'));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Sunny Clearing'), findsOneWidget);

      await tester.tap(find.text('BATTLE!'));
      await tester.pump(const Duration(milliseconds: 450));

      // Battle HUD + Tutorial active on first run
      expect(find.text('WAVE 1/10'), findsOneWidget);
      expect(find.text('SKIP'), findsOneWidget);

      // Open Pause overlay cleanly
      await tester.tap(find.byIcon(Icons.pause_rounded));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('PAUSED'), findsOneWidget);
      expect(find.text('Resume'), findsOneWidget);
    });

    test('Hub collision blocks building bases and pond, keeps paths walkable', () {
      // Previously broken building footprints must now be solid:
      expect(isHubBlocked(150, 620), isTrue); // Gear shed base
      expect(isHubBlocked(210, 745), isTrue); // Chest stump center
      expect(isHubBlocked(90, 495), isTrue); // Wood cabin front/logs
      expect(isHubBlocked(160, 475), isTrue); // Wood cabin side barrel
      expect(isHubBlocked(315, 595), isTrue); // Forge base
      expect(isHubBlocked(215, 835), isTrue); // Pond water

      // Cobblestone paths & behind-roof walkways must remain walkable:
      expect(isHubBlocked(205, 520), isFalse); // Start clearing
      expect(isHubBlocked(145, 665), isFalse); // Path in front of gear shed
      expect(isHubBlocked(310, 650), isFalse); // Path in front of forge
      expect(isHubBlocked(100, 415), isFalse); // Behind wood cabin roof
      expect(isHubBlocked(150, 560), isFalse); // Behind gear shed roof
      expect(isHubBlocked(315, 525), isFalse); // Behind forge roof
      expect(isHubBlocked(210, 695), isFalse); // Behind treasure chest
      expect(isHubBlocked(215, 800), isFalse); // Bottom cobblestone ring
    });

    test('Hub occlusion detects hero behind buildings but not in front', () {
      // Behind Wood Cabin roof -> occluded by cabin
      expect(
        findHubOccluders(95, 420).map((o) => o.id),
        contains('cabin'),
      );
      // In front of Wood Cabin door -> NOT occluded by cabin
      expect(
        findHubOccluders(95, 520).map((o) => o.id),
        isNot(contains('cabin')),
      );

      // Behind Gear Shed roof -> occluded by gear
      expect(
        findHubOccluders(148, 570).map((o) => o.id),
        contains('gear'),
      );
      // In front of Gear Shed -> NOT occluded by gear
      expect(
        findHubOccluders(148, 660).map((o) => o.id),
        isNot(contains('gear')),
      );

      // Behind Forge roof -> occluded by forge
      expect(
        findHubOccluders(315, 530).map((o) => o.id),
        contains('forge'),
      );
      // In front of Forge -> NOT occluded by forge
      expect(
        findHubOccluders(315, 650).map((o) => o.id),
        isNot(contains('forge')),
      );

      // Behind Treasure Chest -> occluded by chest
      expect(
        findHubOccluders(210, 700).map((o) => o.id),
        contains('chest'),
      );
      // In front of Treasure Chest -> NOT occluded by chest
      expect(
        findHubOccluders(210, 795).map((o) => o.id),
        isNot(contains('chest')),
      );
    });

    testWidgets('TitleScreen adapts cleanly across mobile, tablet, and desktop',
        (tester) async {
      final sizes = <Size>[
        const Size(440, 956), // iPhone 16 Pro Max
        const Size(375, 667), // iPhone SE
        const Size(768, 1024), // iPad
        const Size(1280, 800), // Desktop
      ];

      for (final sz in sizes) {
        tester.view.physicalSize = sz;
        tester.view.devicePixelRatio = 1.0;

        final store = GameStore();
        await store.load();

        await tester.pumpWidget(
          HuffNPuffApp(storeOverride: store, skipLoading: true),
        );
        await tester.pump(const Duration(milliseconds: 950));

        expect(tester.takeException(), isNull, reason: 'No overflow at $sz');

        final logoRect = tester.getRect(find.byKey(const Key('title_logo')));
        final btnRect = tester.getRect(find.text('ENTER FOREST'));

        // Logo must sit below the upper character faces and above the CTA button
        expect(logoRect.top, greaterThan(sz.height * 0.34),
            reason: 'Logo should not occlude top pigs/wolf at $sz');
        expect(logoRect.bottom, lessThan(btnRect.top),
            reason: 'Logo must sit above ENTER FOREST button at $sz');
        expect(btnRect.bottom, lessThanOrEqualTo(sz.height),
            reason: 'CTA button must fit on screen at $sz');
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  });
}
