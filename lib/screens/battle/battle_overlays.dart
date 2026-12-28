import 'package:material_ui/material_ui.dart';
import '../../data/game_constants.dart';
import '../../data/save_state.dart';
import '../../services/audio_service.dart';
import '../../theme/game_theme.dart';
import '../../widgets/game_button.dart';
import 'battle_engine.dart';
import 'battle_models.dart';

/// All battle modal overlays (Wave Banner, Wave Choice, Upgrade Cards,
/// Ally Recruit, Pause, Result, and First-Run Tutorial Bubble).
class BattleOverlays extends StatelessWidget {
  final BattleEngine engine;
  final VoidCallback onExitToHub;
  final VoidCallback onRestart;

  const BattleOverlays({
    super.key,
    required this.engine,
    required this.onExitToHub,
    required this.onRestart,
  });

  @override
  Widget build(BuildContext context) {
    final store = engine.store;
    switch (engine.modal) {
      case BattleModalState.none:
        if (engine.isTutorialActive) {
          return _TutorialBubble(engine: engine);
        }
        return const SizedBox.shrink();
      case BattleModalState.pause:
        return _PauseOverlay(engine: engine);
      case BattleModalState.waveBanner:
        return _WaveBannerOverlay(engine: engine);
      case BattleModalState.waveChoice:
        return _WaveChoiceOverlay(engine: engine);
      case BattleModalState.upgradeCards:
        return _UpgradeCardsOverlay(engine: engine);
      case BattleModalState.allyRecruit:
        return _AllyRecruitOverlay(engine: engine);
      case BattleModalState.result:
        return _ResultOverlay(
          engine: engine,
          store: store,
          onRestart: onRestart,
          onHome: onExitToHub,
        );
    }
  }
}

class _WaveBannerOverlay extends StatelessWidget {
  final BattleEngine engine;
  const _WaveBannerOverlay({required this.engine});

