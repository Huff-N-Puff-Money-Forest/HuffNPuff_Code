import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import '../../data/game_constants.dart';
import '../../data/save_state.dart';
import '../../services/asset_cache.dart';
import '../../services/audio_service.dart';
import '../../theme/game_theme.dart';
import '../../widgets/toast_overlay.dart';
import 'battle_engine.dart';
import 'battle_models.dart';
import 'battle_overlays.dart';
import 'battle_painter.dart';

/// Full-screen 60fps Survivor-like battle view combining:
/// - CustomPainter 60fps combat canvas
/// - Responsive floating touch joystick
/// - Commercial glossy top HUD, active buff pills, Boss HP bar
/// - Radial-cooldown Ally & Dash circular action buttons
/// - Floating Wave / Skill / Boss Loot banners + Modal overlays
class BattleScreen extends StatefulWidget {
  final GameStore store;
  final int levelNumber;
  final VoidCallback onExitToHub;
  final BattleEngine? engineOverride;

  const BattleScreen({
    super.key,
    required this.store,
    required this.levelNumber,
    required this.onExitToHub,
    this.engineOverride,
  });

  @override
  State<BattleScreen> createState() => _BattleScreenState();
}

class _BattleScreenState extends State<BattleScreen>
    with SingleTickerProviderStateMixin {
  late final BattleEngine _engine;
  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;

  int? _stickPointer;
  Offset _stickOrigin = Offset.zero;
  Offset _stickDelta = Offset.zero;

  @override
  void initState() {
    super.initState();
    if (widget.engineOverride != null) {
      _engine = widget.engineOverride!;
    } else {
      _engine = BattleEngine(
        store: widget.store,
        onToast: (msg) {
          if (mounted) GameToast.show(context, msg);
        },
      );
      _engine.startRun(widget.levelNumber);
    }

    // Ensure pre-baked terrain map is ready for the exact biome & lighting
    AssetCache.instance.ensureWorldMap(
      _engine.levelDef.bgKey,
      night: _engine.levelDef.night,
    );

    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    if (widget.engineOverride == null) {
      _engine.dispose();
    }
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final dt = _lastElapsed == Duration.zero
        ? 0.016
        : ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lastElapsed = elapsed;
    _engine.step(dt);
    if (mounted) setState(() {});
  }

  void _resetStick() {
    _stickPointer = null;
    _stickDelta = Offset.zero;
    _engine.setMoveInput(0, 0);
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.store.tr;
    final hideHud = _engine.modal == BattleModalState.result;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _engine.modal == BattleModalState.none) {
          _engine.openPause();
        }
      },
      child: Scaffold(
        backgroundColor: GameTheme.stageBg,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // 1. 60fps Canvas Battlefield + Floating Joystick input
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                if (_engine.paused ||
                    _engine.over ||
                    _engine.modal != BattleModalState.none) {
                  return;
                }
                if (_stickPointer != null) return;
                _stickPointer = e.pointer;
                _stickOrigin = e.localPosition;
                _stickDelta = Offset.zero;
              },
              onPointerMove: (e) {
                if (e.pointer != _stickPointer) return;
                if (_engine.paused || _engine.over) {
                  _resetStick();
                  return;
                }
                final d = e.localPosition - _stickOrigin;
                const maxR = 44.0;
                final len = d.distance;
                final clamped = len > maxR ? d * (maxR / len) : d;
                _stickDelta = clamped;
                _engine.setMoveInput(clamped.dx / maxR, clamped.dy / maxR);
              },
              onPointerUp: (e) {
                if (e.pointer == _stickPointer) _resetStick();
              },
              onPointerCancel: (e) {
                if (e.pointer == _stickPointer) _resetStick();
              },
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: BattlePainter(engine: _engine),
                ),
              ),
            ),

            // 2. Floating Joystick visual
            if (_stickPointer != null &&
                !_engine.paused &&
                _engine.modal == BattleModalState.none)
              Positioned(
                left: _stickOrigin.dx - 56,
                top: _stickOrigin.dy - 56,
                child: IgnorePointer(
                  child: _BattleJoystickVisual(delta: _stickDelta),
                ),
              ),

            // 3. Top HUD + Active Buffs + Boss Bar
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: hideHud ? 0.0 : 1.0,
                child: IgnorePointer(
                  ignoring: hideHud,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _TopHudRow(engine: _engine, store: widget.store),
                          const SizedBox(height: 6),
                          if (_engine.boss != null) _BossHpBar(engine: _engine),
                          _ActiveBuffStrip(engine: _engine),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // 4. Non-pausing Wave Complete Floating Banner
            if (_engine.waveFloatTitle != null)
              IgnorePointer(
                child: SafeArea(
                  child: Align(
                    alignment: const Alignment(0, -0.62),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xE628180A), Color(0xE6442810)],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: GameTheme.goldGlow, width: 2),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _engine.waveFloatTitle!,
                            style: GameTheme.outlinedTitle(
                              size: 17,
                              fill: GameTheme.goldGlow,
                              stroke: GameTheme.woodDark,
                            ),
                          ),
                          if (_engine.waveFloatSub != null)
                            Text(
                              _engine.waveFloatSub!,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: GameTheme.inkCream,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // 5. Skill / Powerup Artistic Banner (top 13% height)
            if (_engine.skillBannerTitle != null)
              IgnorePointer(
                child: SafeArea(
                  child: Align(
                    alignment: const Alignment(0, -0.66),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _engine.skillBannerTitle!,
                          textAlign: TextAlign.center,
                          style: GameTheme.outlinedTitle(
                            size: 28,
                            fill: _engine.skillBannerColor,
                            stroke: GameTheme.woodDark,
                            letterSpacing: 2.2,
                          ),
                        ),
                        if (_engine.skillBannerSub != null &&
                            _engine.skillBannerSub!.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(top: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              _engine.skillBannerSub!,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: GameTheme.inkLight,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),

            // 6. Boss Gear Drop Celebration Toast Card
            if (_engine.lootBannerTitle != null)
              IgnorePointer(
                child: SafeArea(
                  child: Align(
                    alignment: const Alignment(0, -0.45),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            GameTheme.parchmentTop,
                            GameTheme.parchmentBot,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: GameTheme.rarityColor(_engine.lootBannerRarity),
                          width: 2.6,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 16,
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _engine.lootBannerTitle!,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: GameTheme.inkDark,
                            ),
                          ),
                          if (_engine.lootBannerSub != null)
                            Text(
                              _engine.lootBannerSub!,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: GameTheme.rarityColor(
                                  _engine.lootBannerRarity,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // 7. Bottom-Right Action Controls (Ally 1, Ally 2, Dash)
            if (!hideHud)
              Positioned(
                right: 14,
                bottom: 24 + MediaQuery.paddingOf(context).bottom,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // Ally Slot 1
                    _CircularSkillButton(
                      asset: _engine.ally1Type != null
                          ? 'assets/images/${kAllies[_engine.ally1Type!]!.img}'
                          : 'assets/images/ally_straw.png',
                      cooldown: _engine.allyCd[0],
                      maxCooldown: 45,
                      locked: _engine.ally1Type == null,
                      readyGlow:
                          _engine.ally1Type != null && _engine.allyCd[0] <= 0,
                      readyBadgeTitle:
                          _engine.ally1Type != null && _engine.allyCd[0] <= 0
                              ? tr('ALLY READY')
                              : null,
                      readyBadgeSub: tr('TAP SUMMON'),
                      onTap: () => _engine.summonAlly(0),
                    ),
                    const SizedBox(height: 12),
                    // Ally Slot 2 (unlocked after clearing Level 1)
                    _CircularSkillButton(
                      asset: 'assets/images/ally_wood.png',
                      cooldown: _engine.allyCd[1],
                      maxCooldown: 60,
                      locked: !widget.store.ally2Unlocked,
                      readyGlow:
                          widget.store.ally2Unlocked && _engine.allyCd[1] <= 0,
                      onTap: () => _engine.summonAlly(1),
                    ),
                    const SizedBox(height: 12),
                    // Dash Button
                    _DashSkillButton(
                      label: tr('DASH'),
                      cooldown: _engine.dashCd,
                      maxCooldown: 6.0,
                      onTap: _engine.triggerDash,
                    ),
                  ],
                ),
              ),

            // 8. Battle Modal & Tutorial Overlays
            BattleOverlays(
              engine: _engine,
              onExitToHub: widget.onExitToHub,
              onRestart: () {
                _resetStick();
                _engine.startRun(_engine.level);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TopHudRow extends StatelessWidget {
  final BattleEngine engine;
  final GameStore store;

  const _TopHudRow({required this.engine, required this.store});

  @override
  Widget build(BuildContext context) {
    final tr = store.tr;
    final hpPct = (engine.hp / engine.hpMax).clamp(0.0, 1.0);
    final trailPct = (engine.displayHp / engine.hpMax).clamp(0.0, 1.0);
    final xpPct = (engine.xp / engine.xpNeed).clamp(0.0, 1.0);
    final totalArmor = engine.armor + cardValue('armor', engine.cards['armor']);
    final wavePct = engine.wave == 10
        ? 1.0
        : ((engine.wave - 1 + (engine.waveKills / math.max(1, engine.quota)).clamp(0.0, 1.0)) /
                10.0)
            .clamp(0.0, 1.0);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left: Avatar + Level + HP + Armor + Golden XP bar
        Expanded(
          flex: 6,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar with LV badge
              Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomCenter,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF281910),
                      border: Border.all(color: GameTheme.goldMid, width: 2.2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/images/${kAvatarAssets[store.avatarIndex]}',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: GameTheme.woodDark,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: GameTheme.goldGlow, width: 1.2),
                      ),
                      child: Text(
                        'LV.${engine.lvl}',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          color: GameTheme.goldGlow,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 8),
              // Bars column
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Glossy HP bar with white damage trail
                    _HudBar(
                      height: 15,
                      pct: hpPct,
                      trailPct: trailPct,
                      colors: const [GameTheme.redTop, GameTheme.redBot],
                      label:
                          '${engine.hp.ceil().clamp(0, engine.hpMax.round())}/${engine.hpMax.round()}',
                    ),
                    if (totalArmor > 0) ...[
                      const SizedBox(height: 3),
                      _HudBar(
                        height: 9,
                        pct: (totalArmor / 30.0).clamp(0.0, 1.0),
                        colors: const [GameTheme.blueTop, GameTheme.blueBot],
                        label: 'ARMOR ${totalArmor.round()}',
                        fontSize: 7.5,
                      ),
                    ],
                    const SizedBox(height: 3),
                    // Golden Coin-XP Bar
                    _HudBar(
                      height: 11,
                      pct: xpPct,
                      colors: const [GameTheme.goldTop, GameTheme.goldBot],
                      label: '${engine.xp}/${engine.xpNeed}',
                      fontSize: 8.5,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        // Right: Wave progress + Coin ring + Pause
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Coin progress capsule with radial ring
                Container(
                  padding: const EdgeInsets.fromLTRB(5, 4, 9, 4),
                  decoration: BoxDecoration(
                    color: const Color(0xD91A120C),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: GameTheme.goldMid, width: 1.5),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CircularProgressIndicator(
                              value: xpPct,
                              strokeWidth: 2.4,
                              backgroundColor: Colors.white24,
                              valueColor: const AlwaysStoppedAnimation(
                                GameTheme.goldGlow,
                              ),
                            ),
                            Image.asset(
                              'assets/images/icon_coin.png',
                              width: 15,
                              height: 15,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${engine.gold}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          color: GameTheme.goldGlow,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                // Pause button
                GestureDetector(
                  onTap: () {
                    AudioService.instance.tap();
                    engine.openPause();
                  },
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xD91A120C),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: GameTheme.goldMid, width: 1.6),
                    ),
                    child: const Icon(
                      Icons.pause_rounded,
                      color: GameTheme.inkLight,
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            // Wave bar
            SizedBox(
              width: 124,
              child: _HudBar(
                height: 15,
                pct: wavePct,
                colors: const [GameTheme.greenTop, GameTheme.greenBot],
                label: '${tr('WAVE')} ${engine.wave}/10',
                fontSize: 9.5,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _HudBar extends StatelessWidget {
  final double height;
  final double pct;
  final double? trailPct;
  final List<Color> colors;
  final String label;
  final double fontSize;

  const _HudBar({
    required this.height,
    required this.pct,
    this.trailPct,
    required this.colors,
    required this.label,
    this.fontSize = 9.5,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xCC160D08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.black.withValues(alpha: 0.7),
          width: 1.4,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (trailPct != null && trailPct! > pct)
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: trailPct!.clamp(0.0, 1.0),
                child: Container(color: Colors.white.withValues(alpha: 0.72)),
              ),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: pct.clamp(0.0, 1.0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: colors,
                  ),
                ),
              ),
            ),
            Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  shadows: const [
                    Shadow(color: Colors.black, blurRadius: 2),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BossHpBar extends StatelessWidget {
  final BattleEngine engine;
  const _BossHpBar({required this.engine});

  @override
  Widget build(BuildContext context) {
    final b = engine.boss!;
    final pct = (b.hp / b.hpMax).clamp(0.0, 1.0);
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xD91E0B0E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GameTheme.redMid, width: 1.8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Image.asset('assets/images/boss_wolf.png', width: 20, height: 20),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  engine.store.tr('THE BIG BAD WOLF').toUpperCase(),
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                    color: Color(0xFFFFB2A8),
                  ),
                ),
              ),
              Text(
                '${b.hp.ceil()} / ${b.hpMax.round()}',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          _HudBar(
            height: 10,
            pct: pct,
            colors: const [Color(0xFFFF7A6E), Color(0xFFC21E1A)],
            label: '',
          ),
        ],
      ),
    );
  }
}

class _ActiveBuffStrip extends StatelessWidget {
  final BattleEngine engine;
  const _ActiveBuffStrip({required this.engine});

  @override
  Widget build(BuildContext context) {
    final active = ['tornado', 'honey', 'clover', 'chili']
        .where((k) => (engine.buffs[k] ?? 0) > 0)
        .toList();
    if (active.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: 6,
        children: active.map((k) {
          final def = kPowerups[k]!;
          final sec = (engine.buffs[k] ?? 0).ceil();
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xD914100C),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: def.color, width: 1.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(def.icon, size: 13, color: def.color),
                const SizedBox(width: 4),
                Text(
                  '${sec}s',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: def.color,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _CircularSkillButton extends StatelessWidget {
  final String asset;
  final double cooldown;
  final double maxCooldown;
  final bool locked;
  final bool readyGlow;
  final String? readyBadgeTitle;
  final String? readyBadgeSub;
  final VoidCallback onTap;

  const _CircularSkillButton({
    required this.asset,
    required this.cooldown,
    required this.maxCooldown,
    required this.locked,
    required this.readyGlow,
    this.readyBadgeTitle,
    this.readyBadgeSub,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final onCd = cooldown > 0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (readyBadgeTitle != null)
          Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xE63B240E), Color(0xE61F1208)],
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: GameTheme.goldGlow, width: 1.6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  readyBadgeTitle!,
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: GameTheme.goldGlow,
                  ),
                ),
                if (readyBadgeSub != null)
                  Text(
                    readyBadgeSub!,
                    style: const TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w700,
                      color: GameTheme.inkLight,
                    ),
                  ),
              ],
            ),
          ),
        GestureDetector(
          onTap: onTap,
          child: Opacity(
            opacity: locked ? 0.52 : 1.0,
            child: Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xE622160D),
                border: Border.all(
                  color: readyGlow ? GameTheme.goldGlow : GameTheme.woodBorder,
                  width: readyGlow ? 3.2 : 2.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: readyGlow
                        ? GameTheme.goldGlow.withValues(alpha: 0.65)
                        : Colors.black.withValues(alpha: 0.45),
                    blurRadius: readyGlow ? 16 : 8,
                  ),
                ],
              ),
              child: ClipOval(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(6),
                      child: Image.asset(asset, fit: BoxFit.contain),
                    ),
                    if (locked)
                      Container(
                        color: Colors.black.withValues(alpha: 0.56),
                        child: const Icon(
                          Icons.lock_rounded,
                          color: Colors.white70,
                          size: 24,
                        ),
                      )
                    else if (onCd)
                      CustomPaint(
                        painter: _RadialCooldownPainter(
                          fraction: (cooldown / maxCooldown).clamp(0.0, 1.0),
                        ),
                        child: Center(
                          child: Text(
                            '${cooldown.ceil()}',
                            style: GameTheme.outlinedTitle(
                              size: 18,
                              fill: Colors.white,
                              stroke: Colors.black,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DashSkillButton extends StatelessWidget {
  final String label;
  final double cooldown;
  final double maxCooldown;
  final VoidCallback onTap;

  const _DashSkillButton({
    required this.label,
    required this.cooldown,
    required this.maxCooldown,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final onCd = cooldown > 0;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 62,
        height: 62,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [GameTheme.blueTop, GameTheme.blueBot],
          ),
          border: Border.all(
            color: onCd ? GameTheme.blueLip : Colors.white,
            width: 2.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipOval(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.fast_forward_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
              if (onCd)
                CustomPaint(
                  painter: _RadialCooldownPainter(
                    fraction: (cooldown / maxCooldown).clamp(0.0, 1.0),
                  ),
                  child: Center(
                    child: Text(
                      '${cooldown.ceil()}',
                      style: GameTheme.outlinedTitle(
                        size: 18,
                        fill: Colors.white,
                        stroke: Colors.black,
                      ),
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

class _RadialCooldownPainter extends CustomPainter {
  final double fraction;
  const _RadialCooldownPainter({required this.fraction});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    final path = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(
        Rect.fromCircle(center: center, radius: r),
        -math.pi / 2,
        math.pi * 2 * fraction,
        false,
      )
      ..close();
    canvas.drawPath(
      path,
      Paint()..color = Colors.black.withValues(alpha: 0.68),
    );
  }

  @override
  bool shouldRepaint(covariant _RadialCooldownPainter old) =>
      old.fraction != fraction;
}

class _BattleJoystickVisual extends StatelessWidget {
  final Offset delta;
  const _BattleJoystickVisual({required this.delta});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 112,
      height: 112,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.black.withValues(alpha: 0.24),
        border: Border.all(
          color: GameTheme.goldGlow.withValues(alpha: 0.68),
          width: 2.2,
        ),
      ),
      child: Center(
        child: Transform.translate(
          offset: delta,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(
                colors: [Color(0xEEFFE699), Color(0xCCFFB02E)],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.85),
                width: 2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
