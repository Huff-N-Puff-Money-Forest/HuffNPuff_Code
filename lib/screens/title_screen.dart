import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import '../data/game_constants.dart';
import '../data/save_state.dart';
import '../services/audio_service.dart';
import '../theme/game_theme.dart';
import '../widgets/game_button.dart';
import '../widgets/legal_webview_page.dart';

/// Commercial offline landing screen (NO login, NO ads).
class TitleScreen extends StatefulWidget {
  final GameStore store;
  final VoidCallback onEnterForest;

  const TitleScreen({
    super.key,
    required this.store,
    required this.onEnterForest,
  });

  @override
  State<TitleScreen> createState() => _TitleScreenState();
}

class _TitleScreenState extends State<TitleScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entryCtrl;
  late final AnimationController _ambientCtrl;
  late final List<_Firefly> _fireflies;

  @override
  void initState() {
    super.initState();
    _entryCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
    final rng = math.Random(108);
    _fireflies = List.generate(
      26,
      (_) => _Firefly(
        x: rng.nextDouble(),
        y: 0.12 + rng.nextDouble() * 0.65,
        r: 1.8 + rng.nextDouble() * 2.8,
        phase: rng.nextDouble() * math.pi * 2,
        speed: 0.5 + rng.nextDouble() * 1.1,
      ),
    );
  }

  @override
  void dispose() {
    _entryCtrl.dispose();
    _ambientCtrl.dispose();
    super.dispose();
  }

  void _openPrivacy() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LegalWebViewPage(
          title: widget.store.tr('Privacy Policy'),
          remoteUrl: GameConst.privacyRemoteUrl,
          localAssetPath: GameConst.privacyLocalAsset,
          loadingLabel: widget.store.tr('Loading…'),
          offlineBadgeLabel: widget.store.tr('Offline Copy'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.store.tr;
    final pad = MediaQuery.paddingOf(context);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0812),
      body: LayoutBuilder(
        builder: (context, constraints) {
          const artAspect = 430.0 / 645.0;
          const logoAspect = 760.0 / 490.0;

          final vw = constraints.maxWidth;
          final vh = constraints.maxHeight;
          final isWide = vw / math.max(1.0, vh) > 0.65;

          // Portrait phones: full-width key art with subtle 2% edge bleed so
          // the moon, wolf, lanterns, and all three pigs stay completely visible.
          // Wide screens (tablets/desktop): centered portrait key art framed
          // smoothly over an ambient blurred forest backdrop.
          final artW = isWide ? math.min(vw, vh * 0.62) : vw * 1.04;
          final artH = artW / artAspect;
          final pigsFeetY = artH * 0.635;

          final contentMaxW = math.min(vw - 44.0, 420.0);
          final usableH = math.max(300.0, vh - pad.top - pad.bottom);
          const ctaReserve = 232.0;

          final preferredLogoW = (contentMaxW * 0.84).clamp(210.0, 326.0);
          final maxLogoH = (usableH - ctaReserve - (pigsFeetY - pad.top) * 0.65)
              .clamp(104.0, 212.0);
          final logoW = math.min(preferredLogoW, maxLogoH * logoAspect);
          final logoH = logoW / logoAspect;

          final maxTopGap = math.max(0.0, usableH - ctaReserve - logoH - 12.0);
          final baseTopGap =
              (pigsFeetY - pad.top - logoH * 0.06).clamp(0.0, maxTopGap);
          final logoTopGap = baseTopGap + (maxTopGap - baseTopGap) * 0.35;

          // Vignette stops aligned with the actual artwork height so the pigs
          // remain bright and crisp while the lower foreground blends cleanly.
          final vigStart = (artH * 0.56 / math.max(1.0, vh)).clamp(0.38, 0.72);
          final vigMid = (artH * 0.86 / math.max(1.0, vh)).clamp(vigStart + 0.12, 0.92);

          Widget keyArt = SizedBox(
            width: artW,
            height: artH,
            child: Image.asset(
              'assets/images/bg_start.jpg',
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
            ),
          );

          if (isWide && artW < vw) {
            keyArt = ShaderMask(
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: [0.0, 0.10, 0.90, 1.0],
                colors: [
                  Colors.transparent,
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
              ).createShader(rect),
              blendMode: BlendMode.dstIn,
              child: keyArt,
            );
          }

          return Stack(
            fit: StackFit.expand,
            children: [
              // Ambient blurred backdrop for wide/tablet viewports
              if (isWide)
                Positioned.fill(
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: ColorFiltered(
                      colorFilter: ColorFilter.mode(
                        const Color(0xFF0A0812).withValues(alpha: 0.45),
                        BlendMode.darken,
                      ),
                      child: Image.asset(
                        'assets/images/bg_start.jpg',
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                      ),
                    ),
                  ),
                ),

              // Primary forest key art anchored cleanly at the top without
              // horizontal clipping of the three pigs or vertical void issues.
              Positioned(
                top: 0,
                left: (vw - artW) / 2,
                width: artW,
                height: artH,
                child: keyArt,
              ),

              // Smooth vignette into deep midnight forest bottom
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.0, vigStart, vigMid, 1.0],
                    colors: const [
                      Color(0x180A0812),
                      Color(0x000A0812),
                      Color(0xD80A0812),
                      Color(0xFF0A0812),
                    ],
                  ),
                ),
              ),

              // Ambient enchanted golden fireflies
              AnimatedBuilder(
                animation: _ambientCtrl,
                builder: (_, _) => CustomPaint(
                  painter: _FireflyPainter(
                    t: _ambientCtrl.value * math.pi * 2,
                    flies: _fireflies,
                  ),
                ),
              ),

              // Foreground layout: Logo anchored cleanly over the lower cobblestone
              // road below the three pigs, leaving the wolf & pigs unobstructed.
              SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: contentMaxW),
                    child: Column(
                      children: [
                        SizedBox(height: logoTopGap),
                        // Floating elastic-entry LOGO
                        AnimatedBuilder(
                          animation: Listenable.merge([_entryCtrl, _ambientCtrl]),
                          builder: (_, child) {
                            final entryScale = Curves.easeOutBack.transform(
                              _entryCtrl.value.clamp(0.0, 1.0),
                            );
                            final floatY =
                                math.sin(_ambientCtrl.value * math.pi * 2) * 6.0;
                            return Transform.translate(
                              offset: Offset(0, floatY),
                              child: Transform.scale(scale: entryScale, child: child),
                            );
                          },
                          child: Image.asset(
                            'assets/images/logo.png',
                            key: const Key('title_logo'),
                            width: logoW,
                            height: logoH,
                            fit: BoxFit.contain,
                          ),
                        ),
                        const Spacer(),
                        // Tagline & subtitle
                        Text(
                          tr('BLOW THE WOLVES AWAY').toUpperCase(),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3.6,
                            color: GameTheme.goldGlow,
                            shadows: [
                              Shadow(
                                color: Colors.black.withValues(alpha: 0.85),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          tr('COLLECT GOLD · SURVIVE 10 WAVES · BANK YOUR DIAMONDS'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                            color: GameTheme.inkCream.withValues(alpha: 0.85),
                          ),
                        ),
                        const SizedBox(height: 20),
                        // Primary tactile golden CTA button
                        FadeTransition(
                          opacity: CurvedAnimation(
                            parent: _entryCtrl,
                            curve: const Interval(0.35, 1.0, curve: Curves.easeOut),
                          ),
                          child: GameButton(
                            label: tr('ENTER FOREST').toUpperCase(),
                            icon: Icons.play_arrow_rounded,
                            height: 56,
                            fontSize: 17,
                            style: GameButtonStyle.gold,
                            onTap: () {
                              AudioService.instance.startBgm();
                              widget.onEnterForest();
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          tr('Offline single-player · progress saved on this device'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: GameTheme.inkCream.withValues(alpha: 0.60),
                          ),
                        ),
                        const SizedBox(height: 12),
                        GestureDetector(
                          onTap: () {
                            AudioService.instance.tap();
                            _openPrivacy();
                          },
                          child: Text(
                            tr('Privacy Policy'),
                            style: TextStyle(
                              fontSize: 11,
                              color: GameTheme.goldGlow.withValues(alpha: 0.78),
                              decoration: TextDecoration.underline,
                              decorationColor:
                                  GameTheme.goldGlow.withValues(alpha: 0.5),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Firefly {
  final double x;
  final double y;
  final double r;
  final double phase;
  final double speed;

  const _Firefly({
    required this.x,
    required this.y,
    required this.r,
    required this.phase,
    required this.speed,
  });
}

class _FireflyPainter extends CustomPainter {
  final double t;
  final List<_Firefly> flies;

  const _FireflyPainter({required this.t, required this.flies});

  @override
  void paint(Canvas canvas, Size size) {
    for (final f in flies) {
      final px = f.x * size.width + math.sin(t * f.speed + f.phase) * 18;
      final py = f.y * size.height + math.cos(t * f.speed * 0.8 + f.phase) * 14;
      final pulse = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(t * 1.6 + f.phase));
      final glow = Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFF2A6).withValues(alpha: pulse * 0.85),
            const Color(0xFFFFB830).withValues(alpha: pulse * 0.25),
            const Color(0x00FFB830),
          ],
        ).createShader(Rect.fromCircle(center: Offset(px, py), radius: f.r * 4));
      canvas.drawCircle(Offset(px, py), f.r * 4, glow);
      canvas.drawCircle(
        Offset(px, py),
        f.r * 0.85,
        Paint()..color = const Color(0xFFFFFCE0).withValues(alpha: pulse),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FireflyPainter old) => old.t != t;
}
