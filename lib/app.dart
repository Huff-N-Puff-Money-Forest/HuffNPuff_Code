import 'package:material_ui/material_ui.dart';
import 'data/save_state.dart';
import 'screens/battle/battle_screen.dart';
import 'screens/hub/hub_screen.dart';
import 'screens/loading_screen.dart';
import 'screens/title_screen.dart';
import 'theme/game_theme.dart';

enum _AppRoute { loading, title, hub, battle }

class HuffNPuffApp extends StatefulWidget {
  final GameStore? storeOverride;
  final bool skipLoading;

  const HuffNPuffApp({
    super.key,
    this.storeOverride,
    this.skipLoading = false,
  });

  @override
  State<HuffNPuffApp> createState() => _HuffNPuffAppState();
}

class _HuffNPuffAppState extends State<HuffNPuffApp> {
  late final GameStore _store;
  late _AppRoute _route;
  int _activeLevel = 1;

  @override
  void initState() {
    super.initState();
    _store = widget.storeOverride ?? GameStore();
    _route = widget.skipLoading ? _AppRoute.title : _AppRoute.loading;
  }

  @override
  void dispose() {
    if (widget.storeOverride == null) {
      _store.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Huff N Puff: Money Forest',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: GameTheme.stageBg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: GameTheme.goldMid,
          brightness: Brightness.dark,
        ),
      ),
      home: LayoutBuilder(
        builder: (context, constraints) {
          final isWide =
              constraints.maxHeight > 0 &&
              (constraints.maxWidth / constraints.maxHeight) > 0.62;
          final content = AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: _buildCurrentScreen(),
          );
          if (!isWide) return content;
          // Crisp portrait phone stage when previewing on wide/desktop browsers
          final stageH = (constraints.maxHeight - 24).clamp(520.0, 932.0);
          final stageW = stageH * (430.0 / 932.0);
          return ColoredBox(
            color: const Color(0xFF05070E),
            child: Center(
              child: Container(
                width: stageW,
                height: stageH,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: GameTheme.goldMid.withValues(alpha: 0.45),
                    width: 2.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.7),
                      blurRadius: 36,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    size: Size(stageW, stageH),
                    padding: EdgeInsets.zero,
                    viewPadding: EdgeInsets.zero,
                  ),
                  child: content,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCurrentScreen() {
    switch (_route) {
      case _AppRoute.loading:
        return LoadingScreen(
          key: const ValueKey('loading'),
          store: _store,
          onFinished: () => setState(() => _route = _AppRoute.title),
        );
      case _AppRoute.title:
        return TitleScreen(
          key: const ValueKey('title'),
          store: _store,
          onEnterForest: () => setState(() => _route = _AppRoute.hub),
        );
      case _AppRoute.hub:
        return HubScreen(
          key: const ValueKey('hub'),
          store: _store,
          onStartBattle: (level) => setState(() {
            _activeLevel = level;
            _route = _AppRoute.battle;
          }),
        );
      case _AppRoute.battle:
        return BattleScreen(
          key: ValueKey('battle_$_activeLevel'),
          store: _store,
          levelNumber: _activeLevel,
          onExitToHub: () => setState(() => _route = _AppRoute.hub),
        );
    }
  }
}
