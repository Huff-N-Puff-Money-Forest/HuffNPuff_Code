import 'package:material_ui/material_ui.dart';

/// Commercial enchanted-forest fantasy palette & visual tokens.
class GameTheme {
  // Stage & backdrop
  static const Color stageBg = Color(0xFF070A14);
  static const Color stageDeep = Color(0xFF0E1528);

  // Parchment & wood modal
  static const Color parchmentTop = Color(0xFFFDF2DA);
  static const Color parchmentBot = Color(0xFFECD3A3);
  static const Color parchmentTile = Color(0xFFF6E6C4);
  static const Color woodBorder = Color(0xFF7B4A1E);
  static const Color woodDark = Color(0xFF4A280D);
  static const Color woodHeaderTop = Color(0xFFD69447);
  static const Color woodHeaderBot = Color(0xFF93551D);

  // Ink text
  static const Color inkDark = Color(0xFF45240D);
  static const Color inkMuted = Color(0xFF784E2A);
  static const Color inkLight = Color(0xFFFFF8E8);
  static const Color inkCream = Color(0xFFE8D9BE);

  // Primary gold
  static const Color goldTop = Color(0xFFFFE180);
  static const Color goldMid = Color(0xFFFFB22E);
  static const Color goldBot = Color(0xFFE07D0E);
  static const Color goldLip = Color(0xFF8F4905);
  static const Color goldGlow = Color(0xFFFFD863);

  // Semantic colors
  static const Color greenTop = Color(0xFF94EB75);
  static const Color greenMid = Color(0xFF55BD40);
  static const Color greenBot = Color(0xFF348D25);
  static const Color greenLip = Color(0xFF1D5A13);

  static const Color redTop = Color(0xFFFF8C7B);
  static const Color redMid = Color(0xFFE8453C);
  static const Color redBot = Color(0xFFC22720);
  static const Color redLip = Color(0xFF75120D);

  static const Color blueTop = Color(0xFF7AD9FF);
  static const Color blueMid = Color(0xFF2FA4F5);
  static const Color blueBot = Color(0xFF1A6ED1);
  static const Color blueLip = Color(0xFF0E3F82);

  static const Color ghostTop = Color(0xFF33436B);
  static const Color ghostBot = Color(0xFF1E2945);
  static const Color ghostLip = Color(0xFF10172A);

  // Gear rarities
  static Color rarityColor(int r) {
    switch (r) {
      case 1:
        return const Color(0xFF4FB848);
      case 2:
        return const Color(0xFF3498F2);
      case 3:
        return const Color(0xFFA855F7);
      default:
        return const Color(0xFF9D8B74);
    }
  }

  static Color rarityBg(int r) {
    switch (r) {
      case 1:
        return const Color(0xFFE7F7E3);
      case 2:
        return const Color(0xFFE3F2FF);
      case 3:
        return const Color(0xFFF3E7FF);
      default:
        return const Color(0xFFE5DAC4);
    }
  }

  static TextStyle outlinedTitle({
    double size = 22,
    Color fill = Colors.white,
    Color stroke = woodDark,
    double letterSpacing = 1.2,
  }) {
    return TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w900,
      color: fill,
      letterSpacing: letterSpacing,
      shadows: [
        Shadow(color: stroke, offset: const Offset(-1.5, -1.5)),
        Shadow(color: stroke, offset: const Offset(1.5, -1.5)),
        Shadow(color: stroke, offset: const Offset(-1.5, 1.5)),
        Shadow(color: stroke, offset: const Offset(1.5, 1.5)),
        Shadow(color: stroke, offset: const Offset(0, 2.5), blurRadius: 4),
      ],
    );
  }
}
