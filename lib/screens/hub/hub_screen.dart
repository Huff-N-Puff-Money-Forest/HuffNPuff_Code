import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import '../../data/game_constants.dart';
import '../../data/save_state.dart';
import '../../services/asset_cache.dart';
import '../../services/audio_service.dart';
import '../../theme/game_theme.dart';
import '../../widgets/game_button.dart';
import 'hub_panels_core.dart';
import 'hub_panels_meta.dart';

/// Walkable 60fps Hub village with 9 interactive building signs, floating joystick,
/// proximity glow, ambient fireflies, and top/bottom commercial HUD.
class HubScreen extends StatefulWidget {
  final GameStore store;
  final void Function(int levelNumber) onStartBattle;

  const HubScreen({
    super.key,
    required this.store,
    required this.onStartBattle,
  });

  @override
  State<HubScreen> createState() => _HubScreenState();
}

class _HubScreenState extends State<HubScreen>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;

  // Hero state in 430x932 Hub design space
  double _hx = 205;
  double _hy = 520;
  double _vx = 0;
  double _vy = 0;
  double _curVx = 0;
  double _curVy = 0;
  bool _facingRight = false;
  double _flipScale = 1.0;
  double _leanDeg = 0;
  double _moveBlend = 0;
  double _walkPhase = 0;
  double _animTime = 0;
  int _frame = 0;
  double _worldClock = 0;
  double _dustCd = 0;
  bool _showWalkHint = true;
  final List<({double x, double y, double vx, double vy, double t, double dur})>
      _hubDust = [];

  // Floating joystick state (screen coordinates)
  int? _stickPointer;
  Offset _stickOrigin = Offset.zero;
  Offset _stickDelta = Offset.zero;

  final GlobalKey _gemCapsuleKey = GlobalKey();
  late final List<({double x, double y, double phase, double spd})> _fireflies;

  @override
  void initState() {
    super.initState();
    final start = findFreeHubSpot(205, 520);
    _hx = start.dx;
    _hy = start.dy;

    final rng = math.Random(77);
    _fireflies = List.generate(
      18,
      (_) => (
        x: 20 + rng.nextDouble() * 390,
        y: 120 + rng.nextDouble() * 720,
        phase: rng.nextDouble() * math.pi * 2,
        spd: 0.6 + rng.nextDouble() * 0.9,
      ),
    );

    // Pre-bake battle worlds quietly in background so entering a level is instant
    AssetCache.instance.ensureWorldMap('bg_battle_day', night: false);
    AssetCache.instance.ensureWorldMap('bg_battle_day', night: true);
    AssetCache.instance.ensureWorldMap('bg_battle_boss', night: false);

    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final dt = _lastElapsed == Duration.zero
        ? 0.016
        : ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lastElapsed = elapsed;
    _worldClock += dt;

    const speed = 168.0;
    final inputLen = math.sqrt(_vx * _vx + _vy * _vy);
    final accel = inputLen > 0.08 ? 18.0 : 13.0;
    final vBlend = 1.0 - math.exp(-accel * dt);
    _curVx += (_vx * speed - _curVx) * vBlend;
    _curVy += (_vy * speed - _curVy) * vBlend;
    if (inputLen <= 0.08 && _curVx.abs() < 1.0) _curVx = 0;
    if (inputLen <= 0.08 && _curVy.abs() < 1.0) _curVy = 0;

    final curSpd = math.sqrt(_curVx * _curVx + _curVy * _curVy);
    final moving = curSpd > 8.0;
    if (moving) {
      final nx = (_hx + _curVx * dt).clamp(GameConst.hubMinX, GameConst.hubMaxX);
      final ny = (_hy + _curVy * dt).clamp(GameConst.hubMinY, GameConst.hubMaxY);
      if (!isHubBlocked(nx, ny)) {
        _hx = nx;
        _hy = ny;
      } else if (!isHubBlocked(nx, _hy)) {
        _hx = nx;
      } else if (!isHubBlocked(_hx, ny)) {
        _hy = ny;
      } else {
        // Gentle edge-sliding when pushing straight into a building wall
        final slideX = _curVy.abs() >= _curVx.abs();
        final step = curSpd * dt;
        for (final dir in const [1.0, -1.0]) {
          if (slideX) {
            final tx =
                (_hx + dir * step).clamp(GameConst.hubMinX, GameConst.hubMaxX);
            if (!isHubBlocked(tx, _hy)) {
              _hx = tx;
              break;
            }
          } else {
            final ty =
                (_hy + dir * step).clamp(GameConst.hubMinY, GameConst.hubMaxY);
            if (!isHubBlocked(_hx, ty)) {
              _hy = ty;
              break;
            }
          }
        }
      }
      if (_curVx.abs() > 14.0) _facingRight = _curVx > 0;
      final cadence = (curSpd / speed).clamp(0.65, 1.25);
      _animTime += dt * 11.5 * cadence;
      _walkPhase += dt * 11.2 * cadence;
      _frame = _animTime.floor() % kStrips['hero']!.frames;

      _dustCd -= dt;
      if (_dustCd <= 0) {
        _dustCd = 0.22;
        _hubDust.add((
          x: _hx - _curVx * 0.03,
          y: _hy - 2,
          vx: -_curVx * 0.14,
          vy: -10.0,
          t: 0.0,
          dur: 0.38,
        ));
      }
    } else {
      _frame = 0;
      _animTime = 0;
    }

    final targetFlipScale = _facingRight ? -1.0 : 1.0;
    _flipScale += (targetFlipScale - _flipScale) * (1.0 - math.exp(-20.0 * dt));
    if (_flipScale.abs() < 0.2) _flipScale = targetFlipScale * 0.2;

    final spdFrac = (curSpd / speed).clamp(0.0, 1.0);
    _moveBlend += ((moving ? spdFrac : 0.0) - _moveBlend) * (1.0 - math.exp(-13.0 * dt));
    final targetLean = (_curVx / speed).clamp(-1.0, 1.0) * 7.2;
    _leanDeg += (targetLean - _leanDeg) * (1.0 - math.exp(-14.0 * dt));

    for (int i = _hubDust.length - 1; i >= 0; i--) {
      final d = _hubDust[i];
      final nt = d.t + dt;
      if (nt >= d.dur) {
        _hubDust.removeAt(i);
      } else {
        _hubDust[i] = (
          x: d.x + d.vx * dt,
          y: d.y + d.vy * dt,
          vx: d.vx * 0.92,
          vy: d.vy * 0.92,
          t: nt,
          dur: d.dur,
        );
      }
    }

    if (mounted) setState(() {});
  }

  Rect? _getGemHoleRect() {
    final box = _gemCapsuleKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final topLeft = box.localToGlobal(Offset.zero);
    return topLeft & box.size;
  }

  void _openSpot(String id) {
    final hole = _getGemHoleRect();
    switch (id) {
      case 'adv':
        HubCorePanels.showLevels(
          context,
          widget.store,
          onStartLevel: widget.onStartBattle,
        );
        break;
      case 'shop':
        HubMetaPanels.showTreasury(context, widget.store, gemHoleRect: hole);
        break;
      case 'prof':
        HubCorePanels.showProfile(context, widget.store);
        break;
      case 'tasks':
        HubMetaPanels.showTasks(context, widget.store, gemHoleRect: hole);
        break;
      case 'trials':
        HubCorePanels.showTrials(context, widget.store, gemHoleRect: hole);
        break;
      case 'forge':
        HubCorePanels.showWorkshop(context, widget.store, gemHoleRect: hole);
        break;
      case 'chests':
        HubCorePanels.showChests(context, widget.store, gemHoleRect: hole);
        break;
      case 'gear':
        HubMetaPanels.showGear(context, widget.store);
        break;
      case 'ach':
        HubMetaPanels.showAchievements(context, widget.store, gemHoleRect: hole);
        break;
    }
  }

  int _badgeCount(String? key) {
    if (key == null) return 0;
    switch (key) {
      case 'tasks':
        return widget.store.readyTaskCount;
      case 'ach':
        return widget.store.readyAchCount;
      case 'chests':
        return widget.store.totalBagChests;
      case 'gift':
        return widget.store.canClaimDailyGift ? 1 : 0;
      default:
        return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (ctx, _) {
        final tr = widget.store.tr;
        return Scaffold(
          backgroundColor: GameTheme.stageBg,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final vw = constraints.maxWidth;
              final vh = constraints.maxHeight;
              final scale = math.max(
                vw / GameConst.designW,
                vh / GameConst.designH,
              );
              final worldW = GameConst.designW * scale;
              final worldH = GameConst.designH * scale;
              final ox = (vw - worldW) / 2;
              final oy = (vh - worldH) / 2;

              Offset designToScreen(Offset d) =>
                  Offset(ox + d.dx * scale, oy + d.dy * scale);

              return Stack(
                fit: StackFit.expand,
                children: [
                  // 1. Walkable Hub World + Joystick pointer capture
                  Positioned.fill(
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (e) {
                        if (_stickPointer != null) return;
                        _stickPointer = e.pointer;
                        _stickOrigin = e.localPosition;
                        _stickDelta = Offset.zero;
                        if (_showWalkHint) _showWalkHint = false;
                      },
                      onPointerMove: (e) {
                        if (e.pointer != _stickPointer) return;
                        final d = e.localPosition - _stickOrigin;
                        const maxR = 44.0;
                        final len = d.distance;
                        final clamped = len > maxR ? d * (maxR / len) : d;
                        _stickDelta = clamped;
                        _vx = clamped.dx / maxR;
                        _vy = clamped.dy / maxR;
                      },
                      onPointerUp: (e) {
                        if (e.pointer != _stickPointer) return;
                        _stickPointer = null;
                        _vx = 0;
                        _vy = 0;
                        _stickDelta = Offset.zero;
                      },
                      onPointerCancel: (e) {
                        if (e.pointer != _stickPointer) return;
                        _stickPointer = null;
                        _vx = 0;
                        _vy = 0;
                        _stickDelta = Offset.zero;
                      },
                      child: CustomPaint(
                        painter: _HubWorldPainter(
                          scale: scale,
                          offset: Offset(ox, oy),
                          hx: _hx,
                          hy: _hy,
                          frame: _frame,
                          flipScale: _flipScale,
                          leanDeg: _leanDeg,
                          moveBlend: _moveBlend,
                          walkPhase: _walkPhase,
                          clock: _worldClock,
                          fireflies: _fireflies,
                          dust: _hubDust,
                        ),
                      ),
                    ),
                  ),

                  // 2. Nine interactive floating building signs
                  ...kHubSpots.map((sp) {
                    final screenPos = designToScreen(sp.designPos);
                    final dist = (sp.designPos - Offset(_hx, _hy)).distance;
                    final near = dist < 120;
                    final bob =
                        math.sin(_worldClock * 2.4 + sp.xPct * 0.13) * 3.5;
                    final badge = _badgeCount(sp.badgeKey);

                    return Positioned(
                      left: screenPos.dx - 32,
                      top: screenPos.dy - 30 + bob,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          AudioService.instance.tap();
                          _openSpot(sp.id);
                        },
                        child: SizedBox(
                          width: 64,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: near
                                            ? const [
                                                Color(0xFFFFF3B0),
                                                GameTheme.goldMid,
                                                GameTheme.goldBot,
                                              ]
                                            : const [
                                                GameTheme.goldTop,
                                                GameTheme.goldMid,
                                                Color(0xFFD17812),
                                              ],
                                      ),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: near
                                            ? Colors.white
                                            : GameTheme.woodDark,
                                        width: near ? 2.6 : 2.2,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: near
                                              ? GameTheme.goldGlow
                                                  .withValues(alpha: 0.85)
                                              : Colors.black
                                                  .withValues(alpha: 0.42),
                                          blurRadius: near ? 16 : 6,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: Icon(
                                      sp.icon,
                                      size: 22,
                                      color: GameTheme.woodDark,
                                    ),
                                  ),
                                  if (badge > 0)
                                    Positioned(
                                      right: -5,
                                      top: -5,
                                      child: _RedBadge(count: badge),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xCC18100A),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: GameTheme.goldMid
                                        .withValues(alpha: near ? 0.9 : 0.45),
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  tr(sp.label),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    color: GameTheme.inkLight,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),

                  // 3. Floating Joystick indicator when active
                  if (_stickPointer != null)
                    Positioned(
                      left: _stickOrigin.dx - 56,
                      top: _stickOrigin.dy - 56,
                      child: IgnorePointer(
                        child: _FloatingJoystickView(delta: _stickDelta),
                      ),
                    ),

                  // 4. First-visit walking hint banner
                  if (_showWalkHint)
                    Positioned(
                      left: 24,
                      right: 24,
                      bottom: 112 + MediaQuery.paddingOf(context).bottom,
                      child: IgnorePointer(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xCC14100C),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: GameTheme.goldMid.withValues(alpha: 0.65),
                              ),
                            ),
                            child: Text(
                              tr('Drag anywhere to walk · tap a sign to open'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: GameTheme.inkLight,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                  // 5. Top SafeArea HUD Bar
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: Row(
                        children: [
                          // Player Profile Pill
                          GestureDetector(
                            onTap: () {
                              AudioService.instance.tap();
                              _openSpot('prof');
                            },
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                              decoration: BoxDecoration(
                                color: const Color(0xD91A120C),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: GameTheme.goldMid,
                                  width: 1.8,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.35),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: GameTheme.goldGlow,
                                        width: 2,
                                      ),
                                      color: const Color(0xFF2B1C12),
                                    ),
                                    child: ClipOval(
                                      child: Image.asset(
                                        'assets/images/${kAvatarAssets[widget.store.avatarIndex]}',
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        widget.store.name,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w900,
                                          color: GameTheme.inkLight,
                                          height: 1.1,
                                        ),
                                      ),
                                      const SizedBox(height: 1),
                                      Text(
                                        '${tr('Trials').toUpperCase()} ${trialRankLabel(widget.store.trial, tr).toUpperCase()}',
                                        style: const TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w800,
                                          color: GameTheme.goldGlow,
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const Spacer(),
                          // Diamond Capsule (tracked by GlobalKey for cutout spotlight!)
                          GestureDetector(
                            onTap: () {
                              AudioService.instance.tap();
                              _openSpot('shop');
                            },
                            child: Container(
                              key: _gemCapsuleKey,
                              padding: const EdgeInsets.fromLTRB(7, 5, 8, 5),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xE6142848), Color(0xE61E3D70)],
                                ),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xFF66C8FF),
                                  width: 1.8,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.35),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Image.asset(
                                    'assets/images/icon_diamond.png',
                                    width: 20,
                                    height: 20,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    formatCompact(widget.store.gems),
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Container(
                                    width: 18,
                                    height: 18,
                                    decoration: const BoxDecoration(
                                      color: GameTheme.greenMid,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.add_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _HubIconBtn(
                            icon: Icons.help_outline_rounded,
                            onTap: () =>
                                HubMetaPanels.showHelp(context, widget.store),
                          ),
                          const SizedBox(width: 6),
                          _HubIconBtn(
                            icon: Icons.settings_rounded,
                            onTap: () => HubMetaPanels.showSettings(
                              context,
                              widget.store,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ),

                  // 6. Bottom SafeArea Action Bar (ADVENTURE CTA + Quick Chest)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 14 + MediaQuery.paddingOf(context).bottom,
                    child: Row(
                      children: [
                        Expanded(
                          child: GameButton(
                            label: tr('ADVENTURE').toUpperCase(),
                            icon: Icons.sports_martial_arts_rounded,
                            height: 56,
                            fontSize: 17,
                            style: GameButtonStyle.gold,
                            onTap: () => _openSpot('adv'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            GestureDetector(
                              onTap: () {
                                AudioService.instance.tap();
                                _openSpot('chests');
                              },
                              child: Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Color(0xFF4A311F),
                                      Color(0xFF2B1B10),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: GameTheme.goldMid,
                                    width: 2.2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.42),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                padding: const EdgeInsets.all(8),
                                child: Image.asset(
                                  'assets/images/chest_gold.png',
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                            if (widget.store.totalBagChests > 0)
                              Positioned(
                                right: -4,
                                top: -4,
                                child: _RedBadge(
                                  count: widget.store.totalBagChests,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _HubWorldPainter extends CustomPainter {
  final double scale;
  final Offset offset;
  final double hx;
  final double hy;
  final int frame;
  final double flipScale;
  final double leanDeg;
  final double moveBlend;
  final double walkPhase;
  final double clock;
  final List<({double x, double y, double phase, double spd})> fireflies;
  final List<({double x, double y, double vx, double vy, double t, double dur})>
      dust;

  // Cozy twilight lantern-lit village color grade matching bg_hub.jpg
  static const ColorFilter _villageGrade = ColorFilter.matrix([
    0.98, 0.04, 0.00, 0, 5,
    0.02, 0.94, 0.02, 0, 2,
    0.00, 0.04, 0.86, 0, -2,
    0, 0, 0, 1, 0,
  ]);

  // Translucent twilight silhouette grade when hero walks behind a building
  static const ColorFilter _occludedGrade = ColorFilter.matrix([
    0.84, 0.04, 0.02, 0, 4,
    0.02, 0.82, 0.04, 0, 4,
    0.02, 0.06, 0.88, 0, 8,
    0, 0, 0, 0.36, 0,
  ]);

  static final List<Path> _occluderPaths = [
    for (final o in kHubOccluders)
      Path()..addPolygon(o.polygon, true),
  ];

  const _HubWorldPainter({
    required this.scale,
    required this.offset,
    required this.hx,
    required this.hy,
    required this.frame,
    required this.flipScale,
    required this.leanDeg,
    required this.moveBlend,
    required this.walkPhase,
    required this.clock,
    required this.fireflies,
    required this.dust,
  });

  void _drawHeroSprite(
    Canvas canvas,
    ui.Image strip,
    StripConfig cfg, {
    required double depthScale,
    required double liftZ,
    required double sx,
    required double sy,
    required double waddleDeg,
    required Paint paint,
  }) {
    final displaySize = 62.0 * depthScale;
    final s = displaySize / cfg.contentHeight;
    final drawW = cfg.cell * s;
    final drawH = cfg.cell * s;
    canvas.save();
    canvas.translate(hx, hy - liftZ);
    canvas.rotate((leanDeg + waddleDeg) * math.pi / 180.0);
    canvas.scale(flipScale * sx, sy);
    canvas.drawImageRect(
      strip,
      Rect.fromLTWH(
        (frame * cfg.cell).toDouble(),
        0,
        cfg.cell.toDouble(),
        cfg.cell.toDouble(),
      ),
      Rect.fromLTRB(-drawW / 2, -drawH, drawW / 2, 0),
      paint,
    );
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale, scale);

    // 1. Background image with subtle breathing Ken Burns motion
    final bg = AssetCache.instance.image('bg_hub.jpg');
    final bgBreath = 1.0 + math.sin(clock * 0.21) * 0.010;
    if (bg != null) {
      canvas.save();
      canvas.translate(GameConst.designW / 2, GameConst.designH / 2);
      canvas.scale(bgBreath, bgBreath);
      canvas.translate(-GameConst.designW / 2, -GameConst.designH / 2);
      canvas.drawImageRect(
        bg,
        Rect.fromLTWH(0, 0, bg.width.toDouble(), bg.height.toDouble()),
        const Rect.fromLTWH(0, 0, GameConst.designW, GameConst.designH),
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.restore();
    }

    // Footstep dust puffs
    for (final d in dust) {
      final p = (d.t / d.dur).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(d.x, d.y),
        4.2 * (1.0 - p * 0.45),
        Paint()..color = const Color(0xFFEBD9AD).withValues(alpha: (1 - p) * 0.50),
      );
    }

    // 2. Subtle Y-depth perspective + foot-pivoted procedural hero animation
    final depthT = ((hy - GameConst.hubMinY) /
            (GameConst.hubMaxY - GameConst.hubMinY))
        .clamp(0.0, 1.0);
    final depthScale = 0.88 + depthT * 0.20;

    final idleW = 1.0 - moveBlend;
    final breath = math.sin(clock * 3.2) * idleW;
    final strideSin = math.sin(walkPhase);
    final liftZ = strideSin.abs() * 4.2 * moveBlend;
    final strideSquash = math.cos(walkPhase * 2.0) * 0.045 * moveBlend;
    final waddleDeg = strideSin * 2.5 * moveBlend;

    final sx = 1.0 - breath * 0.024 + strideSquash;
    final sy = 1.0 + breath * 0.034 - strideSquash;

    // Two-layer soft village ground shadow (shrinks softly with stride hop)
    final altScale = 1.0 / (1.0 + liftZ * 0.024);
    final shW = 42.0 * depthScale * altScale;
    final shH = 14.0 * depthScale * altScale;
    canvas.save();
    canvas.translate(hx + 2.5, hy + 1.0);
    canvas.scale(1.0, shH / math.max(1.0, shW));
    canvas.drawCircle(
      Offset.zero,
      shW * 0.55,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          shW * 0.55,
          const [
            Color(0x68102008),
            Color(0x2A102008),
            Color(0x00102008),
          ],
          const [0.0, 0.58, 1.0],
        ),
    );
    canvas.restore();

    final strip = AssetCache.instance.image('strip_hero_walk.webp');
    final cfg = kStrips['hero']!;
    if (strip != null) {
      _drawHeroSprite(
        canvas,
        strip,
        cfg,
        depthScale: depthScale,
        liftZ: liftZ,
        sx: sx,
        sy: sy,
        waddleDeg: waddleDeg,
        paint: Paint()
          ..filterQuality = FilterQuality.medium
          ..colorFilter = _villageGrade,
      );
    }

    // 2.5D Building occlusion: when walking behind a building/prop, composite
    // the building silhouette over the hero and render a soft blurred ghost
    // ("虚化") so the hero clearly passes behind roofs rather than on top.
    if (bg != null) {
      final heroRect = Rect.fromLTRB(
        hx - 34.0 * depthScale,
        hy - 78.0 * depthScale,
        hx + 34.0 * depthScale,
        hy + 6.0,
      );
      Path? combinedClip;
      for (int i = 0; i < kHubOccluders.length; i++) {
        final o = kHubOccluders[i];
        if (hy < o.sortY && heroRect.overlaps(o.bounds)) {
          combinedClip ??= Path();
          combinedClip.addPath(_occluderPaths[i], Offset.zero);
        }
      }
      if (combinedClip != null) {
        canvas.save();
        // Clip & redraw building pixels in exact bgBreath space for 1:1 alignment
        canvas.translate(GameConst.designW / 2, GameConst.designH / 2);
        canvas.scale(bgBreath, bgBreath);
        canvas.translate(-GameConst.designW / 2, -GameConst.designH / 2);
        canvas.clipPath(combinedClip);
        canvas.drawImageRect(
          bg,
          Rect.fromLTWH(0, 0, bg.width.toDouble(), bg.height.toDouble()),
          const Rect.fromLTWH(0, 0, GameConst.designW, GameConst.designH),
          Paint()..filterQuality = FilterQuality.medium,
        );
        // Return to world coordinates while keeping the building silhouette clip,
        // then draw a soft translucent blurred hero ghost behind the building.
        if (strip != null) {
          canvas.translate(GameConst.designW / 2, GameConst.designH / 2);
          canvas.scale(1.0 / bgBreath, 1.0 / bgBreath);
          canvas.translate(-GameConst.designW / 2, -GameConst.designH / 2);
          _drawHeroSprite(
            canvas,
            strip,
            cfg,
            depthScale: depthScale,
            liftZ: liftZ,
            sx: sx,
            sy: sy,
            waddleDeg: waddleDeg,
            paint: Paint()
              ..filterQuality = FilterQuality.medium
              ..colorFilter = _occludedGrade
              ..imageFilter = ui.ImageFilter.blur(sigmaX: 1.5, sigmaY: 1.5),
          );
        }
        canvas.restore();
      }
    }

    // 3. Enchanted floating golden fireflies
    for (final f in fireflies) {
      final px = f.x + math.sin(clock * f.spd + f.phase) * 14;
      final py = f.y + math.cos(clock * f.spd * 0.8 + f.phase) * 10;
      final a = 0.25 + 0.65 * (0.5 + 0.5 * math.sin(clock * 1.9 + f.phase));
      final glow = Paint()
        ..shader = ui.Gradient.radial(
          Offset(px, py),
          8.5,
          [
            const Color(0xFFFFF5A8).withValues(alpha: a),
            const Color(0x00FFB830),
          ],
        );
      canvas.drawCircle(Offset(px, py), 8.5, glow);
      canvas.drawCircle(
        Offset(px, py),
        1.7,
        Paint()..color = Colors.white.withValues(alpha: a),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HubWorldPainter old) => true;
}

class _FloatingJoystickView extends StatelessWidget {
  final Offset delta;
  const _FloatingJoystickView({required this.delta});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 112,
      height: 112,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.black.withValues(alpha: 0.24),
        border: Border.all(
          color: GameTheme.goldGlow.withValues(alpha: 0.65),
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
              border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 2),
              boxShadow: [
                BoxShadow(
                  color: GameTheme.goldMid.withValues(alpha: 0.5),
                  blurRadius: 10,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HubIconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _HubIconBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        AudioService.instance.tap();
        onTap();
      },
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: const Color(0xD91A120C),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: GameTheme.goldMid, width: 1.6),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.32),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, color: GameTheme.inkLight, size: 20),
      ),
    );
  }
}

class _RedBadge extends StatelessWidget {
  final int count;
  const _RedBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 19, minHeight: 19),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [GameTheme.redTop, GameTheme.redBot],
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 4,
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        count > 9 ? '9+' : '$count',
        style: const TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
          color: Colors.white,
          height: 1,
        ),
      ),
    );
  }
}
