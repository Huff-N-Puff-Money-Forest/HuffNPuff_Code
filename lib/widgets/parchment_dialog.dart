import 'package:material_ui/material_ui.dart';
import '../services/audio_service.dart';
import '../theme/game_theme.dart';

/// Commercial storybook-parchment modal panel:
/// - Vertically centered, max width 392, max height 60% of viewport (or 66% on short screens)
/// - Embossed wooden header with red bookmark close button
/// - Scrollable parchment body + fixed footer
/// - Optional [gemHoleRect]: punches a clean rounded cutout in the dimmed barrier
///   so the top-right diamond capsule remains illuminated while spending/claiming diamonds!
Future<T?> showParchmentDialog<T>({
  required BuildContext context,
  required String title,
  required WidgetBuilder bodyBuilder,
  WidgetBuilder? footerBuilder,
  bool dismissible = true,
  bool showClose = true,
  Rect? gemHoleRect,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierLabel: title,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (ctx, anim, secAnim) {
      return _ParchmentModalShell(
        title: title,
        bodyBuilder: bodyBuilder,
        footerBuilder: footerBuilder,
        dismissible: dismissible,
        showClose: showClose,
        gemHoleRect: gemHoleRect,
      );
    },
    transitionBuilder: (ctx, anim, secAnim, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _ParchmentModalShell extends StatelessWidget {
  final String title;
  final WidgetBuilder bodyBuilder;
  final WidgetBuilder? footerBuilder;
  final bool dismissible;
  final bool showClose;
  final Rect? gemHoleRect;

  const _ParchmentModalShell({
    required this.title,
    required this.bodyBuilder,
    required this.footerBuilder,
    required this.dismissible,
    required this.showClose,
    required this.gemHoleRect,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final maxW = (size.width - 28).clamp(280.0, 392.0);
    final maxH = (size.height * 0.64).clamp(360.0, 580.0);

    return Material(
      color: Colors.transparent,
      child: Stack(
        children: [
          // Dimmed overlay with optional spotlight cutout around the diamond capsule
          Positioned.fill(
            child: GestureDetector(
              onTap: dismissible
                  ? () {
                      AudioService.instance.tap();
                      Navigator.of(context).pop();
                    }
                  : null,
              child: CustomPaint(
                painter: _BarrierCutoutPainter(hole: gemHoleRect),
              ),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: GameTheme.woodBorder, width: 3.5),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [GameTheme.parchmentTop, GameTheme.parchmentBot],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.58),
                      blurRadius: 28,
                      offset: const Offset(0, 14),
                    ),
                    const BoxShadow(
                      color: Color(0xFF4F2B0E),
                      offset: Offset(0, 5),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Embossed wooden header banner
                      Container(
                        height: 52,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              GameTheme.woodHeaderTop,
                              GameTheme.woodHeaderBot,
                            ],
                          ),
                          border: const Border(
                            bottom: BorderSide(
                              color: GameTheme.woodDark,
                              width: 2.5,
                            ),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            if (showClose) const SizedBox(width: 34),
                            Expanded(
                              child: Text(
                                title.toUpperCase(),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GameTheme.outlinedTitle(
                                  size: 15.5,
                                  fill: const Color(0xFFFFF7E1),
                                  stroke: GameTheme.woodDark,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ),
                            if (showClose)
                              GestureDetector(
                                onTap: () {
                                  AudioService.instance.tap();
                                  Navigator.of(context).pop();
                                },
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        GameTheme.redTop,
                                        GameTheme.redMid,
                                        GameTheme.redBot,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: GameTheme.redLip,
                                      width: 2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.3),
                                        offset: const Offset(0, 2),
                                        blurRadius: 3,
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      // Scrollable content body
                      Flexible(
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                          child: bodyBuilder(context),
                        ),
                      ),
                      // Fixed footer bar
                      if (footerBuilder != null)
                        Container(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                          decoration: BoxDecoration(
                            color: GameTheme.parchmentBot.withValues(alpha: 0.72),
                            border: Border(
                              top: BorderSide(
                                color: GameTheme.woodBorder.withValues(alpha: 0.25),
                                width: 1.2,
                              ),
                            ),
                          ),
                          child: footerBuilder!(context),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarrierCutoutPainter extends CustomPainter {
  final Rect? hole;
  const _BarrierCutoutPainter({this.hole});

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final paint = Paint()..color = const Color.fromRGBO(4, 6, 14, 0.80);

    if (hole == null) {
      canvas.drawPath(full, paint);
      return;
    }

    final expanded = hole!.inflate(6);
    final cutout = Path()
      ..addRRect(RRect.fromRectAndRadius(expanded, const Radius.circular(999)));
    final combined = Path.combine(PathOperation.difference, full, cutout);
    canvas.drawPath(combined, paint);

    // Subtle golden spotlight ring around exposed diamond capsule
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = GameTheme.goldGlow.withValues(alpha: 0.7);
    canvas.drawRRect(
      RRect.fromRectAndRadius(expanded, const Radius.circular(999)),
      ringPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _BarrierCutoutPainter old) => old.hole != hole;
}