  @override
  Widget build(BuildContext context) {
    final tr = engine.store.tr;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        AudioService.instance.tap();
        engine.dismissWaveBanner();
      },
      child: Container(
        color: Colors.black.withValues(alpha: 0.72),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.85, end: 1.0),
          duration: const Duration(milliseconds: 340),
          curve: Curves.easeOutBack,
          builder: (_, sc, child) => Transform.scale(scale: sc, child: child),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${tr('WAVE')} ${engine.wave}/10',
                style: GameTheme.outlinedTitle(
                  size: 16,
                  fill: GameTheme.goldGlow,
                  stroke: GameTheme.woodDark,
                  letterSpacing: 3.0,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                tr('COMPLETE').toUpperCase(),
                style: GameTheme.outlinedTitle(
                  size: 38,
                  fill: Colors.white,
                  stroke: GameTheme.woodDark,
                  letterSpacing: 2.2,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '${engine.gold} ${tr('gold collected ·')} ${engine.kills} ${tr('wolves down')}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: GameTheme.inkCream,
                ),
              ),
              const SizedBox(height: 28),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                decoration: BoxDecoration(
                  color: GameTheme.goldMid.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: GameTheme.goldGlow, width: 1.6),
                ),
                child: Text(
                  tr(engine.wave >= 10 ? 'TAP TO CLAIM' : 'TAP TO CONTINUE'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.8,
                    color: GameTheme.goldGlow,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WaveChoiceOverlay extends StatelessWidget {
  final BattleEngine engine;
  const _WaveChoiceOverlay({required this.engine});

  @override
  Widget build(BuildContext context) {
    final tr = engine.store.tr;
    return Container(
      color: Colors.black.withValues(alpha: 0.80),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            tr('Wave Reward').toUpperCase(),
            style: GameTheme.outlinedTitle(
              size: 24,
              fill: GameTheme.goldGlow,
              stroke: GameTheme.woodDark,
              letterSpacing: 1.8,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr('Pick one'),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: GameTheme.inkCream,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _ChoiceBigCard(
                  iconWidget: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [GameTheme.goldTop, GameTheme.goldBot],
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(color: GameTheme.woodDark, width: 2.5),
                    ),
                    child: const Icon(
                      Icons.bolt_rounded,
                      size: 36,
                      color: GameTheme.woodDark,
                    ),
                  ),
                  title: tr('Power Up'),
                  desc: tr('Choose one of three upgrades. Lasts this run only.'),
                  pill: tr('THIS RUN'),
                  pillBg: GameTheme.greenMid,
                  onTap: () {
                    AudioService.instance.tap();
                    engine.chooseWaveReward('power');
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ChoiceBigCard(
                  iconWidget: Image.asset(
                    'assets/images/chest_gold.png',
                    width: 68,
                    height: 68,
                  ),
                  title: tr('Gem Chest'),
                  desc: tr('A chest drops nearby. Open it to collect diamonds.'),
                  pill: tr('ACCOUNT'),
                  pillBg: GameTheme.blueMid,
                  onTap: () {
                    AudioService.instance.tap();
                    engine.chooseWaveReward('chest');
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChoiceBigCard extends StatelessWidget {
  final Widget iconWidget;
  final String title;
  final String desc;
  final String pill;
  final Color pillBg;
  final VoidCallback onTap;

  const _ChoiceBigCard({
    required this.iconWidget,
    required this.title,
    required this.desc,
    required this.pill,
    required this.pillBg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [GameTheme.parchmentTop, GameTheme.parchmentBot],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: GameTheme.goldMid, width: 3),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            iconWidget,
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: GameTheme.inkDark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              desc,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                height: 1.4,
                color: GameTheme.inkMuted,
              ),
            ),
            const SizedBox(height: 12),
            FantasyPill(text: pill, bg: pillBg, fg: Colors.white),
          ],
        ),
      ),
    );
  }
}

class _UpgradeCardsOverlay extends StatelessWidget {
  final BattleEngine engine;
  const _UpgradeCardsOverlay({required this.engine});

  @override
  Widget build(BuildContext context) {
    final tr = engine.store.tr;
    return Container(
      color: Colors.black.withValues(alpha: 0.82),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            tr('Choose an Upgrade').toUpperCase(),
            style: GameTheme.outlinedTitle(
              size: 22,
              fill: GameTheme.goldGlow,
              stroke: GameTheme.woodDark,
              letterSpacing: 1.6,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr('Pick a card to boost this run'),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: GameTheme.inkCream,
            ),
          ),
          const SizedBox(height: 16),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: List.generate(engine.offeredCards.length, (idx) {
              final c = engine.offeredCards[idx];
              final map = c.isWaveCard ? engine.waveCards : engine.cards;
              final curLv = map[c.id] ?? 0;
              final nextVal = c.vals[curLv.clamp(0, 4)];
              final valTxt =
                  '$nextVal${c.unit == ' tile' ? ' ${tr('tile')}' : c.unit}';

              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    left: idx == 0 ? 0 : 4,
                    right: idx == engine.offeredCards.length - 1 ? 0 : 4,
                  ),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.0, end: 1.0),
                    duration: Duration(milliseconds: 280 + idx * 75),
                    curve: Curves.easeOutBack,
                    builder: (_, v, child) => Transform.translate(
                      offset: Offset(0, (1 - v) * 26),
                      child: Opacity(opacity: v.clamp(0.0, 1.0), child: child),
                    ),
                    child: GestureDetector(
                      onTap: () {
                        AudioService.instance.tap();
                        engine.pickUpgradeCard(c);
                      },
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 205),
                        padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: c.active
                                ? const [Color(0xFFFFF1D0), Color(0xFFF3C984)]
                                : const [
                                    GameTheme.parchmentTop,
                                    GameTheme.parchmentBot,
                                  ],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: c.active
                                ? const Color(0xFFFF7A2F)
                                : GameTheme.goldMid,
                            width: 2.6,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (c.active
                                      ? const Color(0xFFFF7A2F)
                                      : Colors.black)
                                  .withValues(alpha: 0.35),
                              blurRadius: 12,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (c.active)
                              Container(
                                margin: const EdgeInsets.only(bottom: 5),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFF6B24),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  tr('ACTIVE'),
                                  style: const TextStyle(
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: c.accent.withValues(alpha: 0.20),
                                shape: BoxShape.circle,
                                border: Border.all(color: c.accent, width: 2),
                              ),
                              child: Icon(c.icon, color: c.accent, size: 22),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              tr(c.title),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                                color: GameTheme.inkDark,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tr(c.desc),
                              textAlign: TextAlign.center,
                              maxLines: 3,
                              style: const TextStyle(
                                fontSize: 9.5,
                                color: GameTheme.inkMuted,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '+$valTxt',
                              style: GameTheme.outlinedTitle(
                                size: 20,
                                fill: GameTheme.goldMid,
                                stroke: GameTheme.woodDark,
                                letterSpacing: 0.2,
                              ),
                            ),
                            const SizedBox(height: 7),
                            // 5-pip level progress
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(
                                5,
                                (i) => Container(
                                  width: 11,
                                  height: 4.5,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(3),
                                    color: i < curLv
                                        ? GameTheme.greenMid
                                        : (i == curLv
                                            ? GameTheme.goldMid
                                            : GameTheme.woodBorder
                                                .withValues(alpha: 0.22)),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              tr(c.isWaveCard ? 'WAVE REWARD' : 'TAP TO CHOOSE'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                                color: c.isWaveCard
                                    ? GameTheme.blueBot
                                    : GameTheme.woodBorder,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
            ),
          ),
          if (!engine.rerollUsedThisRun) ...[
            const SizedBox(height: 18),
            SizedBox(
              width: 210,
              child: GameButton(
                label: tr('REROLL'),
                icon: Icons.casino_rounded,
                height: 44,
                fontSize: 13,
                style: GameButtonStyle.ghost,
                onTap: engine.rerollUpgradeCards,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr('1 free reroll per run'),
              style: TextStyle(
                fontSize: 10,
                color: GameTheme.inkCream.withValues(alpha: 0.65),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AllyRecruitOverlay extends StatelessWidget {
  final BattleEngine engine;
  const _AllyRecruitOverlay({required this.engine});

  @override
  Widget build(BuildContext context) {
    final tr = engine.store.tr;
    const keys = ['straw', 'wood', 'brick'];

    return Container(
      color: Colors.black.withValues(alpha: 0.82),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            tr('Choose Your First Ally').toUpperCase(),
            textAlign: TextAlign.center,
            style: GameTheme.outlinedTitle(
              size: 21,
              fill: GameTheme.goldGlow,
              stroke: GameTheme.woodDark,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr('One companion joins this run'),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: GameTheme.inkCream,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: keys.map((k) {
              final a = kAllies[k]!;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: GestureDetector(
                    onTap: () {
                      AudioService.instance.levelUp();
                      engine.pickAlly(k);
                    },
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            GameTheme.parchmentTop,
                            GameTheme.parchmentBot,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: GameTheme.goldMid, width: 2.5),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            tr(a.name),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: GameTheme.inkDark,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Image.asset(
                            'assets/images/${a.img}',
                            width: 72,
                            height: 72,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            tr(a.desc),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            style: const TextStyle(
                              fontSize: 10,
                              color: GameTheme.inkMuted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          FantasyPill.green(tr('TAP TO CHOOSE')),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _PauseOverlay extends StatelessWidget {
  final BattleEngine engine;
  const _PauseOverlay({required this.engine});

  @override
  Widget build(BuildContext context) {
    final tr = engine.store.tr;
    final rows = [
      (tr('Level'), tr(engine.levelDef.name)),
      (tr('Wave'), '${engine.wave} / 10'),
      (tr('Hero level'), '${engine.lvl}'),
      (tr('Gold this run'), '${engine.gold}'),
      (tr('Wolves defeated'), '${engine.kills}'),
    ];
    return Container(
      color: Colors.black.withValues(alpha: 0.78),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 372),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [GameTheme.parchmentTop, GameTheme.parchmentBot],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: GameTheme.woodBorder, width: 3.5),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 48,
              width: double.infinity,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [GameTheme.woodHeaderTop, GameTheme.woodHeaderBot],
                ),
                borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
              ),
              child: Text(
                tr('Paused').toUpperCase(),
                style: GameTheme.outlinedTitle(
                  size: 16,
                  fill: GameTheme.inkLight,
                  stroke: GameTheme.woodDark,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: GameTheme.parchmentTile,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFD2AE76)),
                    ),
                    child: Column(
                      children: rows
                          .map(
                            (r) => Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    r.$1,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: GameTheme.inkMuted,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    r.$2,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: GameTheme.inkDark,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    tr('Quitting ends the run and banks what you earned.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: GameTheme.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        flex: 6,
                        child: GameButton(
                          label: tr('Resume'),
                          style: GameButtonStyle.green,
                          height: 46,
                          onTap: engine.resumeFromPause,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 4,
                        child: GameButton(
                          label: tr('Quit'),
                          style: GameButtonStyle.red,
                          height: 46,
                          onTap: engine.quitRun,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultOverlay extends StatelessWidget {
  final BattleEngine engine;
  final GameStore store;
  final VoidCallback onRestart;
  final VoidCallback onHome;

  const _ResultOverlay({
    required this.engine,
    required this.store,
    required this.onRestart,
    required this.onHome,
  });

  @override
  Widget build(BuildContext context) {
    final tr = store.tr;
    final secs = engine.elapsedRunSec.round();
    final mm = secs ~/ 60;
    final ss = (secs % 60).toString().padLeft(2, '0');
    final clearedWaves = engine.won ? 10 : (engine.wave - 1).clamp(0, 10);

    return Container(
      color: Colors.black.withValues(alpha: 0.78),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 382, maxHeight: 580),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 22),
              padding: const EdgeInsets.fromLTRB(16, 36, 16, 16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [GameTheme.parchmentTop, GameTheme.parchmentBot],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: GameTheme.woodBorder, width: 3.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.55),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Stars
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(3, (i) {
                      final lit = i < engine.lastResultStars;
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(
                          lit ? Icons.star_rounded : Icons.star_outline_rounded,
                          size: i == 1 ? 40 : 32,
                          color: lit
                              ? GameTheme.goldMid
                              : GameTheme.woodBorder.withValues(alpha: 0.35),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          // Stats block
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: GameTheme.parchmentTile,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFD2AE76)),
                            ),
                            child: Column(
                              children: [
                                _statRow(tr('Explored Time'), '$mm:$ss'),
                                _statRow(tr('Enemies Defeated'), '${engine.kills}'),
                                _statRow(tr('Waves Cleared'), '$clearedWaves / 10'),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          // Reward strip (Gold this run / Diamonds banked / Chest)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _rewardChip(
                                'icon_coin.png',
                                '${engine.gold}',
                                GameTheme.inkDark,
                              ),
                              _rewardChip(
                                'icon_diamond.png',
                                '+${engine.lastResultGems}',
                                GameTheme.blueBot,
                              ),
                              _rewardChip(
                                'chest_wood.png',
                                '+${engine.lastResultChests}',
                                GameTheme.woodBorder,
                              ),
                            ],
                          ),
                          if (engine.gearDrops.isNotEmpty) ...[
                            SectionHeader(tr('Gear Obtained')),
                            ...engine.gearDrops.map((gd) {
                              final slot = gearSlotById(gd.slotId);
                              final col = GameTheme.rarityColor(gd.rarity);
                              return ParchmentTile(
                                borderColor: col,
                                backgroundColor: GameTheme.rarityBg(gd.rarity),
                                leading: Icon(slot.icon, color: col, size: 22),
                                trailing: Text(
                                  gd.duplicateGems > 0
                                      ? '+${gd.duplicateGems} 💎'
                                      : '${tr(slot.desc)} +${slot.vals[gd.rarity - 1]}${slot.unit}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                    color: gd.duplicateGems > 0
                                        ? GameTheme.blueBot
                                        : col,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tr(slot.name),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w900,
                                        color: GameTheme.inkDark,
                                      ),
                                    ),
                                    Text(
                                      gd.duplicateGems > 0
                                          ? '${tr('Duplicate')} · ${tr(kGearRarities[gd.rarity - 1])}'
                                          : tr(kGearRarities[gd.rarity - 1]),
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: GameTheme.inkMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  // Diamond Revive (only on defeat, once per run, NO ads)
                  if (!engine.won) ...[
                    GameButton(
                      label: engine.reviveUsed
                          ? tr('Used')
                          : tr('Revive · 60'),
                      height: 44,
                      fontSize: 13.5,
                      style: engine.reviveUsed
                          ? GameButtonStyle.ghost
                          : GameButtonStyle.blue,
                      trailing: engine.reviveUsed
                          ? null
                          : Image.asset(
                              'assets/images/icon_diamond.png',
                              width: 16,
                              height: 16,
                            ),
                      onTap: engine.reviveUsed
                          ? null
                          : () => engine.reviveWithDiamonds(),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: GameButton(
                          label: tr('RESTART'),
                          style: GameButtonStyle.green,
                          height: 48,
                          onTap: onRestart,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GameButton(
                          label: tr('HOME'),
                          style: GameButtonStyle.gold,
                          height: 48,
                          onTap: onHome,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Tilted red/gold ribbon title banner
            Transform.rotate(
              angle: -0.025,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: engine.won
                        ? const [GameTheme.greenTop, GameTheme.greenBot]
                        : const [GameTheme.redTop, GameTheme.redBot],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: GameTheme.goldGlow, width: 2.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Text(
                  tr(engine.won ? 'Level Clear' : 'Adventure Over')
                      .toUpperCase(),
                  style: GameTheme.outlinedTitle(
                    size: 20,
                    fill: Colors.white,
                    stroke: GameTheme.woodDark,
                    letterSpacing: 1.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statRow(String label, String val) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: GameTheme.inkMuted,
            ),
          ),
          Text(
            val,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: GameTheme.inkDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _rewardChip(String asset, String txt, Color col) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: GameTheme.parchmentTile,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD2AE76)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset('assets/images/$asset', width: 26, height: 26),
          const SizedBox(width: 6),
          Text(
            txt,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: col,
            ),
          ),
        ],
      ),
    );
  }
}

class _TutorialBubble extends StatelessWidget {
  final BattleEngine engine;
  const _TutorialBubble({required this.engine});

  static const _steps = [
    (
      title: 'Drag anywhere to move',
      body:
          'Press and drag on the field — a floating stick appears under your thumb and Huff walks that way. Wolves cannot hurt you while this guide is open, so take your time.',
      needsAction: true,
    ),
    (
      title: 'You never tap to shoot',
      body:
          'Huff blows at the nearest wolf all by himself. Your only job is to keep moving and stay out of the pack.',
      needsAction: false,
    ),
    (
      title: 'Collect the gold',
      body:
          'Wolves drop coins. Walk close and the coins fly to you. Gold is experience inside a run — the bar at the top left.',
      needsAction: true,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final tr = engine.store.tr;
    final idx = engine.tutStep.clamp(0, _steps.length - 1);
    final st = _steps[idx];

    return SafeArea(
      child: Stack(
        children: [
          // Top-right SKIP button
          Positioned(
            top: 96,
            right: 14,
            child: GestureDetector(
              onTap: () {
                AudioService.instance.tap();
                engine.skipTutorial();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xDD14100C),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: GameTheme.goldMid, width: 1.5),
                ),
                child: Text(
                  tr('SKIP'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: GameTheme.goldGlow,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ),
          ),
          // Bottom-left parchment bubble leaving 96px clearance for right buttons
          Positioned(
            left: 14,
            right: 98,
            bottom: 24,
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [GameTheme.parchmentTop, GameTheme.parchmentBot],
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: GameTheme.goldMid, width: 2.4),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.48),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tr(st.title),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      color: GameTheme.inkDark,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    tr(st.body),
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.45,
                      color: GameTheme.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: List.generate(
                          _steps.length,
                          (i) => Container(
                            width: i == idx ? 14 : 7,
                            height: 7,
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              color: i <= idx
                                  ? GameTheme.greenMid
                                  : GameTheme.woodBorder.withValues(alpha: 0.25),
                            ),
                          ),
                        ),
                      ),
                      GameButton(
                        label: tr(st.needsAction ? 'SHOW ME' : 'GOT IT'),
                        expand: false,
                        height: 32,
                        fontSize: 10.5,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        style: GameButtonStyle.green,
                        onTap: engine.advanceTutorialManual,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
