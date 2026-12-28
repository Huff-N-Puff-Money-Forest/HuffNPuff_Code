import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import '../data/game_constants.dart';

/// Loads and caches all `ui.Image` sprites and pre-bakes the 1290x2796
/// seamless forest world maps offscreen for stable 60fps Canvas rendering.
class AssetCache {
  AssetCache._();
  static final AssetCache instance = AssetCache._();

  final Map<String, ui.Image> _images = {};
  final Map<String, ui.Image> _worldMaps = {};
  bool _loaded = false;

  bool get isLoaded => _loaded;
  ui.Image? image(String fileName) => _images[fileName];

  String _mapCacheKey(String bgKey, bool night) =>
      '${bgKey}_${night ? 'night' : 'day'}';

  ui.Image? worldMap(String bgKey, {bool night = false}) =>
      _worldMaps[_mapCacheKey(bgKey, night)] ?? _worldMaps[bgKey];

  static const List<String> _requiredImages = [
    'bg_start.jpg',
    'bg_hub.jpg',
    'bg_battle_day.jpg',
    'bg_battle_boss.jpg',
    'hero_portrait.png',
    'hero_body.png',
    'boss_wolf.png',
    'foe_crow.png',
    'foe_mask.png',
    'foe_scout.png',
    'foe_axe.png',
    'foe_shaman.png',
    'ally_straw.png',
    'ally_wood.png',
    'ally_brick.png',
    'chest_wood.png',
    'chest_silver.png',
    'chest_gold.png',
    'icon_coin.png',
    'icon_diamond.png',
    'logo.png',
    'prop_bush.webp',
    'prop_flower.webp',
    'prop_grass.webp',
    'prop_log.webp',
    'prop_mossrock.webp',
    'prop_pebbles.webp',
    'prop_rock.webp',
    'prop_stump.webp',
    'strip_hero_walk.webp',
    'strip_hero_atk.webp',
    'strip_boss.webp',
    'strip_crow.webp',
    'strip_mask.webp',
    'strip_scout.webp',
    'strip_axe.webp',
    'strip_shaman.webp',
    'strip_straw.webp',
    'strip_wood.webp',
    'strip_brick.webp',
  ];

  Future<void> preloadAll({void Function(double progress)? onProgress}) async {
    if (_loaded) {
      onProgress?.call(1.0);
      return;
    }
    int done = 0;
    final total = _requiredImages.length;
    for (final file in _requiredImages) {
      if (!_images.containsKey(file)) {
        try {
          final data = await rootBundle.load('assets/images/$file');
          final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
          final frame = await codec.getNextFrame();
          _images[file] = frame.image;
        } catch (_) {}
      }
      done++;
      onProgress?.call(done / total);
    }
    _loaded = true;
  }

  Future<ui.Image?> ensureWorldMap(String bgKey, {bool night = false}) async {
    final key = _mapCacheKey(bgKey, night);
    if (_worldMaps.containsKey(key)) return _worldMaps[key];
    await preloadAll();
    final isBoss = bgKey == 'bg_battle_boss';
    final baseFile = isBoss ? 'bg_battle_boss.jpg' : 'bg_battle_day.jpg';
    final baseImg = _images[baseFile];
    if (baseImg == null) return null;

    final baked = await _bakeWorldMap(baseImg, isBoss: isBoss, isNight: night);
    _worldMaps[key] = baked;
    return baked;
  }

  Future<ui.Image> _bakeWorldMap(
    ui.Image baseImg, {
    required bool isBoss,
    required bool isNight,
  }) async {
    const double w = GameConst.worldW;
    const double h = GameConst.worldH;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, const ui.Rect.fromLTWH(0, 0, w, h));

    int seed = (isBoss ? 20261209 : 20261127) + (isNight ? 911 : 0);
    double rndS() {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      return seed / 0x7fffffff;
    }

