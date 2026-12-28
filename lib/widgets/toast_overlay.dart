import 'package:material_ui/material_ui.dart';
import '../theme/game_theme.dart';

/// Displays crisp floating fantasy toast notifications above all screens & dialogs.
class GameToast {
  static OverlayEntry? _current;

  static void show(BuildContext context, String message, {IconData? icon}) {
    _current?.remove();
    _current = null;

    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _ToastWidget(
        message: message,
        icon: icon,
        onDone: () {
          if (_current == entry) _current = null;
          entry.remove();
        },
      ),
    );
    _current = entry;
    overlay.insert(entry);
  }
}

class _ToastWidget extends StatefulWidget {
  final String message;
  final IconData? icon;
  final VoidCallback onDone;

  const _ToastWidget({
    required this.message,
    required this.icon,
    required this.onDone,
  });

  @override
  State<_ToastWidget> createState() => _ToastWidgetState();
}

class _ToastWidgetState extends State<_ToastWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1750),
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
      child: SafeArea(
        child: Align(
          alignment: const Alignment(0, -0.78),
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (_, child) {
              final t = _ctrl.value;
              double opacity = 1.0;
              double dy = 0.0;
              if (t < 0.14) {
                final k = Curves.easeOutBack.transform(t / 0.14);
                opacity = (t / 0.12).clamp(0.0, 1.0);
                dy = (1 - k) * 14;
              } else if (t > 0.80) {
                final k = (t - 0.80) / 0.20;
                opacity = (1 - k).clamp(0.0, 1.0);
                dy = -k * 12;
              }
              return Opacity(
                opacity: opacity,
                child: Transform.translate(offset: Offset(0, dy), child: child),
              );
            },
            child: Material(
              color: Colors.transparent,
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 28),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xF222160D), Color(0xF23B2412)],
                  ),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: GameTheme.goldMid, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.icon != null) ...[
                      Icon(widget.icon, color: GameTheme.goldGlow, size: 18),
                      const SizedBox(width: 7),
                    ],
                    Flexible(
                      child: Text(
                        widget.message,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: GameTheme.inkLight,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
