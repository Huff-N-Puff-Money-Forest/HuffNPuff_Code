import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../services/audio_service.dart';
import '../theme/game_theme.dart';

/// Full-screen 1.64s Trials Rank-Up celebration:
/// Soft veil -> expanding golden glow -> 3 staggered rings -> bouncing medal
/// + rank title -> 24 radial star particles -> smooth fade-out.
Future<void> showRankUpCelebration({
  required BuildContext context,
  required String rankName,
  required String subtitle,
}) async {
  AudioService.instance.rankUp();
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;

  final completer = _RankUpCompleter();
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _RankUpOverlay(
      rankName: rankName,
      subtitle: subtitle,
      onDone: () {
        entry.remove();
        completer.complete();
      },
    ),
  );
  overlay.insert(entry);
  await completer.future;
}

class _RankUpCompleter {
  bool _done = false;
  final List<VoidCallback> _listeners = [];
  Future<void> get future async {
    if (_done) return;
    await Future<void>.delayed(const Duration(milliseconds: 1640));
  }

  void complete() {
    _done = true;
    for (final fn in _listeners) {
      fn();
    }
    _listeners.clear();
  }
}

class _RankUpOverlay extends StatefulWidget {
  final String rankName;
  final String subtitle;
  final VoidCallback onDone;

  const _RankUpOverlay({
    required this.rankName,
    required this.subtitle,
    required this.onDone,
  });

  @override
  State<_RankUpOverlay> createState() => _RankUpOverlayState();
}

class _RankUpOverlayState extends State<_RankUpOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final List<({double angle, double dist, double delay, double size})>
      _sparks;

  @override
  void initState() {
    super.initState();
    final rng = math.Random();
    _sparks = List.generate(24, (i) {
      final a = (i / 24.0) * math.pi * 2 + rng.nextDouble() * 0.25;
      return (
        angle: a,
        dist: 110 + rng.nextDouble() * 170,
        delay: 0.06 + rng.nextDouble() * 0.16,
        size: 5 + rng.nextDouble() * 6,
      );
    });
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1640),
    )..forward().whenComplete(() {
        if (mounted) widget.onDone();
      });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, _) {
          final t = _ctrl.value;
          final fade = t < 0.10
              ? t / 0.10
              : (t > 0.78 ? (1 - (t - 0.78) / 0.22).clamp(0.0, 1.0) : 1.0);
          final medalT = ((t - 0.10) / 0.30).clamp(0.0, 1.0);
          final medalScale = Curves.elasticOut.transform(medalT);

          return Opacity(
            opacity: fade,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Dark soft veil
                Container(color: Colors.black.withValues(alpha: 0.56)),
                // Expanding golden glow + 3 staggered shockwave rings + sparks
                CustomPaint(
                  size: MediaQuery.sizeOf(context),
                  painter: _RankBurstPainter(progress: t, sparks: _sparks),
                ),
                // Center medal & rank name
                Transform.scale(
                  scale: medalScale.clamp(0.01, 1.4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        size: 62,
                        color: GameTheme.goldGlow,
                        shadows: [
                          Shadow(
                            color: GameTheme.goldMid,
                            blurRadius: 24,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.rankName.toUpperCase(),
                        textAlign: TextAlign.center,
                        style: GameTheme.outlinedTitle(
                          size: 36,
                          fill: const Color(0xFFFFF4C2),
                          stroke: GameTheme.woodDark,
                          letterSpacing: 2.0,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [GameTheme.goldTop, GameTheme.goldMid],
                          ),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: GameTheme.woodDark,
                            width: 2.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: GameTheme.goldGlow.withValues(alpha: 0.65),
                              blurRadius: 16,
                            ),
                          ],
                        ),
                        child: Text(
                          widget.subtitle.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2.0,
                            color: GameTheme.woodDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _RankBurstPainter extends CustomPainter {
  final double progress;
  final List<({double angle, double dist, double delay, double size})> sparks;

  const _RankBurstPainter({required this.progress, required this.sparks});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);

    // Central golden glow
    final glowR = 90 + Curves.easeOut.transform(progress) * 190;
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xCCFFE89A),
          const Color(0x44FFB22E),
          const Color(0x00FFB22E),
        ],
      ).createShader(Rect.fromCircle(center: c, radius: glowR));
    canvas.drawCircle(c, glowR, glowPaint);

    // Three staggered expanding rings
    for (int i = 0; i < 3; i++) {
      final start = 0.04 + i * 0.11;
      final rt = ((progress - start) / 0.55).clamp(0.0, 1.0);
      if (rt <= 0 || rt >= 1) continue;
      final r = 24 + Curves.easeOutCubic.transform(rt) * (200 + i * 32);
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = (6 - i * 1.4) * (1 - rt * 0.6)
        ..color = GameTheme.goldGlow.withValues(alpha: (1 - rt) * 0.85);
      canvas.drawCircle(c, r, ringPaint);
    }

    // 24 radial golden star motes
    for (final s in sparks) {
      final st = ((progress - s.delay) / 0.62).clamp(0.0, 1.0);
      if (st <= 0 || st >= 1) continue;
      final ease = Curves.easeOutCubic.transform(st);
      final p = Offset(
        c.dx + math.cos(s.angle) * s.dist * ease,
        c.dy + math.sin(s.angle) * s.dist * ease - st * 18,
      );
      final paint = Paint()
        ..color = const Color(0xFFFFF0A8).withValues(alpha: (1 - st) * 0.95);
      canvas.drawCircle(p, s.size * (1 - st * 0.45), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RankBurstPainter old) =>
      old.progress != progress;
}
