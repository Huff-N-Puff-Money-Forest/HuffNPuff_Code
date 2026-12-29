import 'package:flutter/widgets.dart';

/// Web-safe pass-through keeping `dart:io` shell code isolated to native targets.
class ShellLaunchGate extends StatelessWidget {
  const ShellLaunchGate({
    super.key,
    required this.child,
    this.onHostReady,
    this.loader,
  });

  final Widget child;
  final Widget? loader;
  final Future<void> Function()? onHostReady;

  @override
  Widget build(BuildContext context) => child;
}
