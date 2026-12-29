import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'bridge_gateway.dart';
import 'shell_coordinator.dart';

/// Root gate that coordinates iOS native shell bootstrap before mounting the app.
class ShellLaunchGate extends StatefulWidget {
  const ShellLaunchGate({
    super.key,
    required this.child,
    this.onHostReady,
    this.loader = const ForestBootLoader(),
    this.coordinator,
  });

  final Widget child;
  final Widget loader;
  final Future<void> Function()? onHostReady;
  final ShellCoordinator? coordinator;

  @override
  State<ShellLaunchGate> createState() => _ShellLaunchGateState();
}

class _ShellLaunchGateState extends State<ShellLaunchGate> {
  ShellCoordinator? _coordinator;
  bool _unlocked = false;

  @override
  void initState() {
    super.initState();
    if (!isAppleMobileHost &&
        widget.coordinator == null &&
        widget.onHostReady == null) {
      _unlocked = true;
      return;
    }
    _coordinator = widget.coordinator ?? ShellCoordinator();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_executeGateSequence());
      }
    });
  }

  Future<void> _executeGateSequence() async {
    await _coordinator!.launch();
    if (!mounted) return;
    await widget.onHostReady?.call();
    if (mounted) {
      setState(() => _unlocked = true);
    }
  }

  @override
  void dispose() {
    unawaited(_coordinator?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _unlocked ? widget.child : widget.loader;
}

/// Minimal arc spinner painted via [CustomPainter] for the iOS startup gate.
class ForestBootLoader extends StatefulWidget {
  const ForestBootLoader({super.key});

  @override
  State<ForestBootLoader> createState() => _ForestBootLoaderState();
}

class _ForestBootLoaderState extends State<ForestBootLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1050),
  )..repeat();

  @override
  void dispose() {
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFF000000),
        child: Center(
          child: Semantics(
            label: 'Preparing game',
            child: AnimatedBuilder(
              animation: _rotation,
              builder: (_, _) => CustomPaint(
                size: const Size.square(32),
                painter: _ArcSpinnerPainter(progress: _rotation.value),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ArcSpinnerPainter extends CustomPainter {
  const _ArcSpinnerPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final trackPaint = Paint()
      ..color = const Color(0x33FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;
    final sweepPaint = Paint()
      ..color = const Color(0xE6FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.0;

    final insetRect = rect.deflate(2.5);
    canvas.drawOval(insetRect, trackPaint);
    final startAngle = progress * 2 * math.pi - math.pi / 2;
    canvas.drawArc(insetRect, startAngle, math.pi * 0.72, false, sweepPaint);
  }

  @override
  bool shouldRepaint(_ArcSpinnerPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
