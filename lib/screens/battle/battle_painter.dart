import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import '../../data/game_constants.dart';
import '../../services/asset_cache.dart';
import 'battle_engine.dart';
import 'battle_models.dart';

/// Commercial-grade 60fps Canvas renderer for the 1290x2796 battlefield.
/// Features:
/// - Single-draw pre-baked world slice (`drawImageRect`) per biome & time-of-day
/// - Unified biome environmental color grading on all characters, monsters, and drops
/// - Foot-pivoted procedural 2.5D animation (idle breathing, archetype gaits,
///   elastic squash/stretch, directional attack lunges, smooth turning, dash ghosts)
/// - Two-layer biome-tinted soft ground shadows & dynamic altitude shadow response
/// - Shared world atmosphere (drifting sunbeams, moonlit mist, floating motes)
class BattlePainter extends CustomPainter {
  final BattleEngine engine;

  const BattlePainter({required this.engine});

  static const ColorFilter _dormantFilter = ColorFilter.matrix([
    0.34, 0.34, 0.34, 0, 28,
    0.34, 0.34, 0.34, 0, 28,
    0.38, 0.38, 0.44, 0, 42,
    0, 0, 0, 0.90, 0,
  ]);

  static const ColorFilter _hitFlashFilter = ColorFilter.mode(
    Color(0xBBFFFFFF),
    BlendMode.srcATop,
  );

  static const ColorFilter _frostTintFilter = ColorFilter.mode(
    Color(0x667CE6FF),
    BlendMode.srcATop,
  );

  static const ColorFilter _burnTintFilter = ColorFilter.mode(
    Color(0x55FF6B2B),
    BlendMode.srcATop,
  );

  // Subtle biome lighting filters so studio-lit sprites share the world's ambient light
  static const ColorFilter _dayEntityGrade = ColorFilter.matrix([
    1.03, 0.03, 0.00, 0, 4,
    0.01, 1.02, 0.00, 0, 3,
    0.00, 0.02, 0.90, 0, -4,
    0, 0, 0, 1, 0,
  ]);

  static const ColorFilter _nightEntityGrade = ColorFilter.matrix([
    0.78, 0.04, 0.08, 0, -4,
    0.04, 0.88, 0.10, 0, 2,
    0.06, 0.10, 1.04, 0, 12,
    0, 0, 0, 1, 0,
  ]);

  static const ColorFilter _nightHeroGrade = ColorFilter.matrix([
    0.88, 0.04, 0.06, 0, 2,
    0.04, 0.92, 0.08, 0, 4,
    0.04, 0.08, 1.02, 0, 10,
    0, 0, 0, 1, 0,
  ]);

  static const ColorFilter _bossEntityGrade = ColorFilter.matrix([
    0.94, 0.03, 0.04, 0, 2,
    0.02, 0.84, 0.05, 0, -4,
    0.05, 0.03, 0.98, 0, 6,
    0, 0, 0, 1, 0,
  ]);

  ColorFilter _biomeGrade({bool isHero = false}) {
    if (engine.levelDef.bgKey == 'bg_battle_boss') {
      return _bossEntityGrade;
    }
    if (engine.levelDef.night) {
      return isHero ? _nightHeroGrade : _nightEntityGrade;
    }
    return _dayEntityGrade;
  }

  Color _shadowBaseColor() {
    if (engine.levelDef.bgKey == 'bg_battle_boss') {
      return const Color(0xFF14061E);
    }
    if (engine.levelDef.night) {
      return const Color(0xFF040A1E);
    }
    return const Color(0xFF163208);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.max(
      size.width / GameConst.designW,
      size.height / GameConst.designH,
    );
    final ox = (size.width - GameConst.designW * scale) / 2;
    final oy = (size.height - GameConst.designH * scale) / 2;

    canvas.save();
    canvas.translate(ox, oy);
    canvas.scale(scale, scale);

    // Camera shake offset
    double shakeX = 0;
    double shakeY = 0;
    if (engine.shakeT > 0) {
      shakeX = math.sin(engine.clock * 78) * engine.shakeAmp;
      shakeY = math.cos(engine.clock * 64) * engine.shakeAmp * 0.8;
    }

    // Clip to logical viewport
    canvas.clipRect(const Rect.fromLTWH(0, 0, GameConst.designW, GameConst.designH));
    canvas.save();
    canvas.translate(-engine.camX + shakeX, -engine.camY + shakeY);

    // 1. Pre-baked world terrain slice
    _drawWorldBackground(canvas);

    // 2. Ground telegraphs, shockwaves, Quake 45° fan waves, Void Vortex
    _drawBossTelegraph(canvas);
    _drawGroundEffects(canvas);
    _drawVoidVortices(canvas);

    // 3. Map Chests, Powerups, Timed Bombs, Coins & Gem Drops
    _drawChestsAndDrops(canvas);

    // 4. Dash & Boss Charge motion afterimages (behind live entities)
    _drawAfterimages(canvas);

    // 5. Y-sorted entities (Foes, Dying Foes, Allies, Hero, Boss)
    _drawSortedEntities(canvas);

    // 6. Blade Storm orbiting blades, Projectiles, Falling Meteors
    _drawBlades(canvas);
    _drawProjectiles(canvas);
    _drawMeteors(canvas);

    // 7. Spark particles, ambient world motes & Damage / Ult floating texts
    _drawSparks(canvas);
    _drawAmbientMotes(canvas);
    _drawFloatingTexts(canvas);

    canvas.restore(); // end camera transform

    // 8. Shared screen-space atmosphere (drifting sunbeams, moonlit glow, active buff aura, hurt feedback)
    _drawScreenVeils(canvas);

    canvas.restore();
  }

