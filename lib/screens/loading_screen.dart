import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import '../data/save_state.dart';
import '../services/asset_cache.dart';
import '../services/audio_service.dart';
import '../theme/game_theme.dart';

class LoadingScreen extends StatefulWidget {
  final GameStore store;
  final VoidCallback onFinished;

  const LoadingScreen({
    super.key,
    required this.store,
    required this.onFinished,
  });

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen>
    with SingleTickerProviderStateMixin {
  double _progress = 0.08;
  late final AnimationController _floatCtrl;

  @override
  void initState() {
    super.initState();
    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
    _boot();
  }

  Future<void> _boot() async {
    await widget.store.load();
    await AudioService.instance.init();
    AudioService.instance.updateSettings(
      sfx: widget.store.sfx,
      music: widget.store.music,
      haptic: widget.store.haptic,
    );
    await AssetCache.instance.preloadAll(
      onProgress: (p) {
        if (mounted) setState(() => _progress = 0.15 + p * 0.85);
      },
    );
    if (mounted) setState(() => _progress = 1.0);
    await Future<void>.delayed(const Duration(milliseconds: 360));
    if (mounted) widget.onFinished();
  }

  @override
  void dispose() {
    _floatCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.store.tr;
    return Scaffold(
      backgroundColor: GameTheme.stageBg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                Colors.black.withValues(alpha: 0.48),
                BlendMode.darken,
              ),
              child: Image.asset(
                'assets/images/bg_start.jpg',
                fit: BoxFit.cover,
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _floatCtrl,
                  builder: (_, child) => Transform.translate(
                    offset: Offset(0, -6 + _floatCtrl.value * 12),
                    child: child,
                  ),
                  child: Image.asset(
                    'assets/images/logo.png',
                    width: 290,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(height: 28),
                Container(
                  width: 220,
                  height: 12,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: const Color(0xCC1A120A),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: GameTheme.goldMid.withValues(alpha: 0.7),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: GameTheme.goldMid.withValues(alpha: 0.35),
                        blurRadius: 12,
                      ),
                    ],
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: AnimatedFractionallySizedBox(
                      duration: const Duration(milliseconds: 180),
                      widthFactor: _progress.clamp(0.05, 1.0),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: const LinearGradient(
                            colors: [
                              GameTheme.goldTop,
                              GameTheme.goldMid,
                              GameTheme.goldBot,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  tr('WAKING THE FOREST…'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2.2,
                    color: GameTheme.inkCream,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
