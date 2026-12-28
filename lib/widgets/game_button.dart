import 'package:material_ui/material_ui.dart';
import '../services/audio_service.dart';
import '../theme/game_theme.dart';

enum GameButtonStyle { gold, green, red, blue, ghost }

/// Tactile 3D beveled cartoon game button with top gloss, press bounce & audio.
class GameButton extends StatefulWidget {
  final String label;
  final VoidCallback? onTap;
  final GameButtonStyle style;
  final double height;
  final double fontSize;
  final IconData? icon;
  final Widget? trailing;
  final bool expand;
  final EdgeInsetsGeometry padding;

  const GameButton({
    super.key,
    required this.label,
    required this.onTap,
    this.style = GameButtonStyle.gold,
    this.height = 50,
    this.fontSize = 15,
    this.icon,
    this.trailing,
    this.expand = true,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });

  @override
  State<GameButton> createState() => _GameButtonState();
}

class _GameButtonState extends State<GameButton> {
  bool _pressed = false;

  (Color top, Color mid, Color bot, Color lip, Color text) _palette() {
    switch (widget.style) {
      case GameButtonStyle.gold:
        return (
          GameTheme.goldTop,
          GameTheme.goldMid,
          GameTheme.goldBot,
          GameTheme.goldLip,
          GameTheme.woodDark,
        );
      case GameButtonStyle.green:
        return (
          GameTheme.greenTop,
          GameTheme.greenMid,
          GameTheme.greenBot,
          GameTheme.greenLip,
          Colors.white,
        );
      case GameButtonStyle.red:
        return (
          GameTheme.redTop,
          GameTheme.redMid,
          GameTheme.redBot,
          GameTheme.redLip,
          Colors.white,
        );
      case GameButtonStyle.blue:
        return (
          GameTheme.blueTop,
          GameTheme.blueMid,
          GameTheme.blueBot,
          GameTheme.blueLip,
          Colors.white,
        );
      case GameButtonStyle.ghost:
        return (
          GameTheme.ghostTop,
          const Color(0xFF283558),
          GameTheme.ghostBot,
          GameTheme.ghostLip,
          GameTheme.inkLight,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final (top, mid, bot, lip, textCol) = _palette();
    final radius = widget.height >= 48 ? 16.0 : 12.0;
    final lipH = widget.height >= 48 ? 4.5 : 3.5;

    final child = GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled
          ? (_) {
              setState(() => _pressed = false);
              AudioService.instance.tap();
              widget.onTap?.call();
            }
          : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.45,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 70),
          height: widget.height,
          transform: Matrix4.translationValues(0, _pressed ? 2.5 : 0, 0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            color: lip,
            boxShadow: _pressed
                ? []
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          padding: EdgeInsets.only(bottom: _pressed ? 1.5 : lipH),
          child: Container(
            padding: widget.padding,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius - 1),
              border: Border.all(
                color: lip.withValues(alpha: 0.9),
                width: 2,
              ),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [top, mid, bot],
                stops: const [0.0, 0.45, 1.0],
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Glossy top specular sheen
                Positioned(
                  top: 2,
                  left: 6,
                  right: 6,
                  height: (widget.height - lipH) * 0.36,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(radius * 0.6),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withValues(alpha: 0.36),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.icon != null) ...[
                      Icon(widget.icon, size: widget.fontSize + 4, color: textCol),
                      const SizedBox(width: 7),
                    ],
                    Flexible(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: widget.fontSize,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.7,
                          color: textCol,
                          shadows: textCol == Colors.white
                              ? [
                                  Shadow(
                                    color: lip.withValues(alpha: 0.85),
                                    offset: const Offset(0, 1.5),
                                    blurRadius: 1,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                    ),
                    if (widget.trailing != null) ...[
                      const SizedBox(width: 6),
                      widget.trailing!,
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (widget.expand) {
      return SizedBox(width: double.infinity, child: child);
    }
    return child;
  }
}

/// Small fantasy status pill badge (e.g., MAX, DONE, NOW, LOCKED).
class FantasyPill extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;

  const FantasyPill({
    super.key,
    required this.text,
    this.bg = GameTheme.goldMid,
    this.fg = GameTheme.woodDark,
  });

  factory FantasyPill.green(String text) => FantasyPill(
        text: text,
        bg: GameTheme.greenMid,
        fg: Colors.white,
      );

  factory FantasyPill.red(String text) => FantasyPill(
        text: text,
        bg: GameTheme.redMid,
        fg: Colors.white,
      );

  factory FantasyPill.gold(String text) => FantasyPill(
        text: text,
        bg: GameTheme.goldMid,
        fg: GameTheme.woodDark,
      );

  factory FantasyPill.blue(String text) => FantasyPill(
        text: text,
        bg: GameTheme.blueMid,
        fg: Colors.white,
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.black.withValues(alpha: 0.18),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 3,
            offset: const Offset(0, 1.5),
          ),
        ],
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.6,
          color: fg,
        ),
      ),
    );
  }
}

/// Reusable warm parchment card tile inside modals.
class ParchmentTile extends StatelessWidget {
  final Widget? leading;
  final Widget child;
  final Widget? trailing;
  final Color? borderColor;
  final Color? backgroundColor;
  final double opacity;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  const ParchmentTile({
    super.key,
    this.leading,
    required this.child,
    this.trailing,
    this.borderColor,
    this.backgroundColor,
    this.opacity = 1.0,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
  });

  @override
  Widget build(BuildContext context) {
    final content = Opacity(
      opacity: opacity,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: padding,
        decoration: BoxDecoration(
          color: backgroundColor ?? GameTheme.parchmentTile,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: borderColor ?? const Color(0xFFD2AE76),
            width: borderColor != null ? 2.0 : 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF785028).withValues(alpha: 0.16),
              offset: const Offset(0, 2),
              blurRadius: 0,
            ),
          ],
        ),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 10)],
            Expanded(child: child),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
    if (onTap == null) return content;
    return GestureDetector(
      onTap: () {
        AudioService.instance.tap();
        onTap!();
      },
      child: content,
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String text;
  const SectionHeader(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 7),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 13,
            decoration: BoxDecoration(
              color: GameTheme.woodBorder,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            text.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.1,
              color: GameTheme.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}