    double rndRange(double a, double b) => a + rndS() * (b - a);

    // 1. Mirrored ground tile fill with cohesive biome tone grading
    final src = isBoss
        ? const ui.Rect.fromLTWH(118, 388, 196, 148)
        : const ui.Rect.fromLTWH(132, 496, 196, 196);
    final bw = src.width;
    final bh = src.height;

    // Slightly calm overly neon yellow-green saturation on Day ground so painted characters
    // and lush foliage sit harmoniously in the same world; cool-grade Night ground directly.
    final ui.ColorFilter groundFilter = isNight
        ? (isBoss
            ? const ui.ColorFilter.matrix([
                0.66, 0.04, 0.08, 0, -4,
                0.04, 0.62, 0.14, 0, -4,
                0.08, 0.10, 0.88, 0, 10,
                0, 0, 0, 1, 0,
              ])
            : const ui.ColorFilter.matrix([
                0.42, 0.10, 0.10, 0, -8,
                0.08, 0.62, 0.18, 0, 4,
                0.10, 0.24, 0.82, 0, 24,
                0, 0, 0, 1, 0,
              ]))
        : (isBoss
            ? const ui.ColorFilter.matrix([
                0.96, 0.02, 0.02, 0, 2,
                0.02, 0.92, 0.02, 0, 0,
                0.02, 0.02, 0.96, 0, 4,
                0, 0, 0, 1, 0,
              ])
            : const ui.ColorFilter.matrix([
                0.86, 0.08, 0.02, 0, 2,
                0.05, 0.88, 0.04, 0, 0,
                0.02, 0.06, 0.84, 0, 6,
                0, 0, 0, 1, 0,
              ]));

    final tilePaint = ui.Paint()
      ..filterQuality = ui.FilterQuality.medium
      ..colorFilter = groundFilter;

    for (int y = -1; y * bh < h + bh; y++) {
      for (int x = -1; x * bw < w + bw; x++) {
        canvas.save();
        final flipX = x.isOdd;
        final flipY = y.isOdd;
        canvas.translate(x * bw + (flipX ? bw : 0), y * bh + (flipY ? bh : 0));
        canvas.scale(flipX ? -1.0 : 1.0, flipY ? -1.0 : 1.0);
        canvas.drawImageRect(
          baseImg,
          src,
          ui.Rect.fromLTWH(0, 0, bw, bh),
          tilePaint,
        );
        canvas.restore();
      }
    }

    // 2. Organic forest floor paths & subtle mossy earth clearings (breaks tile repetition)
    if (!isBoss) {
      // Soft winding meadow dirt trail passing near center
      final trailPaint = ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeCap = ui.StrokeCap.round
        ..strokeWidth = 112
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 42)
        ..color = isNight
            ? const ui.Color.fromRGBO(54, 72, 86, 0.22)
            : const ui.Color.fromRGBO(168, 134, 74, 0.20);
      final trail = ui.Path()
        ..moveTo(w * 0.24, -40)
        ..cubicTo(w * 0.68, h * 0.22, w * 0.18, h * 0.44, w * 0.52, h * 0.54)
        ..cubicTo(w * 0.84, h * 0.65, w * 0.28, h * 0.84, w * 0.62, h + 40);
      canvas.drawPath(trail, trailPaint);