  void _drawWorldBackground(Canvas canvas) {
    final worldImg = AssetCache.instance.worldMap(
      engine.levelDef.bgKey,
      night: engine.levelDef.night,
    );
    final src = Rect.fromLTWH(
      engine.camX.clamp(0.0, GameConst.worldW - GameConst.designW),
      engine.camY.clamp(0.0, GameConst.worldH - GameConst.designH),
      GameConst.designW,
      GameConst.designH,
    );
    if (worldImg != null) {
      canvas.drawImageRect(
        worldImg,
        src,
        src,
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else {
      final fallback = engine.levelDef.bgKey == 'bg_battle_boss'
          ? const Color(0xFF2B1C34)
          : (engine.levelDef.night
              ? const Color(0xFF153242)
              : const Color(0xFF3E6E2B));
      canvas.drawRect(src, Paint()..color = fallback);
    }
  }

  void _drawBossTelegraph(Canvas canvas) {
    final b = engine.boss;
    if (b == null || b.skill == null || b.skill!.phase != 'wind') return;
    final s = b.skill!;
    final cfg = s.cfg;
    final progress = (1.0 - s.t / cfg.windup).clamp(0.0, 1.0);

    if (cfg.id == 'slam' || cfg.id == 'nova') {
      final isSlam = cfg.id == 'slam';
      final col = isSlam ? const Color(0xFFFF682B) : const Color(0xFF66D8FF);
      final r = cfg.radius;
      canvas.drawCircle(
        Offset(b.x, b.y),
        r,
        Paint()..color = col.withValues(alpha: 0.16),
      );
      canvas.drawCircle(
        Offset(b.x, b.y),
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..color = col.withValues(alpha: 0.85),
      );
      final fillR =
          r * ((isSlam ? 0.35 : 0.18) + progress * (isSlam ? 0.65 : 0.82));
      canvas.drawCircle(
        Offset(b.x, b.y),
        fillR,
        Paint()..color = col.withValues(alpha: 0.25 + progress * 0.25),
      );
    } else if (cfg.id == 'charge') {
      const len = 620.0;
      const w = 130.0;
      canvas.save();
      canvas.translate(b.x, b.y);
      canvas.rotate(s.ang);
      final rect = Rect.fromLTWH(0, -w / 2, len, w);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(18)),
        Paint()
          ..color = const Color(0xFFFF4D38).withValues(alpha: 0.14 + progress * 0.26),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, -w / 2, len * progress, w),
          const Radius.circular(18),
        ),
        Paint()..color = const Color(0xFFFF7A3B).withValues(alpha: 0.28),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(18)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFFFF8C5A).withValues(alpha: 0.85),
      );
      canvas.restore();
    }
  }

  void _drawGroundEffects(Canvas canvas) {
    for (final sw in engine.shockwaves) {
      final p = (sw.t / sw.dur).clamp(0.0, 1.0);
      final ease = Curves.easeOutCubic.transform(p);
      final r = sw.maxRadius * (0.12 + 0.88 * ease);
      final alpha = (1.0 - p).clamp(0.0, 1.0);
      if (sw.filled) {
        canvas.drawCircle(
          Offset(sw.x, sw.y),
          r,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset(sw.x, sw.y),
              math.max(1, r),
              [
                sw.color.withValues(alpha: 0.0),
                sw.color.withValues(alpha: alpha * 0.42),
                sw.color.withValues(alpha: 0.0),
              ],
              const [0.25, 0.85, 1.0],
            ),
        );
      }
      canvas.drawCircle(
        Offset(sw.x, sw.y),
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6 * (1 - p * 0.5)
          ..color = sw.color.withValues(alpha: alpha * 0.92),
      );
    }

    for (final fw in engine.fanWaves) {
      final p = (fw.t / fw.dur).clamp(0.0, 1.0);
      final ease = Curves.easeOutCubic.transform(p);
      final alpha = (1.0 - p).clamp(0.0, 1.0);
      final r = fw.range * (0.35 + 0.65 * ease);
      final a0 = fw.ang - fw.arc / 2;

      final path = Path()
        ..moveTo(fw.x, fw.y)
        ..arcTo(Rect.fromCircle(center: Offset(fw.x, fw.y), radius: r), a0, fw.arc, false)
        ..close();

      canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(fw.x, fw.y),
            math.max(1, r),
            [
              const Color(0x00FFC46A),
              const Color(0xFFFF9A3C).withValues(alpha: alpha * 0.45),
              const Color(0xFFFFE9A8).withValues(alpha: alpha * 0.90),
            ],
            const [0.05, 0.55, 0.95],
          ),
      );
      canvas.drawArc(
        Rect.fromCircle(center: Offset(fw.x, fw.y), radius: r),
        a0,
        fw.arc,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF7A3D08).withValues(alpha: alpha * 0.55),
      );
      canvas.drawArc(
        Rect.fromCircle(center: Offset(fw.x, fw.y), radius: r),
        a0,
        fw.arc,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: alpha * 0.95),
      );
    }
  }

  void _drawVoidVortices(Canvas canvas) {
    for (final u in engine.activeUlts) {
      if (u.kind != 'void') continue;
      final c = Offset(u.x, u.y);
      final pulse = 0.85 + 0.15 * math.sin(u.t * 8);
      canvas.drawCircle(
        c,
        180 * pulse,
        Paint()
          ..shader = ui.Gradient.radial(
            c,
            180 * pulse,
            const [
              Color(0xDD1A0736),
              Color(0x886A2FD6),
              Color(0x006A2FD6),
            ],
            const [0.15, 0.55, 1.0],
          ),
      );
      canvas.save();
      canvas.translate(u.x, u.y);
      canvas.rotate(u.t * 5.2);
      final armPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xCCB88CFF);
      for (int k = 0; k < 4; k++) {
        canvas.rotate(math.pi / 2);
        canvas.drawArc(
          const Rect.fromLTWH(-72, -72, 144, 144),
          0,
          1.35,
          false,
          armPaint,
        );
      }
      canvas.restore();
      canvas.drawCircle(c, 26, Paint()..color = const Color(0xFF100422));
      canvas.drawCircle(
        c,
        28,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFFE0BFFF),
      );
    }
  }

  void _drawChestsAndDrops(Canvas canvas) {
    final coinImg = AssetCache.instance.image('icon_coin.png');
    final gemImg = AssetCache.instance.image('icon_diamond.png');
    final woodChestImg = AssetCache.instance.image('chest_wood.png');
    final goldChestImg = AssetCache.instance.image('chest_gold.png');
    final shCol = _shadowBaseColor();
    final dropGrade = _biomeGrade();

    // Coins
    for (final c in engine.coins) {
      if (!_inView(c.x, c.y, 24)) continue;
      double alpha = 1.0;
      if (c.t > GameConst.coinTtl - 2.6) {
        alpha = 0.35 + 0.65 * math.sin(c.t * 9).abs();
      }
      final bob = math.sin(engine.clock * 6 + c.x * 0.1) * 2.5;
      _drawSoftShadow(canvas, c.x, c.y + 8, 16, 6.5, shCol, 0.28 * alpha, liftZ: 2.5 - bob);
      if (coinImg != null) {
        canvas.drawImageRect(
          coinImg,
          Rect.fromLTWH(0, 0, coinImg.width.toDouble(), coinImg.height.toDouble()),
          Rect.fromCenter(center: Offset(c.x, c.y + bob), width: 22, height: 22),
          Paint()
            ..color = Colors.white.withValues(alpha: alpha)
            ..colorFilter = dropGrade,
        );
      }
    }

    // Gem Drops
    for (final g in engine.gemDrops) {
      if (!_inView(g.x, g.y, 28)) continue;
      final bob = math.sin(engine.clock * 7 + g.x * 0.1) * 3.0;
      _drawSoftShadow(canvas, g.x, g.y + 10, 18, 7, shCol, 0.30, liftZ: 3 - bob);
      canvas.drawCircle(
        Offset(g.x, g.y + bob),
        16,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(g.x, g.y + bob),
            16,
            const [Color(0x8864D2FF), Color(0x0064D2FF)],
          ),
      );
      if (gemImg != null) {
        canvas.drawImageRect(
          gemImg,
          Rect.fromLTWH(0, 0, gemImg.width.toDouble(), gemImg.height.toDouble()),
          Rect.fromCenter(center: Offset(g.x, g.y + bob), width: 26, height: 26),
          Paint(),
        );
      }
    }

    // Field & Gem Chests
    for (final ch in engine.chests) {
      if (!_inView(ch.x, ch.y, 60)) continue;
      final haloCol =
          ch.isGemChest ? const Color(0xFF66D6FF) : const Color(0xFFFFD873);
      final pulse = 1.0 + math.sin(engine.clock * 5) * 0.10;
      final openBounce = ch.opening
          ? 1.0 + math.sin((1.0 - (ch.openT / 0.30).clamp(0.0, 1.0)) * math.pi) * 0.32
          : 1.0;
      final size = (ch.isGemChest ? 60.0 : 52.0) * openBounce;

      _drawSoftShadow(canvas, ch.x, ch.y + size * 0.34, size * 0.82, size * 0.28, shCol, 0.38);
      canvas.drawCircle(
        Offset(ch.x, ch.y),
        size * 0.72 * pulse,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(ch.x, ch.y),
            size * 0.72 * pulse,
            [haloCol.withValues(alpha: 0.45), haloCol.withValues(alpha: 0.0)],
          ),
      );
      final img = ch.isGemChest ? goldChestImg : woodChestImg;
      if (img != null) {
        canvas.drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          Rect.fromCenter(center: Offset(ch.x, ch.y), width: size, height: size),
          Paint()..colorFilter = dropGrade,
        );
      }
    }

    // Powerup Drops
    for (final p in engine.powerups) {
      if (!_inView(p.x, p.y, 44)) continue;
      final def = kPowerups[p.id]!;
      double alpha = 1.0;
      if (p.t > 20) alpha = 0.3 + 0.7 * math.sin(p.t * 8).abs();
      final bob = math.sin(engine.clock * 5.5 + p.x) * 4.0;
      final c = Offset(p.x, p.y + bob);

      _drawSoftShadow(canvas, p.x, p.y + 18, 28, 10, shCol, 0.32 * alpha, liftZ: 5 - bob);
      canvas.drawCircle(
        c,
        30,
        Paint()
          ..shader = ui.Gradient.radial(
            c,
            30,
            [
              def.color.withValues(alpha: 0.65 * alpha),
              def.color.withValues(alpha: 0.0),
            ],
          ),
      );
      canvas.drawCircle(
        c,
        19,
        Paint()..color = def.color.withValues(alpha: alpha),
      );
      canvas.drawCircle(
        c,
        19,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..color = Colors.white.withValues(alpha: 0.9 * alpha),
      );
      final tp = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(def.icon.codePoint),
          style: TextStyle(
            fontFamily: def.icon.fontFamily,
            package: def.icon.fontPackage,
            fontSize: 20,
            color: const Color(0xFF1A120A).withValues(alpha: alpha),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }

    // Timed Bombs
    for (final b in engine.bombs) {
      if (!_inView(b.x, b.y, b.radius + 10)) continue;
      final p = (b.t / b.fuse).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(b.x, b.y),
        b.radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFFFFA640).withValues(alpha: 0.25 + p * 0.45),
      );
      _drawSoftShadow(canvas, b.x, b.y + 8, 22, 8, shCol, 0.36);
      final pulse = 1.0 + math.sin(b.t * (12 + p * 18)) * 0.16;
      canvas.drawCircle(
        Offset(b.x, b.y),
        12 * pulse,
        Paint()..color = Color.lerp(const Color(0xFF2B2220), const Color(0xFFFF4522), p)!,
      );
      canvas.drawCircle(
        Offset(b.x + 5, b.y - 11),
        4.5,
        Paint()..color = const Color(0xFFFFE57F),
      );
    }
  }

  void _drawAfterimages(Canvas canvas) {
    for (final g in engine.afterimages) {
      if (!_inView(g.x, g.y, g.displaySize)) continue;
      final p = (g.t / g.dur).clamp(0.0, 1.0);
      final alpha = (1.0 - p) * 0.42;
      _drawSpriteEntity(
        canvas: canvas,
        stripKey: g.stripKey,
        frame: g.frame,
        x: g.x,
        y: g.y,
        liftZ: g.liftZ,
        displaySize: g.displaySize,
        flipScale: g.flipScale,
        leanDeg: g.leanDeg,
        scaleX: g.scaleX,
        scaleY: g.scaleY,
        alpha: alpha,
        colorFilter: ColorFilter.mode(g.tint, BlendMode.srcATop),
        drawShadow: false,
      );
    }
  }

  void _drawSortedEntities(Canvas canvas) {
    final drawables = <({double y, void Function() draw})>[];

    // Dying foes (knockback arc + elastic pop-out)
    for (final f in engine.dyingFoes) {
      if (!_inView(f.x, f.y, f.size + 24)) continue;
      drawables.add((
        y: f.y,
        draw: () {
          final p = 1.0 - (f.dieT / 0.38).clamp(0.0, 1.0);
          final arcLift = math.sin(p * math.pi) * 18.0;
          final tumbleDeg = (f.flip ? -1 : 1) * p * 58.0;
          final shrink = 1.0 - p * 0.25;
          _drawSpriteEntity(
            canvas: canvas,
            stripKey: f.stripKey,
            frame: f.frame,
            x: f.x,
            y: f.y,
            liftZ: arcLift,
            displaySize: f.size,
            flipScale: f.flipScale,
            leanDeg: tumbleDeg,
            scaleX: (1.0 + p * 0.18) * shrink,
            scaleY: (1.0 - p * 0.22) * shrink,
            alpha: (1.0 - p * p).clamp(0.0, 1.0),
            colorFilter: p < 0.28 ? _hitFlashFilter : _biomeGrade(),
            drawShadow: true,
          );
        },
      ));
    }

    // Active & Dormant foes
    for (final f in engine.foes) {
      if (f.dormant) {
        final hw = f.size * 0.5 + 4;
        final vis = f.x - hw > engine.camX &&
            f.x + hw < engine.camX + GameConst.designW &&
            f.y - f.size * 0.85 > engine.camY &&
            f.y + 6 < engine.camY + GameConst.designH;
        if (!vis) continue;
      } else if (!_inView(f.x, f.y, f.size + 24)) {
        continue;
      }
      drawables.add((y: f.y, draw: () => _drawFoe(canvas, f)));
    }

    // Allies
    for (final a in engine.allies) {
      drawables.add((
        y: a.y,
        draw: () => _drawAlly(canvas, a),
      ));
    }

    // Hero
    drawables.add((
      y: engine.py,
      draw: () => _drawHero(canvas),
    ));

    // Boss
    if (engine.boss != null) {
      final b = engine.boss!;
      drawables.add((
        y: b.y,
        draw: () => _drawBoss(canvas, b),
      ));
    }

    drawables.sort((a, b) => a.y.compareTo(b.y));
    for (final d in drawables) {
      d.draw();
    }
  }

  void _drawHero(Canvas canvas) {
    final inAtk = engine.clock < engine.heroAtkUntil;
    final blinkAlpha =
        engine.iframe > 0 && ((engine.clock * 16).floor().isEven) ? 0.65 : 1.0;

    // 1. Alive idle breathing vs bouncy run stride
    final idleWeight = 1.0 - engine.heroMoveBlend;
    final breath = math.sin(engine.clock * 3.4) * idleWeight;
    final strideSin = math.sin(engine.heroWalkPhase);
    final strideHop = strideSin.abs() * 4.4 * engine.heroMoveBlend;
    final strideSquash = math.cos(engine.heroWalkPhase * 2.0) * 0.045 * engine.heroMoveBlend;
    final waddleDeg = strideSin * 2.6 * engine.heroMoveBlend;

    double sx = 1.0 - breath * 0.024 + strideSquash;
    double sy = 1.0 + breath * 0.034 - strideSquash;
    double liftZ = strideHop;
    double ox = 0;
    double oy = 0;

    // 2. Elastic 3-phase attack lunge (windup puff -> snap forward -> settle)
    if (engine.heroAtkPunchT > 0) {
      final p = (1.0 - engine.heroAtkPunchT / BattleEngine.heroAtkDur).clamp(0.0, 1.0);
      if (p < 0.25) {
        final k = p / 0.25;
        sx *= 1.0 + 0.08 * k;
        sy *= 1.0 - 0.07 * k;
      } else if (p < 0.60) {
        final k = math.sin(((p - 0.25) / 0.35) * math.pi);
        sx *= 1.0 + 0.10 * k;
        sy *= 1.0 - 0.06 * k;
        ox += engine.heroAtkDirX * 5.5 * k;
        oy += engine.heroAtkDirY * 3.5 * k;
        liftZ += 2.0 * k;
      } else {
        final k = 1.0 - (p - 0.60) / 0.40;
        sx *= 1.0 - 0.03 * k;
        sy *= 1.0 + 0.03 * k;
      }
    }

    // 3. Dash horizontal stretch
    if (engine.dashT > 0) {
      final dp = (engine.dashT / 0.18).clamp(0.0, 1.0);
      sx *= 1.0 + 0.20 * dp;
      sy *= 1.0 - 0.14 * dp;
      liftZ += 3.5 * dp;
    }

    // 4. Hit impact squash
    if (engine.heroHitSquashT > 0) {
      final hp = (engine.heroHitSquashT / 0.24).clamp(0.0, 1.0);
      final w = math.sin(hp * math.pi);
      sx *= 1.0 + 0.18 * w;
      sy *= 1.0 - 0.15 * w;
    }

    // Soft grounded golden player locator ring (warm glow projected onto grass)
    final ringPulse = 1.0 + math.sin(engine.clock * 3.0) * 0.04;
    canvas.save();
    canvas.translate(engine.px, engine.py);
    canvas.scale(1.0, 0.40);
    canvas.drawCircle(
      Offset.zero,
      21 * ringPulse,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          21 * ringPulse,
          const [
            Color(0x00FFE28A),
            Color(0x40FFE28A),
            Color(0x00FFE28A),
          ],
          const [0.45, 0.82, 1.0],
        ),
    );
    canvas.drawCircle(
      Offset.zero,
      18 * ringPulse,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = const Color(0x88FFE698),
    );
    canvas.restore();

    _drawSpriteEntity(
      canvas: canvas,
      stripKey: inAtk ? 'heroAtk' : 'hero',
      frame: engine.heroFrame,
      x: engine.px + ox,
      y: engine.py + oy,
      liftZ: liftZ,
      displaySize: 58,
      flipScale: engine.heroFlipScale,
      leanDeg: engine.heroLeanDeg + waddleDeg,
      scaleX: sx,
      scaleY: sy,
      alpha: blinkAlpha,
      colorFilter:
          engine.heroHitFlashT > 0 ? _hitFlashFilter : _biomeGrade(isHero: true),
      drawShadow: true,
    );
  }

  void _drawAlly(Canvas canvas, BattleAlly a) {
    final isHeavy = a.type == 'brick';
    final idleWeight = 1.0 - a.moveBlend;
    final breath = math.sin(engine.clock * 3.2 + a.orbit) * idleWeight;
    final strideSin = math.sin(a.walkPhase);
    final hopAmp = isHeavy ? 3.0 : 4.2;
    final liftZ = strideSin.abs() * hopAmp * a.moveBlend;
    final strideSquash = math.cos(a.walkPhase * 2.0) * (isHeavy ? 0.055 : 0.04) * a.moveBlend;
    final waddle = strideSin * (isHeavy ? 4.2 : 2.6) * a.moveBlend;

    double sx = 1.0 - breath * 0.024 + strideSquash;
    double sy = 1.0 + breath * 0.032 - strideSquash;
    double ox = 0;
    double oy = 0;

    // Elastic summon pop-in
    if (a.popT > 0) {
      final p = 1.0 - (a.popT / 0.34).clamp(0.0, 1.0);
      final pop = Curves.elasticOut.transform(p);
      sx *= 0.45 + 0.55 * pop;
      sy *= 0.45 + 0.55 * pop;
    }

    // Directional attack lunge
    if (a.atkPunchT > 0) {
      final p = (1.0 - a.atkPunchT / 0.28).clamp(0.0, 1.0);
      final k = math.sin(p * math.pi);
      sx *= 1.0 + 0.13 * k;
      sy *= 1.0 - 0.09 * k;
      ox += a.atkDirX * 5.0 * k;
      oy += a.atkDirY * 3.0 * k;
    }

    _drawSpriteEntity(
      canvas: canvas,
      stripKey: a.type,
      frame: a.frame,
      x: a.x + ox,
      y: a.y + oy,
      liftZ: liftZ,
      displaySize: 48,
      flipScale: a.flipScale,
      leanDeg: a.leanDeg + waddle,
      scaleX: sx,
      scaleY: sy,
      colorFilter: _biomeGrade(isHero: true),
      drawShadow: true,
    );

    // Subtle golden ally timer bar below feet
    final pct = (a.life / a.maxLife).clamp(0.0, 1.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(a.x, a.y + 11), width: 28, height: 3.5),
        const Radius.circular(2),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.45),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(a.x - 14, a.y + 9.25, 28 * pct, 3.5),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFFFFD873),
    );
  }

  void _drawBoss(Canvas canvas, BattleBoss b) {
    double jitterX = 0;
    double liftZ = 0;
    double sx = 1.0;
    double sy = 1.0;
    double extraLean = 0;

    final idleWeight = 1.0 - b.moveBlend;
    final breath = math.sin(engine.clock * 2.8) * idleWeight;
    final strideSin = math.sin(b.walkPhase);
    // Heavy predatory stomp
    liftZ += strideSin.abs() * 5.0 * b.moveBlend;
    final stompSquash = math.cos(b.walkPhase * 2.0) * 0.045 * b.moveBlend;
    sx *= 1.0 - breath * 0.025 + stompSquash;
    sy *= 1.0 + breath * 0.032 - stompSquash;
    extraLean += strideSin * 3.6 * b.moveBlend;

    // Entrance spring pop
    if (b.popT > 0) {
      final p = 1.0 - (b.popT / 0.42).clamp(0.0, 1.0);
      final pop = Curves.elasticOut.transform(p);
      sx *= 0.65 + 0.35 * pop;
      sy *= 0.65 + 0.35 * pop;
    }

    // Skill animation choreography
    if (b.skill != null) {
      final s = b.skill!;
      final cfg = s.cfg;
      if (s.phase == 'wind') {
        final p = (1.0 - s.t / cfg.windup).clamp(0.0, 1.0);
        jitterX = math.sin(engine.clock * 52) * (2.0 + p * 3.2);
        if (cfg.id == 'slam') {
          if (p < 0.72) {
            // Deep crouch coil
            final c = p / 0.72;
            sx *= 1.0 + 0.16 * c;
            sy *= 1.0 - 0.15 * c;
          } else {
            // Leap right before slam impact
            final lp = (p - 0.72) / 0.28;
            liftZ += math.sin(lp * math.pi * 0.85) * 34.0;
            sx *= 0.90;
            sy *= 1.14;
          }
        } else if (cfg.id == 'charge') {
          sx *= 1.0 - 0.10 * p;
          sy *= 1.0 + 0.08 * p;
        } else if (cfg.id == 'nova') {
          final pulse = 1.0 + p * 0.12 + math.sin(engine.clock * 22) * 0.03;
          sx *= pulse;
          sy *= pulse;
        }
      } else {
        // Fire phase impact squash / charge stretch
        if (cfg.id == 'slam') {
          final fp = (s.t / 0.24).clamp(0.0, 1.0);
          sx *= 1.0 + 0.22 * fp;
          sy *= 1.0 - 0.18 * fp;
        } else if (cfg.id == 'charge') {
          sx *= 1.14;
          sy *= 0.88;
          liftZ += 4.5;
        } else if (cfg.id == 'nova') {
          final fp = (s.t / 0.24).clamp(0.0, 1.0);
          sx *= 1.0 - 0.08 * fp;
          sy *= 1.0 + 0.12 * fp;
        }
      }
    }

    // Hit squash
    if (b.hitSquashT > 0) {
      final w = math.sin((b.hitSquashT / 0.18).clamp(0.0, 1.0) * math.pi);
      sx *= 1.0 + 0.09 * w;
      sy *= 1.0 - 0.08 * w;
    }

    ColorFilter cf = _biomeGrade();
    if (b.hitFlashT > 0 || b.castFlashT > 0) {
      cf = _hitFlashFilter;
    } else if (b.skill != null && b.skill!.phase == 'wind') {
      cf = const ColorFilter.mode(Color(0x55FF3B2F), BlendMode.srcATop);
    } else if (b.slowT > 0) {
      cf = _frostTintFilter;
    } else if (b.burnT > 0) {
      cf = _burnTintFilter;
    }

    _drawSpriteEntity(
      canvas: canvas,
      stripKey: 'boss',
      frame: b.frame,
      x: b.x + jitterX,
      y: b.y,
      liftZ: liftZ,
      displaySize: b.size,
      flipScale: b.flipScale,
      leanDeg: b.leanDeg + extraLean,
      scaleX: sx,
      scaleY: sy,
      colorFilter: cf,
      drawShadow: true,
      shadowWidthMul: 0.72,
    );
  }

  void _drawFoe(Canvas canvas, BattleFoe f) {
    if (f.dormant) {
      final pulse = 0.88 + 0.12 * math.sin(engine.clock * 3.2 + f.x * 0.05);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(f.x, f.y + 1),
          width: f.size * 0.90 * pulse,
          height: f.size * 0.34 * pulse,
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..color = const Color(0x88B874FF),
      );
      _drawSpriteEntity(
        canvas: canvas,
        stripKey: f.stripKey,
        frame: 0,
        x: f.x,
        y: f.y,
        displaySize: f.size * 0.84,
        flipScale: f.flipScale,
        colorFilter: _dormantFilter,
        drawShadow: true,
      );
      final bob = math.sin(engine.clock * 3.8 + f.y) * 3;
      final ry = f.y - f.size * 0.90 + bob;
      final diamond = Path()
        ..moveTo(f.x, ry - 4.5)
        ..lineTo(f.x + 3.5, ry)
        ..lineTo(f.x, ry + 4.5)
        ..lineTo(f.x - 3.5, ry)
        ..close();
      canvas.drawPath(diamond, Paint()..color = const Color(0xCCC68CFF));
      return;
    }

    // Wake burst ring
    if (f.wakeRingT > 0) {
      final p = 1.0 - f.wakeRingT / 0.45;
      canvas.drawCircle(
        Offset(f.x, f.y),
        f.size * (0.4 + p * 0.9),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6 * (1 - p)
          ..color = const Color(0xFFB874FF).withValues(alpha: 1 - p),
      );
    }

    // Soft glowing ranged caster ground ring
    if (f.ranged) {
      canvas.save();
      canvas.translate(f.x, f.y);
      canvas.scale(1.0, 0.40);
      canvas.drawCircle(
        Offset.zero,
        f.size * 0.48,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..color = const Color(0xAADF6BFF),
      );
      canvas.restore();
    }

    // Archetype-specific procedural motion
    final isBird = f.kind == 'crow' || f.swift;
    final isSpirit = f.kind == 'mask';
    final isHeavy = f.kind == 'axe';
    final isScout = f.kind == 'scout';

    double liftZ = 0;
    double sx = 1.0;
    double sy = 1.0;
    double extraLean = 0;
    double ox = 0;
    double oy = 0;

    if (isBird) {
      // Airborne flight hover + rhythmic wing-beat lift
      final wingWave = math.sin(f.walkPhase * 1.15);
      liftZ = (f.swift ? 13.5 : 9.5) + wingWave * 4.2;
      sx *= 1.0 + wingWave * 0.055;
      sy *= 1.0 - wingWave * 0.045;
      extraLean += math.cos(f.walkPhase * 0.7) * 4.0;
    } else if (isSpirit) {
      // Levitating forest imp with eerie pendulum sway
      liftZ = 6.5 + math.sin(f.walkPhase * 0.75) * 3.8;
      extraLean += math.sin(f.walkPhase * 0.5) * 7.5;
      final pulse = math.sin(f.walkPhase * 0.75) * 0.035;
      sx *= 1.0 - pulse;
      sy *= 1.0 + pulse;
    } else {
      // Grounded quadruped / biped gaits with alive idle breathing
      final idleW = 1.0 - f.moveBlend;
      final breath = math.sin(engine.clock * 3.2 + f.walkPhase) * idleW;
      final strideSin = math.sin(f.walkPhase);
      final hopAmp = isHeavy ? 2.6 : (isScout ? 4.4 : 3.2);
      liftZ = strideSin.abs() * hopAmp * f.moveBlend;
      final squashAmp = isHeavy ? 0.062 : 0.045;
      final strideSquash = math.cos(f.walkPhase * 2.0) * squashAmp * f.moveBlend;
      sx *= 1.0 - breath * 0.022 + strideSquash;
      sy *= 1.0 + breath * 0.030 - strideSquash;
      extraLean += strideSin * (isHeavy ? 5.2 : 2.8) * f.moveBlend;
    }

    // Elastic wake-up / spawn pop
    if (f.popT > 0) {
      final p = 1.0 - (f.popT / 0.34).clamp(0.0, 1.0);
      final pop = Curves.elasticOut.transform(p);
      sx *= 0.58 + 0.42 * pop;
      sy *= 0.58 + 0.42 * pop;
    }

    // Elastic hit impact squash
    if (f.hitSquashT > 0) {
      final hp = (f.hitSquashT / 0.22).clamp(0.0, 1.0);
      final w = math.sin(hp * math.pi);
      sx *= 1.0 + 0.22 * w;
      sy *= 1.0 - 0.18 * w;
    }

    // Directional attack lunge (melee bite / ranged cast recoil)
    if (f.atkPunchT > 0) {
      final ap = (1.0 - f.atkPunchT / 0.30).clamp(0.0, 1.0);
      final k = math.sin(ap * math.pi);
      if (f.ranged) {
        // Brief cast recoil & vertical swell
        sx *= 1.0 - 0.08 * k;
        sy *= 1.0 + 0.14 * k;
        ox -= f.atkDirX * 4.0 * k;
        oy -= f.atkDirY * 2.5 * k;
      } else {
        sx *= 1.0 + 0.15 * k;
        sy *= 1.0 - 0.10 * k;
        ox += f.atkDirX * 7.0 * k;
        oy += f.atkDirY * 4.5 * k;
        liftZ += 2.5 * k;
      }
    }

    // Swift Crow cyan speed halo (aligned with flying altitude)
    if (f.swift) {
      canvas.drawCircle(
        Offset(f.x, f.y - f.size * 0.42 - liftZ),
        f.size * 0.52,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(f.x, f.y - f.size * 0.42 - liftZ),
            f.size * 0.52,
            const [Color(0x554CEBFF), Color(0x004CEBFF)],
          ),
      );
    }

    ColorFilter cf = _biomeGrade();
    if (f.hitFlashT > 0) {
      cf = _hitFlashFilter;
    } else if (f.slowT > 0) {
      cf = _frostTintFilter;
    } else if (f.burnT > 0) {
      cf = _burnTintFilter;
    }

    _drawSpriteEntity(
      canvas: canvas,
      stripKey: f.stripKey,
      frame: f.frame,
      x: f.x + ox,
      y: f.y + oy,
      liftZ: liftZ,
      displaySize: f.size,
      flipScale: f.flipScale,
      leanDeg: f.leanDeg + extraLean,
      scaleX: sx,
      scaleY: sy,
      colorFilter: cf,
      drawShadow: true,
    );

    // Compact HP bar (shown when damaged)
    if (f.hp < f.hpMax) {
      final w = f.size * 0.72;
      final hy = f.y - f.size * 1.02 - liftZ;
      final pct = (f.hp / f.hpMax).clamp(0.0, 1.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(f.x, hy), width: w, height: 4.5),
          const Radius.circular(2.5),
        ),
        Paint()..color = const Color(0xAA160C08),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(f.x - w / 2, hy - 2.25, w * pct, 4.5),
          const Radius.circular(2.5),
        ),
        Paint()..color = const Color(0xFFE84840),
      );
    }
  }

  /// Draws a two-layer biome-tinted soft shadow (directional cast + tight ground contact AO).
  void _drawSoftShadow(
    Canvas canvas,
    double x,
    double y,
    double width,
    double height,
    Color baseColor,
    double opacity, {
    double liftZ = 0,
  }) {
    final safeLift = math.max(0.0, liftZ);
    final altScale = 1.0 / (1.0 + safeLift * 0.022);
    final altAlpha = 1.0 / (1.0 + safeLift * 0.032);
    final w = width * altScale;
    final h = height * altScale;
    final a = (opacity * altAlpha).clamp(0.0, 0.85);
    if (a < 0.01 || w < 1) return;

    // 1. Directional soft cast shadow shifted down-right (matching top-left sunlit forest light)
    canvas.save();
    canvas.translate(x + 3.0 + safeLift * 0.18, y + 1.5);
    canvas.scale(1.0, h / math.max(1.0, w));
    canvas.drawCircle(
      Offset.zero,
      w * 0.58,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          w * 0.58,
          [
            baseColor.withValues(alpha: a),
            baseColor.withValues(alpha: a * 0.45),
            baseColor.withValues(alpha: 0.0),
          ],
          const [0.0, 0.58, 1.0],
        ),
    );
    canvas.restore();

    // 2. Tight dark contact ambient occlusion directly beneath planted feet
    if (safeLift < 8.0) {
      final aoFade = (1.0 - safeLift / 8.0).clamp(0.0, 1.0);
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(1.0, (h * 0.72) / math.max(1.0, w * 0.68));
      canvas.drawCircle(
        Offset.zero,
        w * 0.34,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            w * 0.34,
            [
              baseColor.withValues(alpha: a * 0.75 * aoFade),
              baseColor.withValues(alpha: 0.0),
            ],
          ),
      );
      canvas.restore();
    }
  }

  /// Foot-pivoted sprite renderer: feet rest exactly at (x, y), and all
  /// lean, squash-and-stretch, and smooth horizontal flip pivot cleanly around the feet.
  void _drawSpriteEntity({
    required Canvas canvas,
    required String stripKey,
    required int frame,
    required double x,
    required double y,
    double liftZ = 0,
    required double displaySize,
    required double flipScale,
    double leanDeg = 0,
    double scaleX = 1.0,
    double scaleY = 1.0,
    double alpha = 1.0,
    ColorFilter? colorFilter,
    required bool drawShadow,
    double shadowWidthMul = 0.68,
  }) {
    final cfg = kStrips[stripKey];
    if (cfg == null) return;
    final img = AssetCache.instance.image(cfg.file);
    if (img == null) return;

    if (drawShadow) {
      _drawSoftShadow(
        canvas,
        x,
        y + 1.0,
        displaySize * shadowWidthMul,
        displaySize * shadowWidthMul * 0.34,
        _shadowBaseColor(),
        0.42 * alpha,
        liftZ: liftZ,
      );
    }

    final s = displaySize / cfg.contentHeight;
    final drawW = cfg.cell * s;
    final drawH = cfg.cell * s;
    final safeFrame = frame % cfg.frames;

    canvas.save();
    // Anchor exactly at ground foot point (x, y - liftZ)
    canvas.translate(x, y - liftZ);
    if (leanDeg != 0) canvas.rotate(leanDeg * math.pi / 180.0);
    canvas.scale(flipScale * scaleX, scaleY);

    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Colors.white.withValues(alpha: alpha)
      ..colorFilter = colorFilter;

    canvas.drawImageRect(
      img,
      Rect.fromLTWH(
        (safeFrame * cfg.cell).toDouble(),
        0,
        cfg.cell.toDouble(),
        cfg.cell.toDouble(),
      ),
      Rect.fromLTRB(-drawW / 2, -drawH, drawW / 2, 0),
      paint,
    );
    canvas.restore();
  }

  void _drawBlades(Canvas canvas) {
    for (final u in engine.activeUlts) {
      if (u.kind != 'blades') continue;
      const rad = 96.0;
      for (int k = 0; k < 3; k++) {
        final a = u.t * 7.0 + k * math.pi * 2 / 3;
        final bx = engine.px + math.cos(a) * rad;
        final by = engine.py + math.sin(a) * rad * 0.8;
        canvas.save();
        canvas.translate(bx, by);
        canvas.rotate(u.t * 15);
        final bladePaint = Paint()..color = const Color(0xFFDFF6FF);
        for (int b = 0; b < 3; b++) {
          canvas.rotate(math.pi * 2 / 3);
          final path = Path()
            ..moveTo(0, -4)
            ..quadraticBezierTo(16, -12, 22, 0)
            ..quadraticBezierTo(10, 6, 0, 4)
            ..close();
          canvas.drawPath(path, bladePaint);
        }
        canvas.drawCircle(
          Offset.zero,
          6,
          Paint()..color = const Color(0xFF47C1FF),
        );
        canvas.restore();
      }
    }
  }

  void _drawProjectiles(Canvas canvas) {
    for (final s in engine.shots) {
      if (!_inView(s.x, s.y, 28)) continue;
      final c = Offset(s.x, s.y);
      final r = s.fromAlly ? 8.5 : (s.crit ? 12.5 : 10.5);
      final col = s.fromAlly
          ? const Color(0xFFFFD873)
          : (s.emberDps > 0
              ? const Color(0xFFFFA552)
              : (s.frostPct > 0
                  ? const Color(0xFF8BE8FF)
                  : (s.poisonDps > 0
                      ? const Color(0xFF8EF078)
                      : const Color(0xFFE8FAFF))));

      canvas.drawLine(
        c,
        Offset(s.x - s.vx * 0.045, s.y - s.vy * 0.045),
        Paint()
          ..strokeWidth = r * 1.15
          ..strokeCap = StrokeCap.round
          ..color = col.withValues(alpha: 0.35),
      );
      canvas.drawCircle(
        c,
        r * 1.45,
        Paint()
          ..shader = ui.Gradient.radial(
            c,
            r * 1.45,
            [col.withValues(alpha: 0.55), col.withValues(alpha: 0.0)],
          ),
      );
      canvas.drawCircle(c, r, Paint()..color = col);
      canvas.drawCircle(
        c - Offset(r * 0.25, r * 0.25),
        r * 0.42,
        Paint()..color = Colors.white.withValues(alpha: 0.9),
      );
    }

    for (final es in engine.enemyShots) {
      if (!_inView(es.x, es.y, 28)) continue;
      final c = Offset(es.x, es.y);
      canvas.drawCircle(
        c,
        18,
        Paint()
          ..shader = ui.Gradient.radial(
            c,
            18,
            const [Color(0xAAFF58D8), Color(0x00FF58D8)],
          ),
      );
      canvas.drawCircle(c, 10, Paint()..color = const Color(0xFFE040C8));
      canvas.drawCircle(c, 5.5, Paint()..color = const Color(0xFFFFD4F8));
    }
  }

  void _drawMeteors(Canvas canvas) {
    for (final m in engine.meteors) {
      final p = (m.t / m.dur).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(m.targetX, m.targetY),
        48 * (0.4 + p * 0.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..color = const Color(0xFFFF7A3B).withValues(alpha: 0.35 + p * 0.55),
      );
      final startX = m.targetX - 140;
      final startY = m.targetY - 360;
      final curX = startX + (m.targetX - startX) * p;
      final curY = startY + (m.targetY - startY) * p;
      canvas.drawLine(
        Offset(curX, curY),
        Offset(curX - 36, curY - 92),
        Paint()
          ..strokeWidth = 14
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xBBFF7A24),
      );
      canvas.drawCircle(
        Offset(curX, curY),
        16,
        Paint()..color = const Color(0xFFFFB240),
      );
      canvas.drawCircle(
        Offset(curX, curY),
        9,
        Paint()..color = const Color(0xFFFFF4C2),
      );
    }
  }

  void _drawSparks(Canvas canvas) {
    for (final s in engine.sparks) {
      if (!_inView(s.x, s.y, 16)) continue;
      final p = (s.t / s.dur).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(s.x, s.y),
        s.size * (1 - p * 0.5),
        Paint()..color = s.color.withValues(alpha: (1 - p) * s.color.a),
      );
    }
  }

  void _drawAmbientMotes(Canvas canvas) {
    final isNight = engine.levelDef.night;
    final isBossBiome = engine.levelDef.bgKey == 'bg_battle_boss';
    final col = isBossBiome
        ? const Color(0xFFD69BFF)
        : (isNight ? const Color(0xFF9BE6FF) : const Color(0xFFFFF2A6));

    for (final m in engine.ambientMotes) {
      final mx = m.x + math.sin(engine.clock * m.spd + m.phase) * 26;
      final my = m.y + math.cos(engine.clock * m.spd * 0.8 + m.phase) * 20;
      if (!_inView(mx, my, 12)) continue;
      final a =
          0.20 + 0.55 * (0.5 + 0.5 * math.sin(engine.clock * 1.8 + m.phase));
      canvas.drawCircle(
        Offset(mx, my),
        4.8,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(mx, my),
            4.8,
            [col.withValues(alpha: a), col.withValues(alpha: 0)],
          ),
      );
    }
  }

  void _drawFloatingTexts(Canvas canvas) {
    for (final f in engine.floats) {
      final p = (f.t / f.dur).clamp(0.0, 1.0);
      final alpha = p < 0.7 ? 1.0 : (1.0 - (p - 0.7) / 0.3).clamp(0.0, 1.0);
      final dy = -Curves.easeOut.transform(p) * (f.large ? 52 : 38);
      final sc = f.large && p < 0.2 ? 0.7 + (p / 0.2) * 0.45 : 1.0;

      final tp = TextPainter(
        text: TextSpan(
          text: f.text,
          style: TextStyle(
            fontSize: f.large ? 17 : 13.5,
            fontWeight: FontWeight.w900,
            color: f.color.withValues(alpha: alpha),
            shadows: [
              Shadow(
                color: Colors.black.withValues(alpha: 0.85 * alpha),
                offset: const Offset(0, 1.5),
                blurRadius: 2,
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      canvas.save();
      canvas.translate(f.x, f.y + dy);
      canvas.scale(sc, sc);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
  }

  void _drawScreenVeils(Canvas canvas) {
    const full = Rect.fromLTWH(0, 0, GameConst.designW, GameConst.designH);
    final isBoss = engine.levelDef.bgKey == 'bg_battle_boss';
    final isNight = engine.levelDef.night;

    // 1. Shared world atmospheric lighting unifying terrain, hero, and monsters
    if (!isNight && !isBoss) {
      // Soft golden canopy sunbeams drifting from top-left (matching bg_battle_day.jpg)
      final drift = math.sin(engine.clock * 0.35) * 18.0;
      canvas.save();
      canvas.translate(-20 + drift, -40);
      canvas.rotate(0.46);
      for (int i = 0; i < 3; i++) {
        final bx = 70.0 + i * 145.0;
        final bw = 72.0 + (i == 1 ? 26.0 : 0.0);
        final rect = Rect.fromLTWH(bx, 0, bw, 560);
        canvas.drawRect(
          rect,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(bx, 0),
              Offset(bx, 560),
              const [
                Color(0x1CFFF6C4),
                Color(0x0CFFEFA8),
                Color(0x00FFEFA8),
              ],
              const [0.0, 0.42, 1.0],
            ),
        );
      }
      canvas.restore();
    } else if (isNight) {
      // Crisp moonlit atmosphere (world map & entities are already cool-graded)
      canvas.drawRect(
        full,
        Paint()
          ..color = const Color(0xFF163268).withValues(alpha: 0.12)
          ..blendMode = BlendMode.multiply,
      );
      // Soft warm hero lantern glow in the moonlight so hero pops naturally
      final hx = engine.px - engine.camX;
      final hy = engine.py - engine.camY - 20;
      canvas.drawCircle(
        Offset(hx, hy),
        140,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(hx, hy),
            140,
            const [Color(0x1EFFE49E), Color(0x00FFE49E)],
          ),
      );
      canvas.drawRect(
        full,
        Paint()
          ..shader = ui.Gradient.radial(
            const Offset(GameConst.designW / 2, GameConst.designH / 2),
            GameConst.designH * 0.60,
            const [Color(0x00081226), Color(0x48050B1C)],
          ),
      );
    } else if (isBoss) {
      // Subtle crimson-violet moonlit haze at screen edges unifying Boss Thorn Ring
      canvas.drawRect(
        full,
        Paint()
          ..shader = ui.Gradient.radial(
            const Offset(GameConst.designW / 2, GameConst.designH / 2),
            GameConst.designH * 0.60,
            const [Color(0x001E0826), Color(0x461A0622)],
            const [0.46, 1.0],
          ),
      );
    }

    // 2. Active buff edge aura
    for (final k in const ['tornado', 'honey', 'clover', 'chili']) {
      if ((engine.buffs[k] ?? 0) > 0) {
        final col = kPowerups[k]!.color;
        canvas.drawRect(
          full,
          Paint()
            ..shader = ui.Gradient.radial(
              const Offset(GameConst.designW / 2, GameConst.designH / 2),
              GameConst.designH * 0.56,
              [col.withValues(alpha: 0), col.withValues(alpha: 0.34)],
              const [0.48, 1.0],
            ),
        );
        break;
      }
    }

    // 3. Melee hit flash
    if (engine.meleeFlashT > 0) {
      final a = (engine.meleeFlashT / 0.20).clamp(0.0, 1.0);
      canvas.drawRect(
        full,
        Paint()..color = const Color(0xFFFFD8C8).withValues(alpha: a * 0.26),
      );
    }

    // 4. Ranged Caster purple edge vignette
    if (engine.rangedVignetteT > 0) {
      final a = (engine.rangedVignetteT / 0.44).clamp(0.0, 1.0);
      canvas.drawRect(
        full,
        Paint()
          ..shader = ui.Gradient.radial(
            const Offset(GameConst.designW / 2, GameConst.designH / 2),
            GameConst.designH * 0.55,
            [
              const Color(0x00D63FC0),
              const Color(0xFFD63FC0).withValues(alpha: a * 0.62),
            ],
            const [0.44, 1.0],
          ),
      );
    }
  }

  bool _inView(double x, double y, double pad) {
    return x + pad > engine.camX &&
        x - pad < engine.camX + GameConst.designW &&
        y + pad > engine.camY &&
        y - pad < engine.camY + GameConst.designH;
  }

  @override
  bool shouldRepaint(covariant BattlePainter old) => true;
}