      final innerTrail = ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeCap = ui.StrokeCap.round
        ..strokeWidth = 54
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 22)
        ..color = isNight
            ? const ui.Color.fromRGBO(86, 114, 132, 0.14)
            : const ui.Color.fromRGBO(210, 174, 108, 0.16);
      canvas.drawPath(trail, innerTrail);
    }

    // 3. Large organic dappled canopy shadows & warm sunlit / moonlit clearings
    for (int i = 0; i < 88; i++) {
      final rx = rndRange(0, w);
      final ry = rndRange(0, h);
      final rr = rndRange(180, 480);
      final dark = rndS() > 0.48;
      final ui.Color centerCol;
      if (isBoss) {
        centerCol = dark
            ? const ui.Color.fromRGBO(18, 6, 28, 0.20)
            : const ui.Color.fromRGBO(175, 92, 220, 0.08);
      } else if (isNight) {
        centerCol = dark
            ? const ui.Color.fromRGBO(6, 14, 34, 0.22)
            : const ui.Color.fromRGBO(132, 212, 255, 0.10);
      } else {
        centerCol = dark
            ? const ui.Color.fromRGBO(20, 54, 12, 0.14)
            : const ui.Color.fromRGBO(255, 244, 176, 0.13);
      }
      final paint = ui.Paint()
        ..shader = ui.Gradient.radial(
          ui.Offset(rx, ry),
          rr,
          [centerCol, const ui.Color.fromRGBO(0, 0, 0, 0)],
        );
      canvas.drawCircle(ui.Offset(rx, ry), rr, paint);
    }

    // 4. Fine painterly ground blades / pebbles micro-texture for scale grounding
    final bladePaint = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeCap = ui.StrokeCap.round;
    for (int i = 0; i < 420; i++) {
      final gx = rndRange(24, w - 24);
      final gy = rndRange(80, h - 24);
      final light = rndS() > 0.5;
      if (isBoss) {
        // Subtle ground cracks & mossy specks
        bladePaint
          ..strokeWidth = rndRange(1.0, 2.0)
          ..color = light
              ? const ui.Color.fromRGBO(124, 136, 76, 0.22)
              : const ui.Color.fromRGBO(24, 12, 32, 0.24);
        final a = rndRange(0, math.pi * 2);
        final len = rndRange(5, 13);
        canvas.drawLine(
          ui.Offset(gx, gy),
          ui.Offset(gx + math.cos(a) * len, gy + math.sin(a) * len * 0.6),
          bladePaint,
        );
      } else {
        // Tiny 3-blade painted grass tuft embedded in turf
        bladePaint
          ..strokeWidth = rndRange(1.4, 2.2)
          ..color = isNight
              ? (light
                  ? const ui.Color.fromRGBO(94, 168, 178, 0.24)
                  : const ui.Color.fromRGBO(12, 38, 48, 0.28))
              : (light
                  ? const ui.Color.fromRGBO(196, 224, 88, 0.30)
                  : const ui.Color.fromRGBO(42, 92, 22, 0.24));
        final sz = rndRange(5, 10);
        for (int b = -1; b <= 1; b++) {
          final p = ui.Path()
            ..moveTo(gx + b * 2.5, gy)
            ..quadraticBezierTo(
              gx + b * 4.5,
              gy - sz * 0.6,
              gx + b * 6.5,
              gy - sz,
            );
          canvas.drawPath(p, bladePaint);
        }
      }
    }

    // 5. Atmospheric weathered stone ritual altar on Boss / Thorn biomes
    if (isBoss) {
      const cx = w / 2;
      const cy = h / 2;
      const r = 430.0;

      // Dark stone-bed recess under rune ring
      canvas.drawCircle(
        const ui.Offset(cx, cy),
        r,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 46
          ..color = const ui.Color.fromRGBO(22, 10, 32, 0.36)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 10),
      );
      // Soft arcane aura glow
      canvas.drawCircle(
        const ui.Offset(cx, cy),
        r,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 24
          ..color = const ui.Color.fromRGBO(186, 94, 255, 0.22)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 18),
      );
      // Weathered segmented rune arcs (less sterile than a solid flat vector circle)
      final arcPaint = ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..strokeCap = ui.StrokeCap.round
        ..color = const ui.Color.fromRGBO(208, 146, 255, 0.44);
      final innerArcPaint = ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = ui.StrokeCap.round
        ..color = const ui.Color.fromRGBO(234, 198, 255, 0.40);
      for (int i = 0; i < 12; i++) {
        final a0 = i / 12.0 * math.pi * 2 + 0.08;
        const sweep = math.pi * 2 / 12.0 - 0.16;
        canvas.drawArc(
          ui.Rect.fromCircle(center: const ui.Offset(cx, cy), radius: r),
          a0,
          sweep,
          false,
          arcPaint,
        );
        canvas.drawArc(
          ui.Rect.fromCircle(center: const ui.Offset(cx, cy), radius: r - 30),
          a0 + 0.04,
          sweep - 0.08,
          false,
          innerArcPaint,
        );
        // Subtle glowing diamond rune node
        final na = i / 12.0 * math.pi * 2;
        final nx = cx + math.cos(na) * r;
        final ny = cy + math.sin(na) * r;
        canvas.drawCircle(
          ui.Offset(nx, ny),
          14,
          ui.Paint()
            ..shader = ui.Gradient.radial(
              ui.Offset(nx, ny),
              14,
              const [
                ui.Color.fromRGBO(224, 168, 255, 0.65),
                ui.Color.fromRGBO(160, 72, 255, 0.0),
              ],
            ),
        );
        final diamond = ui.Path()
          ..moveTo(nx, ny - 6)
          ..lineTo(nx + 5, ny)
          ..lineTo(nx, ny + 6)
          ..lineTo(nx - 5, ny)
          ..close();
        canvas.drawPath(
          diamond,
          ui.Paint()..color = const ui.Color.fromRGBO(244, 218, 255, 0.72),
        );
      }
    }

    // 6. Scatter biome-harmonized props with soft grounded ambient occlusion
    final propDefs = isBoss
        ? const [
            ('prop_rock.webp', 24, 0.24, 0.34),
            ('prop_mossrock.webp', 16, 0.22, 0.30),
            ('prop_pebbles.webp', 26, 0.18, 0.26),
            ('prop_log.webp', 12, 0.24, 0.34),
            ('prop_stump.webp', 12, 0.20, 0.28),
            ('prop_grass.webp', 26, 0.15, 0.22),
          ]
        : const [
            ('prop_rock.webp', 26, 0.23, 0.32),
            ('prop_pebbles.webp', 32, 0.19, 0.27),
            ('prop_mossrock.webp', 18, 0.22, 0.30),
            ('prop_bush.webp', 26, 0.24, 0.34),
            ('prop_grass.webp', 46, 0.15, 0.24),
            ('prop_flower.webp', 34, 0.15, 0.22),
            ('prop_stump.webp', 14, 0.20, 0.28),
            ('prop_log.webp', 11, 0.24, 0.33),
          ];

    final placed = <ui.Offset>[];
    // Biome lighting filter for props so rocks/logs/bushes match the exact terrain illumination
    final ui.ColorFilter propColorFilter = isBoss
        ? const ui.ColorFilter.matrix([
            0.70, 0.04, 0.06, 0, -4,
            0.03, 0.62, 0.06, 0, -6,
            0.06, 0.04, 0.78, 0, 8,
            0, 0, 0, 1, 0,
          ])
        : (isNight
            ? const ui.ColorFilter.matrix([
                0.50, 0.08, 0.10, 0, -6,
                0.06, 0.68, 0.16, 0, 2,
                0.08, 0.18, 0.86, 0, 16,
                0, 0, 0, 1, 0,
              ])
            : const ui.ColorFilter.matrix([
                0.98, 0.04, 0.00, 0, 4,
                0.02, 0.98, 0.00, 0, 3,
                0.00, 0.02, 0.88, 0, -2,
                0, 0, 0, 1, 0,
              ]));

    final propPaint = ui.Paint()
      ..filterQuality = ui.FilterQuality.medium
      ..colorFilter = propColorFilter;

    final shadowCol = isBoss
        ? const ui.Color.fromRGBO(16, 6, 22, 0.42)
        : (isNight
            ? const ui.Color.fromRGBO(4, 12, 28, 0.42)
            : const ui.Color.fromRGBO(22, 52, 10, 0.34));
    final aoCol = isBoss
        ? const ui.Color.fromRGBO(12, 4, 18, 0.48)
        : (isNight
            ? const ui.Color.fromRGBO(3, 8, 22, 0.48)
            : const ui.Color.fromRGBO(18, 44, 8, 0.38));

    for (final (file, count, sMin, sMax) in propDefs) {
      final im = _images[file];
      if (im == null) continue;
      final isFlatFlora = file == 'prop_grass.webp' || file == 'prop_flower.webp';
      for (int i = 0; i < count; i++) {
        double px = 0, py = 0;
        bool ok = false;
        for (int tries = 0; tries < 60 && !ok; tries++) {
          px = rndRange(56, w - 56);
          py = rndRange(130, h - 56);
          if ((ui.Offset(px, py) - const ui.Offset(w / 2, h / 2)).distance < 170) {
            continue;
          }
          ok = placed.every((q) => (q - ui.Offset(px, py)).distance > 70);
        }
        if (!ok) continue;
        placed.add(ui.Offset(px, py));
        final sc = rndRange(sMin, sMax);
        final pw = im.width * sc;
        final ph = im.height * sc;

        // Soft directional cast shadow (shifted down-right matching top-left sunlight)
        final shCenter = ui.Offset(px + (isFlatFlora ? 2 : 5), py + ph * 0.32);
        final shW = pw * (isFlatFlora ? 0.72 : 0.96);
        final shH = ph * (isFlatFlora ? 0.24 : 0.34);
        canvas.save();
        canvas.translate(shCenter.dx, shCenter.dy);
        canvas.scale(1.0, shH / math.max(1.0, shW));
        canvas.drawCircle(
          ui.Offset.zero,
          shW * 0.52,
          ui.Paint()
            ..shader = ui.Gradient.radial(
              ui.Offset.zero,
              shW * 0.52,
              [shadowCol, const ui.Color.fromRGBO(0, 0, 0, 0)],
            ),
        );
        canvas.restore();

        // Tight contact ambient occlusion right under base so prop embeds into turf
        if (!isFlatFlora) {
          canvas.save();
          canvas.translate(px, py + ph * 0.30);
          canvas.scale(1.0, 0.34);
          canvas.drawCircle(
            ui.Offset.zero,
            pw * 0.38,
            ui.Paint()
              ..shader = ui.Gradient.radial(
                ui.Offset.zero,
                pw * 0.38,
                [aoCol, const ui.Color.fromRGBO(0, 0, 0, 0)],
              ),
          );
          canvas.restore();
        }

        canvas.save();
        canvas.translate(px, py);
        if (rndS() > 0.5) canvas.scale(-1, 1);
        canvas.drawImageRect(
          im,
          ui.Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
          ui.Rect.fromCenter(center: ui.Offset.zero, width: pw, height: ph),
          propPaint,
        );
        canvas.restore();
      }
    }

    // 7. Subtle outer forest boundary vignette
    final vignette = ui.Paint()
      ..shader = ui.Gradient.radial(
        const ui.Offset(w / 2, h / 2),
        w * 1.15,
        [
          const ui.Color.fromRGBO(0, 0, 0, 0.0),
          isBoss
              ? const ui.Color.fromRGBO(16, 4, 22, 0.50)
              : (isNight
                  ? const ui.Color.fromRGBO(4, 10, 24, 0.52)
                  : const ui.Color.fromRGBO(10, 24, 8, 0.40)),
        ],
        const [0.42, 1.0],
      );
    canvas.drawRect(const ui.Rect.fromLTWH(0, 0, w, h), vignette);

    final picture = recorder.endRecording();
    final image = await picture.toImage(w.toInt(), h.toInt());
    picture.dispose();
    return image;
  }
}
